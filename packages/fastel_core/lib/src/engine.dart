/// High-level engine API.
///
/// All native calls run on a dedicated worker isolate: loading a model or
/// decoding a token blocks for tens of milliseconds, which would otherwise
/// stutter the UI. The public API is plain async/Stream, so widgets never see
/// isolate plumbing.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:isolate';

import 'package:ffi/ffi.dart';

import 'native_bindings.dart';
import 'types.dart';

export 'native_bindings.dart' show FastelStatus, KvType;
export 'types.dart';

/// An open model, ready to chat.
///
/// One engine owns one model and one native context. Create a new engine to
/// switch models; the old one must be [dispose]d first so memory is released.
class FastelEngine {
  FastelEngine._(this._worker, this._host);

  /// Opens [modelPath], blocking until the weights are resident.
  ///
  /// Throws [FastelException] when the model is missing, corrupt or too large
  /// for this device.
  static Future<FastelEngine> open(
    String modelPath, {
    EngineConfig config = const EngineConfig(),
  }) async {
    final host = ReceivePort();
    final worker = await Isolate.spawn(
      _engineWorkerMain,
      host.sendPort,
      debugName: 'fastel-engine',
      errorsAreFatal: false,
    );

    final engine = FastelEngine._(worker, host);
    final ready = Completer<void>();
    final opened = Completer<ModelInfo>();

    engine._subscription = host.listen((dynamic message) {
      switch (message) {
        case _ReadyMsg(:final cmd):
          engine._cmd = cmd;
          if (!ready.isCompleted) ready.complete();
        case _OpenOkMsg(:final address, :final info):
          engine._engineAddress = address;
          if (!opened.isCompleted) {
            opened.complete(ModelInfo.fromJson(info));
          }
        case _OpenErrMsg(:final code, :final message):
          if (!opened.isCompleted) {
            opened.completeError(FastelException(code, message));
          }
        case _TokenMsg(:final text):
          engine._emit(text);
        case _ChatEndMsg(:final code, :final message):
          engine._finishChat(code, message);
        case _ResultMsg(:final id, :final payload):
          engine._pending.remove(id)?.complete(payload);
        case _ErrMsg(:final id, :final code, :final message):
          engine._pending
              .remove(id)
              ?.completeError(FastelException(code, message));
      }
    });

    await ready.future;
    engine._lib = openFastelLibrary();
    engine._bindings = FastelBindings(engine._lib!);
    engine._cmd!.send(_OpenReq(0, modelPath, config));

    try {
      engine._info = await opened.future;
    } catch (_) {
      await engine._subscription?.cancel();
      engine._host.close();
      engine._worker.kill(priority: Isolate.immediate);
      rethrow;
    }
    return engine;
  }

  /// Reads only the GGUF header. Fast enough to call while scrolling a list.
  static Future<ModelInfo> probe(String path) =>
      Isolate.run(() => _probeSync(path));

  /// Computes the placement plan without loading weights.
  static Future<PlanResult> plan(
    String path, {
    EngineConfig config = const EngineConfig(),
  }) =>
      Isolate.run(() => _planSync(path, config));

  /// Device facts measured in native code (no platform plugins required).
  ///
  /// [storagePath] is only used to report free space on that volume.
  static Future<DeviceProfile> deviceInfo({String? storagePath}) =>
      Isolate.run(() => _deviceSync(storagePath));

  final Isolate _worker;
  final ReceivePort _host;

  SendPort? _cmd;
  DynamicLibrary? _lib;
  FastelBindings? _bindings;
  int _engineAddress = 0;
  ModelInfo? _info;
  StreamSubscription<dynamic>? _subscription;

  final Map<int, Completer<Object?>> _pending = {};
  StreamController<String>? _tokenSink;
  int _idCounter = 0;
  bool _busy = false;
  bool _disposed = false;

  /// Facts about the loaded model, including the resolved plan.
  ModelInfo get info => _info!;

  bool get isLoaded => _engineAddress != 0;

  int _nextId() => ++_idCounter;

  void _emit(String text) {
    final sink = _tokenSink;
    if (sink != null && !sink.isClosed) sink.add(text);
  }

  void _finishChat(int code, String message) {
    final sink = _tokenSink;
    _tokenSink = null;
    _busy = false;
    final completer = _pending.remove(_chatRequestId);
    if (code != 0) {
      final error = FastelException(code, message);
      if (sink != null && !sink.isClosed) sink.addError(error);
      if (completer != null && !completer.isCompleted) {
        completer.completeError(error);
      }
    } else {
      if (sink != null && !sink.isClosed) sink.close();
      if (completer != null && !completer.isCompleted) completer.complete(null);
    }
  }

  int _chatRequestId = -1;

  /// Streams the assistant reply piece by piece.
  ///
  /// Only one generation may be in flight at a time; calling this while another
  /// stream is active throws a [StateError]. The stream ends when the model
  /// emits end-of-sequence or [SamplingParams.maxTokens] is reached.
  Stream<String> chat(
    List<ChatMessage> messages, {
    SamplingParams sampling = const SamplingParams(),
  }) {
    if (_disposed) throw StateError('engine is disposed');
    if (!isLoaded) throw StateError('no model loaded');
    if (_busy) throw StateError('a generation is already running');
    if (messages.isEmpty) throw ArgumentError('messages must not be empty');

    final controller = StreamController<String>();
    _tokenSink = controller;
    _busy = true;

    final id = _nextId();
    _chatRequestId = id;
    final done = Completer<Object?>();
    _pending[id] = done;
    _cmd!.send(_ChatReq(id, List<ChatMessage>.unmodifiable(messages), sampling));

    // The stream owns the error; this future only exists to observe completion
    // so the engine is not left in a busy state.
    unawaited(done.future.then<void>((_) {}, onError: (Object _) {}));

    return controller.stream;
  }

  /// Stops an in-flight generation as soon as the current token finishes.
  ///
  /// Safe to call from the UI thread: it is an atomic flag in native code, not
  /// an isolate message (the worker is blocked inside the decoder).
  void cancel() {
    final bindings = _bindings;
    if (bindings == null || _engineAddress == 0) return;
    bindings.cancel(Pointer<Void>.fromAddress(_engineAddress));
  }

  /// Clears the KV cache so the next chat starts from a clean context.
  Future<void> reset() async {
    await _send((id) => _ResetReq(id));
  }

  /// Runs the built-in benchmark on the loaded model.
  Future<BenchResult> benchmark({int tokens = 64}) async {
    final payload = await _send((id) => _BenchReq(id, tokens));
    return BenchResult.fromJson((payload as Map).cast<String, Object?>());
  }

  /// Current memory telemetry, including Tier-1 expert cache stats.
  Future<MemoryStats> memoryStats() async {
    final payload = await _send((id) => _MemoryReq(id));
    return MemoryStats.fromJson((payload as Map).cast<String, Object?>());
  }

  /// Releases the model and stops the worker isolate.
  Future<void> dispose() async {
    if (_disposed) return;
    final cmd = _cmd;
    if (cmd != null && isLoaded) {
      final id = _nextId();
      final done = Completer<Object?>();
      _pending[id] = done;
      cmd.send(_DisposeReq(id));
      try {
        await done.future.timeout(const Duration(seconds: 10));
      } catch (_) {
        // A hung native teardown must not trap the app.
      }
    }
    _disposed = true;
    _tokenSink?.close();
    _tokenSink = null;
    await _subscription?.cancel();
    _host.close();
    _worker.kill(priority: Isolate.immediate);
  }

  Future<Object?> _send(Object Function(int id) encode) {
    final cmd = _cmd;
    if (_disposed) return Future.error(StateError('engine is disposed'));
    if (cmd == null) return Future.error(StateError('engine is not open'));
    final id = _nextId();
    final completer = Completer<Object?>();
    _pending[id] = completer;
    cmd.send(encode(id));
    return completer.future;
  }

  static ModelInfo _probeSync(String path) {
    final b = FastelBindings(openFastelLibrary());
    final out = calloc<FastelModelInfoNative>();
    final cPath = path.toNativeUtf8();
    try {
      final rc = b.probe(cPath, out);
      if (rc != FastelStatus.ok) {
        throw FastelException(rc, FastelStatus.describe(rc), detail: path);
      }
      return ModelInfo.fromNative(out);
    } finally {
      calloc.free(cPath);
      calloc.free(out);
    }
  }

  static PlanResult _planSync(String path, EngineConfig config) {
    final b = FastelBindings(openFastelLibrary());
    final out = calloc<FastelModelInfoNative>();
    final cfg = calloc<FastelConfigNative>();
    final cPath = path.toNativeUtf8();
    try {
      _fillConfig(cfg.ref, config);
      final rc = b.plan(cPath, cfg, out);
      final fits = rc == FastelStatus.ok;
      if (!fits && rc != FastelStatus.outOfMemory) {
        throw FastelException(rc, FastelStatus.describe(rc), detail: path);
      }
      return PlanResult(info: ModelInfo.fromNative(out), fits: fits);
    } finally {
      calloc.free(cPath);
      calloc.free(cfg);
      calloc.free(out);
    }
  }

  static DeviceProfile _deviceSync(String? storagePath) {
    final b = FastelBindings(openFastelLibrary());
    final out = calloc<FastelDeviceNative>();
    final cPath = storagePath == null ? nullptr : storagePath.toNativeUtf8();
    try {
      final rc = b.deviceInfo(cPath, out);
      if (rc != FastelStatus.ok) {
        throw FastelException(rc, FastelStatus.describe(rc));
      }
      final d = out.ref;
      return DeviceProfile(
        ramTotalBytes: d.ramTotalBytes,
        ramAvailableBytes: d.ramAvailableBytes,
        storageFreeBytes: d.storageFreeBytes,
        cpuCores: d.cpuCores,
        pageSizeBytes: d.pageSizeBytes,
        platform: d.platform,
        sdkInt: d.sdkInt,
        features: d.features,
      );
    } finally {
      if (cPath != nullptr) calloc.free(cPath);
      calloc.free(out);
    }
  }
}

void _fillConfig(FastelConfigNative ref, EngineConfig config) {
  ref
    ..abiVersion = 3
    ..nThreads = config.threads
    ..nGpuLayers = config.gpuLayers
    ..nCtx = config.contextLength
    ..nBatch = config.batch
    ..nUbatch = config.microBatch
    ..useMmap = config.useMmap ? 1 : 0
    ..useMlock = config.useMlock ? 1 : 0
    ..flashAttn =
        config.flashAttention == null ? -1 : (config.flashAttention! ? 1 : 0)
    ..kvType = config.kvType
    ..nCpuMoe = config.cpuMoeLayers
    ..seed = config.seed
    ..hotExpertBytes = config.hotExpertBytes
    ..memoryBudgetMb = config.memoryBudgetMb
    ..reuseCache = config.reuseCache ? 1 : 0
    ..thinking = config.thinking
    ..moeCacheMb = config.moeCacheMb
    ..moeCacheCpuShare = config.moeCacheCpuShare
    ..specNgram = config.specNgram;
}

// ---------------------------------------------------------------------------
// Worker isolate
// ---------------------------------------------------------------------------

@pragma('vm:entry-point')
void _engineWorkerMain(SendPort host) {
  final commands = ReceivePort();
  host.send(_ReadyMsg(commands.sendPort));

  final b = FastelBindings(openFastelLibrary());
  Pointer<Void> engine = nullptr;

  commands.listen((Object? message) {
    switch (message) {
      case _OpenReq(:final path, :final config):
        final cfg = calloc<FastelConfigNative>();
        final out = calloc<FastelModelInfoNative>();
        final cPath = path.toNativeUtf8();
        try {
          _fillConfig(cfg.ref, config);

          final prc = b.plan(cPath, cfg, out);
          if (prc == FastelStatus.outOfMemory) {
            host.send(_OpenErrMsg(
                prc, 'this model does not fit on this device'));
            return;
          }
          if (prc != FastelStatus.ok) {
            host.send(_OpenErrMsg(prc, FastelStatus.describe(prc)));
            return;
          }
          final info = ModelInfo.fromNative(out);

          engine = b.create(cfg, nullptr, nullptr);
          if (engine == nullptr) {
            host.send(_OpenErrMsg(
                FastelStatus.internal, 'failed to create engine'));
            return;
          }

          final rc = b.load(engine, cPath);
          if (rc != FastelStatus.ok) {
            final detail = _lastError(b, engine);
            b.destroy(engine);
            engine = nullptr;
            host.send(_OpenErrMsg(
                rc, detail.isEmpty ? FastelStatus.describe(rc) : detail));
            return;
          }

          if (config.draftModelPath.isNotEmpty && config.draftTokens > 0) {
            final cDraft = config.draftModelPath.toNativeUtf8();
            try {
              // Optional lossless draft model. Returns non-zero (and frees itself)
              // if vocab does not match; older DLLs throw ArgumentError.
              b.setDraftModel(engine, cDraft, config.draftTokens);
            } catch (_) {
              // Draft is optional: never block loading the target model.
            } finally {
              calloc.free(cDraft);
            }
          }

          host.send(_OpenOkMsg(engine.address, info.toJson()));
        } finally {
          calloc.free(cPath);
          calloc.free(out);
          calloc.free(cfg);
        }

      case _ChatReq(:final id, :final messages, :final sampling):
        if (engine == nullptr) {
          host.send(_ChatEndMsg(id, FastelStatus.invalidArg, 'no model loaded'));
          return;
        }
        final arena = Arena();
        NativeCallable<TokenCbC>? callable;
        try {
          final n = messages.length;
          final msgs = arena<FastelMessageNative>(n);
          for (var i = 0; i < n; i++) {
            msgs[i]
              ..role = messages[i].role.toNativeUtf8(allocator: arena)
              ..content = messages[i].content.toNativeUtf8(allocator: arena);
          }

          final sp = arena<FastelSamplingNative>();
          sp.ref
            ..temperature = sampling.temperature
            ..topP = sampling.topP
            ..minP = sampling.minP
            ..repeatPenalty = sampling.repeatPenalty
            ..topK = sampling.topK
            ..maxTokens = sampling.maxTokens
            ..seed = sampling.seed;

          callable = NativeCallable<TokenCbC>.isolateLocal(
            (Pointer<Uint8> piece, int len, Pointer<Void> _) {
              if (len <= 0) return 0;
              host.send(_TokenMsg(
                  id, utf8.decode(piece.asTypedList(len), allowMalformed: true)));
              return 0;
            },
            exceptionalReturn: -1,
          );

          final rc =
              b.chat(engine, msgs, n, sp, callable.nativeFunction, nullptr);
          if (rc != FastelStatus.ok) {
            final detail = _lastError(b, engine);
            host.send(_ChatEndMsg(
                id, rc, detail.isEmpty ? FastelStatus.describe(rc) : detail));
          } else {
            host.send(_ChatEndMsg(id, 0, ''));
          }
        } finally {
          callable?.close();
          arena.releaseAll();
        }

      case _CancelReq():
        if (engine != nullptr) b.cancel(engine);

      case _ResetReq(:final id):
        if (engine == nullptr) {
          host.send(_ErrMsg(id, FastelStatus.invalidArg, 'no model loaded'));
        } else {
          final rc = b.reset(engine);
          if (rc == FastelStatus.ok) {
            host.send(_ResultMsg(id, null));
          } else {
            host.send(_ErrMsg(id, rc, FastelStatus.describe(rc)));
          }
        }

      case _BenchReq(:final id, :final tokens):
        if (engine == nullptr) {
          host.send(_ErrMsg(id, FastelStatus.invalidArg, 'no model loaded'));
          return;
        }
        final bench = calloc<FastelBenchNative>();
        try {
          final rc = b.benchmark(engine, tokens, bench);
          if (rc != FastelStatus.ok) {
            host.send(_ErrMsg(id, rc, _lastError(b, engine)));
          } else {
            final r = bench.ref;
            host.send(_ResultMsg(
              id,
              BenchResult(
                ttftMs: r.ttftMs,
                decodeTps: r.decodeTps,
                prefillTps: r.prefillTps,
                promptTokens: r.nPrompt,
                generatedTokens: r.nGenerated,
                peakRssBytes: r.rssPeakBytes,
                hotHitRate: r.hotHitRate,
              ).toJson(),
            ));
          }
        } finally {
          calloc.free(bench);
        }

      case _MemoryReq(:final id):
        if (engine == nullptr) {
          host.send(_ErrMsg(id, FastelStatus.invalidArg, 'no model loaded'));
          return;
        }
        final mem = calloc<FastelMemoryNative>();
        try {
          final rc = b.memory(engine, mem);
          if (rc != FastelStatus.ok) {
            host.send(_ErrMsg(id, rc, FastelStatus.describe(rc)));
          } else {
            final r = mem.ref;
            host.send(_ResultMsg(
              id,
              MemoryStats(
                rssBytes: r.rssBytes,
                hotBytes: r.hotBytes,
                hotExperts: r.hotExperts,
                hotHits: r.hotHits,
                hotMisses: r.hotMisses,
                flashReadBytes: r.flashReadBytes,
                wsLimitBytes: r.wsLimitBytes,
              ).toJson(),
            ));
          }
        } finally {
          calloc.free(mem);
        }

      case _DisposeReq(:final id):
        if (engine != nullptr) {
          b.destroy(engine);
          engine = nullptr;
        }
        host.send(_ResultMsg(id, null));
        commands.close();
    }
  });
}

String _lastError(FastelBindings b, Pointer<Void> engine) {
  if (engine == nullptr) return '';
  final p = b.lastError(engine);
  if (p == nullptr) return '';
  try {
    return p.toDartString();
  } catch (_) {
    return '';
  }
}

// ---------------------------------------------------------------------------
// Messages (keep them tiny: they cross isolate boundaries once per token)
// ---------------------------------------------------------------------------

class _ReadyMsg {
  const _ReadyMsg(this.cmd);
  final SendPort cmd;
}

class _OpenReq {
  const _OpenReq(this.id, this.path, this.config);
  final int id;
  final String path;
  final EngineConfig config;
}

class _OpenOkMsg {
  const _OpenOkMsg(this.address, this.info);
  final int address;
  final Map<String, Object?> info;
}

class _OpenErrMsg {
  const _OpenErrMsg(this.code, this.message);
  final int code;
  final String message;
}

class _ChatReq {
  const _ChatReq(this.id, this.messages, this.sampling);
  final int id;
  final List<ChatMessage> messages;
  final SamplingParams sampling;
}

class _TokenMsg {
  const _TokenMsg(this.id, this.text);
  final int id;
  final String text;
}

class _ChatEndMsg {
  const _ChatEndMsg(this.id, this.code, this.message);
  final int id;
  final int code;
  final String message;
}

class _CancelReq {
  const _CancelReq();
}

class _ResetReq {
  const _ResetReq(this.id);
  final int id;
}

class _BenchReq {
  const _BenchReq(this.id, this.tokens);
  final int id;
  final int tokens;
}

class _MemoryReq {
  const _MemoryReq(this.id);
  final int id;
}

class _DisposeReq {
  const _DisposeReq(this.id);
  final int id;
}

class _ResultMsg {
  const _ResultMsg(this.id, this.payload);
  final int id;
  final Object? payload;
}

class _ErrMsg {
  const _ErrMsg(this.id, this.code, this.message);
  final int id;
  final int code;
  final String message;
}

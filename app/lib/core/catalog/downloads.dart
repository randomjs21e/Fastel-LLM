import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:fastel_core/fastel_core.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:material_ui/material_ui.dart';

import '../platform/app_paths.dart';
import 'catalog.dart';
import 'model_store.dart';

enum DownloadState { idle, running, done, failed, cancelled }

/// Starts/stops the Android foreground service that keeps the process alive
/// while a model is downloading in the background.
///
/// No-op on desktop platforms.
abstract final class BackgroundDownloadService {
  static const _channel = MethodChannel('ai.fastel/system');

  static Future<void> start() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('startDownloadService');
    } catch (_) {
      // Not fatal: the download still runs while the app is in the foreground.
    }
  }

  static Future<void> stop() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('stopDownloadService');
    } catch (_) {
      // Ignore: the service may already be gone.
    }
  }
}

/// One in-flight download. The UI observes it directly.
class DownloadTask extends ChangeNotifier {
  DownloadTask({
    required this.model,
    required this.variant,
    required this.onFinished,
    this.token,
  });

  final CatalogModel model;
  final ModelVariant variant;
  final Future<void> Function(DownloadTask task) onFinished;

  /// Optional Hugging Face token for gated repositories.
  final String? token;

  DownloadState state = DownloadState.idle;
  int received = 0;
  int total = 0;
  String? error;
  DateTime _lastNotify = DateTime.fromMillisecondsSinceEpoch(0);
  Completer<void>? _completer;
  HttpClient? _client;
  int _sessionReceived = 0;

  double get progress => total <= 0 ? 0 : (received / total).clamp(0.0, 1.0);

  int get bytesPerSecond {
    final started = _startedAt;
    if (started == null) return 0;
    final seconds = DateTime.now().difference(started).inMilliseconds / 1000;
    if (seconds <= 0) return 0;
    return (_sessionReceived / seconds).round();
  }

  DateTime? _startedAt;

  File get _target => File(
      '${AppPaths.modelsDir.path}${Platform.pathSeparator}${variant.fileName}');

  File get _part => File('${_target.path}.part');

  Future<void> start() {
    final running = _completer;
    if (running != null) return running.future;
    final completer = Completer<void>();
    _completer = completer;
    _run().then((_) {
      if (!completer.isCompleted) completer.complete();
    }).catchError((Object e) {
      // An error after a successful transfer (e.g. index write) must not flip
      // a finished download back to "failed".
      if (state == DownloadState.running) {
        error = e.toString();
        state = DownloadState.failed;
        notifyListeners();
      }
      if (!completer.isCompleted) completer.complete();
    });
    return completer.future;
  }

  void cancel() {
    state = DownloadState.cancelled;
    _client?.close(force: true);
  }

  Future<void> _run() async {
    state = DownloadState.running;
    error = null;
    _startedAt = DateTime.now();
    _sessionReceived = 0;
    notifyListeners();

    final target = _target;
    final part = _part;
    await part.parent.create(recursive: true);

    // Resume from the bytes already on disk when possible.
    var resumeFrom = part.existsSync() ? part.lengthSync() : 0;

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    _client = client;
    IOSink? sink;
    try {
      final request = await client.getUrl(Uri.parse(variant.downloadUrl));
      request.headers.set(HttpHeaders.userAgentHeader, 'Fastel/0.1');
      final auth = token;
      if (auth != null && auth.isNotEmpty) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $auth');
      }
      if (resumeFrom > 0) {
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=$resumeFrom-');
      }

      final response = await request.close();
      if (response.statusCode != 200 && response.statusCode != 206) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      // A 200 means the server ignored the Range header: restart cleanly.
      final resumed = response.statusCode == 206 && resumeFrom > 0;
      if (!resumed) resumeFrom = 0;

      sink = part.openWrite(mode: resumed ? FileMode.append : FileMode.write);
      received = resumeFrom;
      total = response.contentLength > 0
          ? resumeFrom + response.contentLength
          : math.max(variant.bytes, resumeFrom);

      await for (final chunk in response) {
        if (state == DownloadState.cancelled) {
          throw const _Cancelled();
        }
        sink.add(chunk);
        received += chunk.length;
        _sessionReceived += chunk.length;
        _notifyThrottled();
      }
      await sink.flush();
      await sink.close();
      sink = null;

      if (target.existsSync()) await target.delete();
      await part.rename(target.path);

      state = DownloadState.done;
      total = received;
      notifyListeners();
      await onFinished(this);
    } on _Cancelled {
      await _closeSink(sink);
      await _discardPart(part);
      state = DownloadState.cancelled;
      notifyListeners();
    } catch (e) {
      await _closeSink(sink);
      if (state == DownloadState.cancelled) {
        await _discardPart(part);
        notifyListeners();
      } else {
        // Keep the .part file: a retry resumes where this attempt stopped.
        error = e.toString();
        state = DownloadState.failed;
        notifyListeners();
      }
    } finally {
      client.close(force: true);
      _client = null;
    }
  }

  static Future<void> _closeSink(IOSink? sink) async {
    if (sink == null) return;
    try {
      await sink.flush();
      await sink.close();
    } catch (_) {
      // The sink is already broken; nothing else to do.
    }
  }

  static Future<void> _discardPart(File part) async {
    if (!part.existsSync()) return;
    try {
      await part.delete();
    } on FileSystemException {
      // A leftover .part file is harmless.
    }
  }

  void _notifyThrottled() {
    final now = DateTime.now();
    if (now.difference(_lastNotify).inMilliseconds < 120) return;
    _lastNotify = now;
    notifyListeners();
  }
}

class _Cancelled implements Exception {
  const _Cancelled();
}

/// Owns the single active download (the product never runs two at once: the
/// radio and the flash controller are shared, so serialising is faster).
///
/// The task keeps running while the user moves between tabs, and its metadata
/// is persisted so an interrupted download resumes after an app restart.
class DownloadManager extends ChangeNotifier {
  DownloadManager({required this.store});

  final ModelStore store;
  DownloadTask? _task;

  DownloadTask? get active => _task;

  bool get isBusy => _task != null && _task!.state == DownloadState.running;

  /// Throws [StateError] if a download is already running or there is not
  /// enough free space.
  Future<void> start(
    CatalogModel model,
    ModelVariant variant, {
    String? token,
  }) async {
    if (isBusy) throw StateError('a download is already running');

    final needed = variant.bytes * 1.05;
    final free = await _freeBytes();
    if (free > 0 && free < needed) {
      throw StateError(
          'not enough free storage: need ${(needed / 1e9).toStringAsFixed(1)} GB');
    }

    final task = _createTask(model, variant, token);
    _task = task;
    task.addListener(_onTaskChanged);
    notifyListeners();

    await _writePending(model, variant, token);
    await BackgroundDownloadService.start();
    try {
      await task.start();
    } finally {
      await BackgroundDownloadService.stop();
      if (task.state == DownloadState.done ||
          task.state == DownloadState.cancelled) {
        await clearPending();
      }
      notifyListeners();
    }
  }

  /// Resumes a download that was interrupted by an app restart.
  Future<void> restore() async {
    if (_task != null) return;
    final file = AppPaths.pendingDownloadFile;
    if (!file.existsSync()) return;

    try {
      final json = jsonDecode(await file.readAsString()) as Map<String, Object?>;
      final fileName = json['fileName'] as String? ?? '';
      final url = json['url'] as String? ?? '';
      if (fileName.isEmpty || url.isEmpty) {
        await clearPending();
        return;
      }

      final target = File(
          '${AppPaths.modelsDir.path}${Platform.pathSeparator}$fileName');
      final part = File('${target.path}.part');

      // The file finished while the app was closed.
      if (target.existsSync() && target.lengthSync() > 0) {
        final installed = InstalledModel(
          fileName: fileName,
          displayName: json['displayName'] as String? ?? fileName,
          repoId: json['repoId'] as String? ?? '',
          quant: json['quant'] as String? ?? 'GGUF',
          bytes: target.lengthSync(),
          addedAt: DateTime.now(),
          architecture: json['architecture'] as String? ?? '',
        );
        await store.add(installed);
        unawaited(store.probe(installed));
        await clearPending();
        return;
      }

      // Nothing on disk to resume; drop the stale record.
      if (!part.existsSync()) {
        await clearPending();
        return;
      }

      final variant = ModelVariant(
        fileName: fileName,
        quant: json['quant'] as String? ?? 'GGUF',
        bytes: (json['bytes'] as num?)?.toInt() ?? 0,
        downloadUrl: url,
      );
      final model = CatalogModel(
        repoId: json['repoId'] as String? ?? '',
        displayName: json['displayName'] as String? ?? fileName,
        author: json['author'] as String? ?? '',
        downloads: 0,
        likes: 0,
        license: json['license'] as String? ?? 'unknown',
        languages: const [],
        architecture: json['architecture'] as String? ?? '',
        parameters: 0,
        contextTrain: 0,
        variants: [variant],
        isMoe: json['isMoe'] as bool? ?? false,
      );

      final task = _createTask(model, variant, json['token'] as String?);
      _task = task;
      task.addListener(_onTaskChanged);
      notifyListeners();

      await BackgroundDownloadService.start();
      try {
        await task.start();
      } finally {
        await BackgroundDownloadService.stop();
        if (task.state == DownloadState.done ||
            task.state == DownloadState.cancelled) {
          await clearPending();
        }
      }
    } catch (_) {
      await clearPending();
    }
  }

  DownloadTask _createTask(
    CatalogModel model,
    ModelVariant variant,
    String? token,
  ) {
    return DownloadTask(
      model: model,
      variant: variant,
      token: token,
      onFinished: (task) async {
        final installed = InstalledModel(
          fileName: variant.fileName,
          displayName: model.cleanName,
          repoId: model.repoId,
          quant: variant.quant,
          bytes: task.total > 0 ? task.total : variant.bytes,
          addedAt: DateTime.now(),
          architecture: model.architecture,
        );
        await store.add(installed);
        // Read the GGUF header in the background so the card can show exact
        // dense/expert shares without blocking the UI when the sheet opens.
        unawaited(store.probe(installed));
        await clearPending();
      },
    );
  }

  void cancel() {
    final task = _task;
    if (task == null) return;
    task.cancel();
  }

  void clearFinished() {
    final task = _task;
    if (task == null) return;
    if (task.state == DownloadState.running) return;
    task.removeListener(_onTaskChanged);
    _task = null;
    notifyListeners();
  }

  Future<void> clearPending() async {
    final file = AppPaths.pendingDownloadFile;
    if (!file.existsSync()) return;
    try {
      await file.delete();
    } on FileSystemException {
      // Best effort.
    }
  }

  Future<void> _writePending(
    CatalogModel model,
    ModelVariant variant,
    String? token,
  ) async {
    try {
      await AppPaths.pendingDownloadFile.writeAsString(jsonEncode({
        'repoId': model.repoId,
        'displayName': model.displayName,
        'author': model.author,
        'license': model.license,
        'architecture': model.architecture,
        'isMoe': model.isMoe,
        'fileName': variant.fileName,
        'quant': variant.quant,
        'bytes': variant.bytes,
        'url': variant.downloadUrl,
        'token': token ?? '',
      }));
    } on FileSystemException {
      // A missing resume record only costs us the resume, not the download.
    }
  }

  void _onTaskChanged() => notifyListeners();

  Future<int> _freeBytes() async {
    try {
      final profile = await FastelEngine.deviceInfo(
        storagePath: AppPaths.modelsDir.path,
      );
      return profile.storageFreeBytes;
    } catch (_) {
      return 0;
    }
  }
}
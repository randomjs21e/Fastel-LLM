import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../platform/app_paths.dart';

/// Default local Fastel Server endpoint (Engine A / tandem.cpp, port 11435).
const String kFastelServerId = 'fastel-server';
const String kFastelServerLabel = 'Fastel Server (yerli)';
const String kFastelServerHost = '127.0.0.1';
const int kFastelServerPort = 11435;
const String kFastelServerBaseUrl = 'http://127.0.0.1:11435/v1';
const String kFastelServerApiKey = 'fastel';
const String kFastelServerDefaultModel = 'qwen3-30b-a3b';

/// Android defaults / allowed phone profiles. The big desktop MoE models are
/// hidden on Android by default; Gemma 4 E2B-it is the phone model.
const String kFastelAndroidDefaultModel = 'gemma-4-e2b';

/// Name of the `llama-server` executable packaged into `jniLibs` (Android
/// extracts it into `nativeLibraryDir` as an executable `.so`).
const String kFastelAndroidServerLib = 'libfastel_llama_server.so';

/// The launcher's profiles file (kept in sync with the embedded defaults; its
/// `server_exe` is also one of the executable search candidates).
const String kFastelProfilesJsonPath = r'D:\Fastel\fastel_server\profiles.json';

/// One tuned Fastel Server model profile.
class FastelServerProfile {
  const FastelServerProfile({
    required this.key,
    required this.title,
    required this.fileName,
    this.draft,
    this.args = const [],
    this.env = const {},
  });

  /// Server `--alias` and CLI key used by `fastel_server.py run <key>`.
  final String key;
  final String title;

  /// GGUF file name inside the models folder (`InstalledModel.fileName`).
  final String fileName;

  /// Optional draft model file (Gemma 4 E2B MTP helper).
  final String? draft;
  final List<String> args;
  final Map<String, String> env;
}

/// Embedded profiles mirroring `D:\Fastel\fastel_server\profiles.json`
/// (2026-12-31 tuned profiles, Engine A / tandem.cpp).
const Map<String, FastelServerProfile> kFastelServerProfiles = {
  'qwen3-30b-a3b': FastelServerProfile(
    key: 'qwen3-30b-a3b',
    title: 'Qwen3-30B-A3B (30B-A3B · Q4)',
    fileName: 'Qwen3-30B-A3B-Instruct-2507-UD-Q4_K_XL.gguf',
    args: [
      '-c',
      '4096',
      '-fa',
      'on',
      '-ctk',
      'q8_0',
      '-ctv',
      'q8_0',
      '--moe-cache-margin-mib',
      '256',
    ],
    env: {
      'LLAMA_LAYER_MAJOR': '1',
      'LLAMA_MOE_ZERO_SPLIT': '1',
      'LLAMA_MOE_STORE_AUTO': '1',
      'LLAMA_MOE_ARENA_MIB': 'auto',
      'LLAMA_MOE_STREAM_FILE': '1',
      'LLAMA_MOE_WILLNEED': '1',
    },
  ),
  'glm-4.7-flash': FastelServerProfile(
    key: 'glm-4.7-flash',
    title: 'GLM-4.7-Flash (31B · Q4)',
    fileName: 'GLM-4.7-Flash-UD-Q4_K_XL.gguf',
    args: ['-c', '4096', '-fa', 'on', '-ctk', 'q8_0', '-ctv', 'q8_0', '-rea', 'off'],
    env: {
      'LLAMA_LAYER_MAJOR': '1',
      'LLAMA_MOE_CPU': '0.5',
      'LLAMA_MOE_PREFILL_CPU': '0.5',
      'LLAMA_MOE_STORE_AUTO': '1',
      'LLAMA_MOE_ARENA_MIB': 'auto',
      'LLAMA_MOE_STREAM_FILE': '1',
      'LLAMA_MOE_WILLNEED': '1',
    },
  ),
  'qwen3-next-80b': FastelServerProfile(
    key: 'qwen3-next-80b',
    title: 'Qwen3-Next-80B-A3B (80B · Q2_K_XL)',
    fileName: 'Qwen3-Next-80B-A3B-Instruct-UD-Q2_K_XL.gguf',
    args: [],
    env: {
      'LLAMA_LAYER_MAJOR': '1',
      'LLAMA_MOE_STORE_AUTO': '1',
      'LLAMA_MOE_ARENA_MIB': 'auto',
      'LLAMA_MOE_STREAM_FILE': '1',
      'LLAMA_MOE_WILLNEED': '1',
    },
  ),
  'gpt-oss-120b': FastelServerProfile(
    key: 'gpt-oss-120b',
    title: 'gpt-oss-120b (MoE · MXFP4)',
    fileName: 'gpt-oss-120b-MXFP4.gguf',
    args: [],
    env: {
      'LLAMA_LAYER_MAJOR': '1',
      'LLAMA_MOE_STORE_AUTO': '1',
      'LLAMA_MOE_ARENA_MIB': 'auto',
      'LLAMA_MOE_STREAM_FILE': '1',
      'LLAMA_MOE_WILLNEED': '1',
    },
  ),
  'gemma-4-e2b': FastelServerProfile(
    key: 'gemma-4-e2b',
    title: 'Gemma 4 E2B-it (Telefon · 4B sinfi)',
    fileName: 'gemma-4-E2B-it-Q4_K_M.gguf',
    draft: 'mtp-gemma-4-E2B-it.gguf',
    args: [
      '-ngl',
      '99',
      '-c',
      '16384',
      '-np',
      '1',
      '-bs',
      '--spec-type',
      'draft-mtp',
      '--spec-draft-sampling',
      'probabilistic',
      '--spec-draft-n-max',
      '3',
      '-rea',
      'off',
    ],
    env: {},
  ),
  'qwen2.5-7b': FastelServerProfile(
    key: 'qwen2.5-7b',
    title: 'Qwen2.5-7B-Instruct (7B)',
    fileName: 'Qwen2.5-7B-Instruct-Q4_K_M.gguf',
    args: ['-ngl', '99', '-c', '8192', '-np', '1', '-bs'],
    env: {},
  ),
};

/// Pure helpers shared by the app, tests and the model store.
abstract final class FastelServerProfiles {
  static List<String> get keys => kFastelServerProfiles.keys.toList(growable: false);

  static bool isKnownKey(String key) => kFastelServerProfiles.containsKey(key.trim());

  static FastelServerProfile? profile(String key) =>
      kFastelServerProfiles[key.trim()];

  static String? keyForFile(String fileName) {
    final name = fileName.trim();
    if (name.isEmpty) return null;
    for (final p in kFastelServerProfiles.values) {
      if (p.fileName == name) return p.key;
    }
    return null;
  }

  static String? fileNameForKey(String key) =>
      kFastelServerProfiles[key.trim()]?.fileName;

  static String? titleForKey(String key) =>
      kFastelServerProfiles[key.trim()]?.title;

  static String titleForFile(String fileName) {
    final key = keyForFile(fileName);
    return key == null ? fileName : kFastelServerProfiles[key]!.title;
  }

  /// Phone-friendly profiles shown/allowed on Android by default.
  static const Set<String> androidKeys = {'gemma-4-e2b', 'qwen2.5-7b'};

  static bool isAllowedOnAndroid(String key) => androidKeys.contains(key.trim());

  /// Maps a stored/requested key to a valid key for the current platform:
  /// Android only accepts [androidKeys] (anything else → `gemma-4-e2b`);
  /// desktop accepts any known key (unknown → `qwen3-30b-a3b`).
  static String normalizeKeyForPlatform(
    String rawKey, {
    required bool android,
    String? androidDefaultKey,
  }) {
    final k = rawKey.trim();
    if (android) {
      return androidKeys.contains(k)
          ? k
          : (androidDefaultKey ?? kFastelAndroidDefaultModel);
    }
    return isKnownKey(k) ? k : kFastelServerDefaultModel;
  }

  /// Android CPU args per key (no desktop MoE env/flags; `-rea off` is
  /// supported by the bundled llama.cpp build; MTP draft is omitted for now).
  static List<String> androidArgsFor(String key) {
    switch (key.trim()) {
      case 'gemma-4-e2b':
        return const ['-c', '2048', '-t', '4', '-fa', 'on', '-rea', 'off'];
      case 'qwen2.5-7b':
        return const ['-c', '2048', '-t', '4', '-fa', 'on'];
      default:
        // Other lineup keys (best effort if a user side-loaded the file).
        return const ['-c', '2048', '-t', '4', '-fa', 'on', '-rea', 'off'];
    }
  }
}

/// Fully resolved process launch description (pure, testable on any host).
class FastelLaunchSpec {
  const FastelLaunchSpec({
    required this.executable,
    required this.arguments,
    required this.environment,
    required this.workingDirectory,
    this.usesDraft = false,
  });

  final String executable;
  final List<String> arguments;
  final Map<String, String> environment;
  final String workingDirectory;
  final bool usesDraft;
}

/// Builds the launch spec for desktop (Engine A / tandem.cpp) or Android
/// (bundled llama.cpp `llama-server` in `nativeLibraryDir`).
///
/// [platform] is `'android'` or anything else for desktop. On Android the
/// desktop profile `args`/`env` are NOT used; Android CPU args come from
/// [FastelServerProfiles.androidArgsFor], `LD_LIBRARY_PATH` points at the
/// native library folder and the MTP draft is omitted unless
/// [androidIncludeDraft] is explicitly true.
FastelLaunchSpec buildFastelLaunchSpec({
  required String platform,
  required String key,
  required String executablePath,
  required String modelPath,
  required String host,
  required int port,
  FastelServerProfile? profile,
  String? draftPath,
  Map<String, String>? baseEnvironment,
  bool androidIncludeDraft = false,
}) {
  final android = platform == 'android';
  final exeDir = File(executablePath).parent.path;
  final args = <String>[
    '--host',
    host,
    '--port',
    '$port',
    '-m',
    modelPath,
    '--alias',
    key,
    '--jinja',
  ];
  final env = <String, String>{...(baseEnvironment ?? Platform.environment)};
  var usesDraft = false;
  if (android) {
    if (androidIncludeDraft && draftPath != null && draftPath.trim().isNotEmpty) {
      args.addAll(['-md', draftPath]);
      usesDraft = true;
    }
    args.addAll(FastelServerProfiles.androidArgsFor(key));
    final oldLd = env['LD_LIBRARY_PATH'] ?? '';
    env['LD_LIBRARY_PATH'] = oldLd.isEmpty ? exeDir : '$exeDir:$oldLd';
  } else {
    if (draftPath != null && draftPath.trim().isNotEmpty) {
      args.addAll(['-md', draftPath]);
      usesDraft = true;
    }
    args.addAll(profile?.args ?? const []);
    env.addAll(profile?.env ?? const {});
    final pathKey = env.keys.firstWhere(
      (k) => k.toUpperCase() == 'PATH',
      orElse: () => 'PATH',
    );
    final oldPath = env[pathKey] ?? '';
    final pathSep = Platform.isWindows ? ';' : ':';
    env[pathKey] = oldPath.isEmpty ? exeDir : '$exeDir$pathSep$oldPath';
  }
  return FastelLaunchSpec(
    executable: executablePath,
    arguments: args,
    environment: env,
    workingDirectory: exeDir,
    usesDraft: usesDraft,
  );
}

class FastelServerStartResult {
  const FastelServerStartResult({
    required this.ok,
    this.key,
    this.reused = false,
    this.error,
  });

  final bool ok;

  /// Actual server alias (may differ from the requested key when an unmanaged
  /// Fastel Server is already running another known model).
  final String? key;

  /// True when an already-running server was reused instead of spawned.
  final bool reused;
  final String? error;
}

/// Manages the bundled Fastel Server child process.
///
/// Desktop: Engine A `tandem-server.exe`.
/// Android: bundled llama.cpp `llama-server`, packaged as
/// `libfastel_llama_server.so` in `jniLibs` and run from `nativeLibraryDir`
/// with `LD_LIBRARY_PATH=<nativeLibraryDir>` and Android CPU args.
///
/// - Spawns `tandem-server.exe --host 127.0.0.1 --port 11435 -m MODEL
///   --alias KEY --jinja [-md DRAFT] ...profile.args` with the profile env
///   merged over the inherited environment and the exe folder prepended to PATH.
/// - Polls `GET /health` until 200 or the process exits.
/// - If a Fastel Server is already listening on 11435 (e.g. started manually
///   via `start_fastel.bat`), it is reused without spawning; a different known
///   alias is reported back so the caller can switch to it.
/// - `stop()` only kills the child process we spawned; an adopted external
///   server is left running.
class FastelServerManager {
  FastelServerManager({
    Map<String, FastelServerProfile>? profiles,
    this.host = kFastelServerHost,
    this.port = kFastelServerPort,
    this.modelsDirOverride,
    this.executableOverride,
    this.pollInterval = const Duration(milliseconds: 500),
    this.startTimeout = const Duration(seconds: 120),
  }) : profiles = profiles ?? kFastelServerProfiles;

  final Map<String, FastelServerProfile> profiles;
  final String host;
  final int port;
  final String? modelsDirOverride;
  final String? executableOverride;
  final Duration pollInterval;
  final Duration startTimeout;

  static const MethodChannel _systemChannel = MethodChannel('ai.fastel/system');

  String? _androidNativeLibraryDir;
  String? _androidExecutablePath;

  Process? _process;
  String? _currentKey;
  bool _startedByUs = false;
  bool _processAlive = false;
  bool _starting = false;
  bool _stopping = false;
  int? _lastExitCode;
  String? _error;

  String? get currentKey => _currentKey;
  bool get startedByUs => _startedByUs && _processAlive;
  bool get isStarting => _starting;
  String? get error => _error;

  /// True while a server is (or appears to be) serving on the port.
  bool get isRunning {
    if (_currentKey == null) return false;
    if (_startedByUs) return _processAlive;
    return true;
  }

  String get baseUrl => 'http://$host:$port/v1';
  Uri get _healthUri => Uri.parse('http://$host:$port/health');
  Uri get _modelsUri => Uri.parse('http://$host:$port/v1/models');

  String get modelsDir => modelsDirOverride ?? AppPaths.modelsDir.path;

  /// Desktop: first existing tandem-server.exe candidate. Android: the
  /// extracted `libfastel_llama_server.so` (resolved asynchronously at start).
  String? get executablePath => Platform.isAndroid
      ? _androidExecutablePath
      : (executableOverride ?? resolveExecutablePath());

  bool get isAvailable {
    if (Platform.isAndroid) {
      // The server executable is packaged in the APK's jniLibs; the exact
      // extracted path is resolved from nativeLibraryDir in `start()`.
      return true;
    }
    final path = executablePath;
    return path != null && File(path).existsSync();
  }

  /// Resolves `nativeLibraryDir` through the `ai.fastel/system` channel and
  /// returns `<nativeLibraryDir>/libfastel_llama_server.so`.
  Future<String?> _resolveAndroidExecutable() async {
    var dir = _androidNativeLibraryDir;
    if (dir == null || dir.isEmpty) {
      try {
        final raw = await _systemChannel.invokeMethod<String>('nativeLibraryDir');
        if (raw != null && raw.trim().isNotEmpty) {
          dir = raw.trim();
          _androidNativeLibraryDir = dir;
        }
      } catch (_) {
        dir = null;
      }
    }
    if (dir == null || dir.isEmpty) return null;
    final exe = _join(dir, kFastelAndroidServerLib);
    _androidExecutablePath = exe;
    return exe;
  }

  /// Candidate order: env override → `<app dir>\engine\tandem-server.exe` →
  /// launcher folder `fastel_server\engine\tandem-server.exe` → engine fork
  /// release folder → `server_exe` from `profiles.json`.
  static List<String> executableCandidates({
    String? envExe,
    String? resolvedExecutable,
    String? profilesJsonPath,
  }) {
    final sep = Platform.pathSeparator;
    final env = envExe ?? Platform.environment['FASTEL_SERVER_EXE'] ?? '';
    final exe = resolvedExecutable ?? Platform.resolvedExecutable;
    final dir = File(exe).parent.path;
    final out = <String>[];
    void add(String p) {
      final t = p.trim();
      if (t.isNotEmpty && !out.contains(t)) out.add(t);
    }

    add(env);
    add('$dir${sep}engine${sep}tandem-server.exe');
    add(r'D:\Fastel\fastel_server\engine\tandem-server.exe');
    add(r'D:\Fastel\forks\engine-a-tandem\release\tandem\tandem-server.exe');
    final profilesPath = (profilesJsonPath ?? '').trim().isNotEmpty
        ? profilesJsonPath!.trim()
        : kFastelProfilesJsonPath;
    final fromProfiles = serverExeFromProfilesJson(profilesPath);
    if (fromProfiles != null) add(fromProfiles);
    return out;
  }

  /// Reads `server_exe` from a Fastel launcher `profiles.json` (best effort).
  static String? serverExeFromProfilesJson(String path) {
    try {
      final f = File(path);
      if (!f.existsSync()) return null;
      final raw = jsonDecode(f.readAsStringSync());
      if (raw is Map) {
        final v = raw['server_exe'];
        if (v is String && v.trim().isNotEmpty) return v.trim();
      }
    } catch (_) {
      // Malformed/missing file: fall back to the other candidates.
    }
    return null;
  }

  static String? resolveExecutablePath({
    String? envExe,
    String? resolvedExecutable,
    String? profilesJsonPath,
    bool Function(String path)? fileExists,
  }) {
    final exists = fileExists ?? (String p) => File(p).existsSync();
    for (final p in executableCandidates(
      envExe: envExe,
      resolvedExecutable: resolvedExecutable,
      profilesJsonPath: profilesJsonPath,
    )) {
      if (exists(p)) return p;
    }
    return null;
  }

  Future<FastelServerStartResult> start(
    String rawKey, {
    Duration? timeout,
    void Function(String key)? onSpawned,
  }) async {
    final fallbackKey = Platform.isAndroid
        ? kFastelAndroidDefaultModel
        : kFastelServerDefaultModel;
    final key = rawKey.trim().isEmpty ? fallbackKey : rawKey.trim();
    final profile = profiles[key];
    if (profile == null) {
      _error = 'Naməlum Fastel Server modeli: $key';
      return FastelServerStartResult(ok: false, error: _error);
    }
    if (_starting) {
      _error = 'Fastel Server artıq başladılır...';
      return FastelServerStartResult(ok: false, error: _error);
    }
    final totalTimeout = timeout ?? startTimeout;
    _starting = true;
    _error = null;
    try {
      // Already running what was asked (managed by us)?
      if (_currentKey == key && _startedByUs) {
        if (_processAlive && await _httpHealthy(_healthUri)) {
          return FastelServerStartResult(ok: true, key: key, reused: true);
        }
        await _killChild();
      } else if (_currentKey == key && !_startedByUs) {
        final probe = await _probeModels();
        if (probe.reachable && probe.alias == key && await _httpHealthy(_healthUri)) {
          return FastelServerStartResult(ok: true, key: key, reused: true);
        }
        _forgetAdopted();
      }

      // Switching models: stop our previous child first.
      if (_startedByUs && _process != null) {
        await _killChild();
      }

      // An unmanaged server already listening on the port?
      final models = await _probeModels();
      if (models.reachable) {
        final alias = models.alias;
        if (alias == key && await _httpHealthy(_healthUri)) {
          _currentKey = key;
          _startedByUs = false;
          _process = null;
          _error = null;
          return FastelServerStartResult(ok: true, key: key, reused: true);
        }
        if (alias != null &&
            alias.isNotEmpty &&
            profiles.containsKey(alias) &&
            await _httpHealthy(_healthUri)) {
          _currentKey = alias;
          _startedByUs = false;
          _process = null;
          _error = null;
          return FastelServerStartResult(ok: true, key: alias, reused: true);
        }
        final shown = (alias == null || alias.isEmpty) ? 'naməlum' : alias;
        _error =
            'Port $port başqa server tərəfindən istifadə olunur (model: $shown). '
            'Onu dayandırın və ya Fastel Server modelini dəyişin.';
        return FastelServerStartResult(ok: false, error: _error);
      }
      if (await _httpHealthy(_healthUri)) {
        _error =
            'Port $port başqa server tərəfindən istifadə olunur '
            '(Fastel Server API-si cavab vermir).';
        return FastelServerStartResult(ok: false, error: _error);
      }
      if (await _portOpen()) {
        _error =
            'Port $port başqa proqram tərəfindən tutulub. Onu azad edin və yenidən cəhd edin.';
        return FastelServerStartResult(ok: false, error: _error);
      }

      final android = Platform.isAndroid;
      String? exe;
      if (android) {
        exe = await _resolveAndroidExecutable();
        if (exe == null) {
          _error =
              'Android nativeLibraryDir alınmadı (ai.fastel/system → '
              'nativeLibraryDir). Fastel Server mühərriki '
              '($kFastelAndroidServerLib) tapılmadı.';
          return FastelServerStartResult(ok: false, error: _error);
        }
        if (!File(exe).existsSync()) {
          _error = 'Fastel Server mühərriki tapılmadı: $exe';
          return FastelServerStartResult(ok: false, error: _error);
        }
      } else {
        exe = executablePath;
        if (exe == null || !File(exe).existsSync()) {
          _error =
              'Fastel Server mühərriki tapılmadı (tandem-server.exe). '
              'Axtarılan yerlər: ${executableCandidates().join('; ')}';
          return FastelServerStartResult(ok: false, error: _error);
        }
      }
      final modelPath = _join(modelsDir, profile.fileName);
      if (!File(modelPath).existsSync()) {
        _error = 'Model faylı tapılmadı: $modelPath';
        return FastelServerStartResult(ok: false, error: _error);
      }
      String? draftPath;
      if (!android &&
          profile.draft != null &&
          profile.draft!.trim().isNotEmpty) {
        final candidate = _join(modelsDir, profile.draft!.trim());
        if (File(candidate).existsSync()) draftPath = candidate;
      }

      final spec = buildFastelLaunchSpec(
        platform: android ? 'android' : 'desktop',
        key: key,
        executablePath: exe,
        modelPath: modelPath,
        host: host,
        port: port,
        profile: profile,
        draftPath: draftPath,
        baseEnvironment: Platform.environment,
      );

      final proc = await Process.start(
        spec.executable,
        spec.arguments,
        workingDirectory: spec.workingDirectory,
        environment: spec.environment,
        runInShell: false,
      );
      _process = proc;
      _processAlive = true;
      _startedByUs = true;
      _currentKey = key;
      _stopping = false;
      _lastExitCode = null;
      // Drain the pipes so the server can never block on a full stdout buffer.
      unawaited(proc.stdout.drain<void>());
      unawaited(proc.stderr.drain<void>());
      unawaited(
        proc.exitCode.then((code) {
          if (identical(_process, proc)) {
            _processAlive = false;
            _lastExitCode = code;
          }
        }),
      );
      onSpawned?.call(key);

      final sw = Stopwatch()..start();
      while (sw.elapsed < totalTimeout) {
        if (!_processAlive) {
          final code = _lastExitCode;
          await _killChild();
          _error =
              'Fastel Server başlamadı (proses çıxdı'
              '${code != null ? ', kod $code' : ''}). Model: $key';
          return FastelServerStartResult(ok: false, error: _error);
        }
        if (await _httpHealthy(_healthUri, timeout: const Duration(seconds: 2))) {
          return FastelServerStartResult(ok: true, key: key);
        }
        await Future<void>.delayed(pollInterval);
      }
      await _killChild();
      _error =
          'Fastel Server ${totalTimeout.inSeconds} saniyə ərzində hazır olmadı '
          '(model: $key).';
      return FastelServerStartResult(ok: false, error: _error);
    } catch (e) {
      await _killChild();
      _error = 'Fastel Server başladılmadı: $e';
      return FastelServerStartResult(ok: false, error: _error);
    } finally {
      _starting = false;
    }
  }

  /// Stops the server if we own the child process. An adopted external server
  /// is left running; only our bookkeeping is cleared.
  Future<void> stop() async {
    if (_startedByUs) {
      await _killChild();
    } else {
      _forgetAdopted();
    }
    _error = null;
  }

  /// Best-effort synchronous cleanup for app shutdown paths where awaiting is
  /// not possible (e.g. `dispose`).
  void stopSync() {
    final proc = _process;
    if (!_startedByUs || proc == null) {
      _forgetAdopted();
      return;
    }
    try {
      proc.kill(ProcessSignal.sigkill);
    } catch (_) {}
    if (Platform.isWindows) {
      try {
        unawaited(
          Process.run('taskkill', ['/PID', '${proc.pid}', '/T', '/F']).then(
            (_) {},
            onError: (_) {},
          ),
        );
      } catch (_) {}
    }
    _forgetAdopted();
  }

  Future<void> _killChild() async {
    final proc = _process;
    _process = null;
    _currentKey = null;
    _startedByUs = false;
    _processAlive = false;
    _stopping = true;
    if (proc == null) return;
    try {
      if (Platform.isWindows) {
        await Process.run(
          'taskkill',
          ['/PID', '${proc.pid}', '/T', '/F'],
        ).timeout(const Duration(seconds: 8), onTimeout: () {
          try {
            proc.kill(ProcessSignal.sigkill);
          } catch (_) {}
          return ProcessResult(proc.pid, 1, '', 'timeout');
        });
      } else {
        proc.kill(ProcessSignal.sigkill);
      }
    } catch (_) {
      try {
        proc.kill(ProcessSignal.sigkill);
      } catch (_) {}
    }
    try {
      await proc.exitCode.timeout(const Duration(seconds: 5));
    } catch (_) {}
    _stopping = false;
  }

  void _forgetAdopted() {
    if (_startedByUs) return;
    _currentKey = null;
    _process = null;
    _processAlive = false;
    _lastExitCode = null;
  }

  Future<bool> _httpHealthy(
    Uri uri, {
    Duration timeout = const Duration(seconds: 2),
  }) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final req = await client.getUrl(uri).timeout(timeout);
      final resp = await req.close().timeout(timeout);
      await resp.drain<void>();
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  Future<({bool reachable, String? alias})> _probeModels() async {
    final timeout = const Duration(seconds: 2);
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final req = await client.getUrl(_modelsUri).timeout(timeout);
      final resp = await req.close().timeout(timeout);
      final body = await resp.transform(utf8.decoder).join().timeout(timeout);
      if (resp.statusCode != 200) return (reachable: false, alias: null);
      try {
        final raw = jsonDecode(body);
        final data = raw is Map ? raw['data'] : null;
        String? alias;
        if (data is List && data.isNotEmpty && data.first is Map) {
          final id = (data.first as Map)['id'];
          if (id is String && id.trim().isNotEmpty) alias = id.trim();
        }
        return (reachable: true, alias: alias);
      } catch (_) {
        return (reachable: true, alias: null);
      }
    } catch (_) {
      return (reachable: false, alias: null);
    } finally {
      client.close(force: true);
    }
  }

  Future<bool> _portOpen() async {
    try {
      final socket = await Socket.connect(
        host,
        port,
        timeout: const Duration(milliseconds: 700),
      );
      socket.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  static String _join(String dir, String name) {
    if (dir.endsWith(Platform.pathSeparator) ||
        dir.endsWith('/') ||
        dir.endsWith(r'\')) {
      return '$dir$name';
    }
    return '$dir${Platform.pathSeparator}$name';
  }

  /// Kept for diagnostics/tests: whether a child process is currently tracked.
  bool get hasChildProcess => _process != null && _startedByUs;

  /// Last exit code observed for our child (diagnostics).
  int? get lastExitCode => _lastExitCode;

  /// True after an intentional stop is in progress (diagnostics).
  bool get isStopping => _stopping;
}

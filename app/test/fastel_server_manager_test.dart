import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fastel_core/fastel_core.dart';
import 'package:fastel_llm/core/api/fastel_server_manager.dart';
import 'package:fastel_llm/core/api/remote_api.dart';
import 'package:fastel_llm/core/app_state.dart';
import 'package:fastel_llm/core/benchmarks.dart';
import 'package:fastel_llm/core/catalog/downloads.dart';
import 'package:fastel_llm/core/catalog/model_store.dart';
import 'package:fastel_llm/core/chat/chat_controller.dart';
import 'package:fastel_llm/core/conversations.dart';
import 'package:fastel_llm/core/platform/app_paths.dart';
import 'package:fastel_llm/core/settings/app_settings.dart';
import 'package:fastel_llm/core/tools/mcp_client.dart';
import 'package:fastel_llm/core/tools/tools_store.dart';

class _FakeFastelServerManager extends FastelServerManager {
  _FakeFastelServerManager({this.aliasOverride});

  /// When set, `start` behaves like an already-running external server with
  /// this alias (the caller must adopt the actual key).
  String? aliasOverride;
  String? _key;
  int startCalls = 0;
  int stopCalls = 0;
  final List<String> requested = [];
  bool failNext = false;

  @override
  bool get isAvailable => true;

  @override
  bool get isRunning => _key != null;

  @override
  String? get currentKey => _key;

  @override
  bool get startedByUs => _key != null;

  @override
  Future<FastelServerStartResult> start(
    String rawKey, {
    Duration? timeout,
    void Function(String key)? onSpawned,
  }) async {
    startCalls++;
    requested.add(rawKey);
    if (failNext) {
      failNext = false;
      return const FastelServerStartResult(
        ok: false,
        error: 'test başlatma xətası',
      );
    }
    final actual = aliasOverride ?? rawKey;
    if (aliasOverride == null) {
      _key = actual;
      onSpawned?.call(actual);
    } else {
      _key = actual;
    }
    return FastelServerStartResult(ok: true, key: actual, reused: true);
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    _key = null;
  }

  @override
  void stopSync() {
    _key = null;
  }
}

DeviceProfile _device() => const DeviceProfile(
  ramTotalBytes: 16 << 30,
  ramAvailableBytes: 8 << 30,
  storageFreeBytes: 200 << 30,
  cpuCores: 8,
  pageSizeBytes: 4096,
  platform: FastelPlatform.windows,
  sdkInt: 0,
  features: 0,
);

InstalledModel _installed(String fileName, {int bytes = 1 << 30}) =>
    InstalledModel(
      fileName: fileName,
      displayName: ModelStore.canonicalName(fileName, fileName),
      repoId: '',
      quant: 'Q4',
      bytes: bytes,
      addedAt: DateTime(2026, 12, 31),
    );

AppState _state(
  _FakeFastelServerManager manager, {
  AppSettings? settings,
}) {
  final s = settings ?? AppSettings.defaults();
  final store = ModelStore();
  final chat = ChatController(store: store, conversations: ConversationStore());
  return AppState(
    settings: s,
    device: _device(),
    store: store,
    downloads: DownloadManager(store: store),
    chat: chat,
    benchmarks: BenchmarkStore(),
    tools: ToolsStore(),
    mcp: McpManager(),
    fastelServer: manager,
  );
}

void main() {
  test('Fastel Server profiles cover the 6-model lineup both ways', () {
    expect(kFastelServerProfiles.keys.toList(), [
      'qwen3-30b-a3b',
      'glm-4.7-flash',
      'qwen3-next-80b',
      'gpt-oss-120b',
      'gemma-4-e2b',
      'qwen2.5-7b',
    ]);
    const mapping = {
      'qwen3-30b-a3b': 'Qwen3-30B-A3B-Instruct-2507-UD-Q4_K_XL.gguf',
      'glm-4.7-flash': 'GLM-4.7-Flash-UD-Q4_K_XL.gguf',
      'qwen3-next-80b': 'Qwen3-Next-80B-A3B-Instruct-UD-Q2_K_XL.gguf',
      'gpt-120b': 'gpt-oss-120b-MXFP4.gguf',
      'gemma-4-e2b': 'gemma-4-E2B-it-Q4_K_M.gguf',
      'qwen2.5-7b': 'Qwen2.5-7B-Instruct-Q4_K_M.gguf',
    };
    for (final e in mapping.entries) {
      final key = e.key == 'gpt-120b' ? 'gpt-oss-120b' : e.key;
      expect(FastelServerProfiles.keyForFile(e.value), key, reason: e.value);
      expect(FastelServerProfiles.fileNameForKey(key), e.value, reason: key);
      expect(FastelServerProfiles.isKnownKey(key), isTrue);
    }
    expect(FastelServerProfiles.keyForFile('mtp-gemma-4-E2B-it.gguf'), isNull);
    expect(FastelServerProfiles.keyForFile('custom-Q4_K_M.gguf'), isNull);
    expect(FastelServerProfiles.isKnownKey('nope'), isFalse);

    // Critical tuned flags/env from fastel_server/profiles.json.
    final qwen = kFastelServerProfiles['qwen3-30b-a3b']!;
    expect(qwen.args, containsAllInOrder(['-c', '4096', '-fa', 'on']));
    expect(qwen.args, containsAllInOrder(['--moe-cache-margin-mib', '256']));
    expect(qwen.env['LLAMA_LAYER_MAJOR'], '1');
    expect(qwen.env['LLAMA_MOE_ZERO_SPLIT'], '1');
    expect(qwen.env['LLAMA_MOE_ARENA_MIB'], 'auto');
    expect(qwen.draft, isNull);

    final glm = kFastelServerProfiles['glm-4.7-flash']!;
    expect(glm.args, containsAllInOrder(['-rea', 'off']));
    expect(glm.env['LLAMA_MOE_CPU'], '0.5');
    expect(glm.env['LLAMA_MOE_PREFILL_CPU'], '0.5');

    final next = kFastelServerProfiles['qwen3-next-80b']!;
    expect(next.args, isEmpty);
    expect(kFastelServerProfiles['gpt-oss-120b']!.args, isEmpty);
    expect(next.env, kFastelServerProfiles['gpt-oss-120b']!.env);

    final gemma = kFastelServerProfiles['gemma-4-e2b']!;
    expect(gemma.draft, 'mtp-gemma-4-E2B-it.gguf');
    expect(gemma.args, containsAllInOrder(['--spec-type', 'draft-mtp']));
    expect(gemma.args, containsAllInOrder(['--spec-draft-n-max', '3']));
    expect(gemma.args, containsAllInOrder(['-rea', 'off']));
    expect(gemma.env, isEmpty);

    final q7 = kFastelServerProfiles['qwen2.5-7b']!;
    expect(q7.args, ['-ngl', '99', '-c', '8192', '-np', '1', '-bs']);
    expect(q7.env, isEmpty);
  });

  test('executable resolution follows the candidate chain and profiles.json', () async {
    final tmp = Directory.systemTemp.createTempSync('fastel_exe_test');
    try {
      final profilesJson = File('${tmp.path}/profiles.json');
      await profilesJson.writeAsString(
        jsonEncode({'server_exe': r'D:\Custom\Server\tandem-server.exe'}),
      );
      expect(
        FastelServerManager.serverExeFromProfilesJson(profilesJson.path),
        r'D:\Custom\Server\tandem-server.exe',
      );
      expect(
        FastelServerManager.serverExeFromProfilesJson('${tmp.path}/missing.json'),
        isNull,
      );

      final candidates = FastelServerManager.executableCandidates(
        envExe: r'C:\Env\tandem-server.exe',
        resolvedExecutable: r'C:\Apps\Fastel\fastel_llm.exe',
        profilesJsonPath: profilesJson.path,
      );
      expect(candidates, [
        r'C:\Env\tandem-server.exe',
        r'C:\Apps\Fastel\engine\tandem-server.exe',
        r'D:\Fastel\fastel_server\engine\tandem-server.exe',
        r'D:\Fastel\forks\engine-a-tandem\release\tandem\tandem-server.exe',
        r'D:\Custom\Server\tandem-server.exe',
      ]);

      // First existing candidate wins.
      expect(
        FastelServerManager.resolveExecutablePath(
          envExe: r'C:\Env\tandem-server.exe',
          resolvedExecutable: r'C:\Apps\Fastel\fastel_llm.exe',
          profilesJsonPath: profilesJson.path,
          fileExists: (p) => p == r'C:\Apps\Fastel\engine\tandem-server.exe',
        ),
        r'C:\Apps\Fastel\engine\tandem-server.exe',
      );
      expect(
        FastelServerManager.resolveExecutablePath(
          envExe: '',
          resolvedExecutable: r'C:\Apps\Fastel\fastel_llm.exe',
          profilesJsonPath: profilesJson.path,
          fileExists: (p) => p == r'D:\Custom\Server\tandem-server.exe',
        ),
        r'D:\Custom\Server\tandem-server.exe',
      );
      expect(
        FastelServerManager.resolveExecutablePath(
          envExe: '',
          resolvedExecutable: r'C:\Apps\Fastel\fastel_llm.exe',
          profilesJsonPath: '${tmp.path}/missing.json',
          fileExists: (_) => false,
        ),
        isNull,
      );
      // Env override is dropped when empty string.
      expect(
        FastelServerManager.executableCandidates(
          envExe: '',
          resolvedExecutable: r'C:\Apps\Fastel\fastel_llm.exe',
          profilesJsonPath: '${tmp.path}/missing.json',
        ).first,
        r'C:\Apps\Fastel\engine\tandem-server.exe',
      );
    } finally {
      if (await tmp.exists()) await tmp.delete(recursive: true);
    }
  });

  test('fastelServerModel / fastelServerAuto default, migrate and persist', () async {
    final d = AppSettings.defaults();
    expect(d.fastelServerModel, kFastelServerDefaultModel);
    expect(d.fastelServerAuto, isTrue);

    final tmp = Directory.systemTemp.createTempSync('fastel_settings_server_test');
    try {
      AppPaths.debugSetDataDir(tmp);
      // Unknown key falls back to default; explicit auto=false is kept.
      await File('${tmp.path}/settings.json').writeAsString(
        '{"schema": 3, "fastelServerModel": "deleted-model", "fastelServerAuto": false}',
      );
      final fallback = await AppSettings.load();
      expect(fallback.fastelServerModel, kFastelServerDefaultModel);
      expect(fallback.fastelServerAuto, isFalse);

      await File('${tmp.path}/settings.json').writeAsString(
        '{"schema": 3, "fastelServerModel": "gemma-4-e2b", "fastelServerAuto": true}',
      );
      final loaded = await AppSettings.load();
      expect(loaded.fastelServerModel, 'gemma-4-e2b');
      expect(loaded.fastelServerAuto, isTrue);

      // Persisted back to JSON on update.
      loaded.update((s) => s.fastelServerModel = 'glm-4.7-flash');
      await Future<void>.delayed(const Duration(milliseconds: 80));
      final raw = jsonDecode(
        await File('${tmp.path}/settings.json').readAsString(),
      ) as Map<String, Object?>;
      expect(raw['fastelServerModel'], 'glm-4.7-flash');
      expect(raw['fastelServerAuto'], isTrue);
    } finally {
      if (await tmp.exists()) await tmp.delete(recursive: true);
    }
  });

  test('openModel routes server-lineup files through Fastel Server, not local FFI',
      () async {
    final tmp = Directory.systemTemp.createTempSync('fastel_openmodel_test');
    try {
      AppPaths.debugSetDataDir(tmp);
      final manager = _FakeFastelServerManager();
      final state = _state(manager);
      await state.openModel(_installed(ModelStore.qwen30bA3bFile, bytes: 17690497440));
      expect(manager.startCalls, 1);
      expect(manager.requested, ['qwen3-30b-a3b']);
      expect(state.chat.model, isNull);
      expect(state.chat.remoteEndpoint?.id, 'fastel-server');
      expect(state.chat.remoteEndpoint?.baseUrl, kFastelServerBaseUrl);
      expect(state.chat.remoteEndpoint?.apiKey, 'fastel');
      expect(state.chat.remoteEndpoint?.model, 'qwen3-30b-a3b');
      expect(state.chat.isLoaded, isTrue);
      expect(state.chat.isRemote, isTrue);
      expect(state.settings.fastelServerModel, 'qwen3-30b-a3b');
      expect(state.tab, 0);
      expect(state.isFileActive(ModelStore.qwen30bA3bFile), isTrue);
      final ep = state.settings.apiEndpoints
          .firstWhere((e) => e.id == 'fastel-server');
      expect(ep.model, 'qwen3-30b-a3b');
      expect(state.activeModelLabel, contains('Qwen3-30B-A3B'));

      // Switching to another lineup model restarts/switches the server model.
      await state.openModel(_installed(ModelStore.glm47FlashFile));
      expect(manager.requested.last, 'glm-4.7-flash');
      expect(state.chat.remoteEndpoint?.model, 'glm-4.7-flash');
      expect(state.settings.fastelServerModel, 'glm-4.7-flash');
      expect(
        state.settings.apiEndpoints
            .firstWhere((e) => e.id == 'fastel-server')
            .model,
        'glm-4.7-flash',
      );
      expect(state.isFileActive(ModelStore.qwen30bA3bFile), isFalse);
      expect(state.isFileActive(ModelStore.glm47FlashFile), isTrue);

      // connectRemoteEndpoint('fastel-server') goes through the manager too.
      await state.connectRemoteEndpoint(
        const RemoteEndpoint(
          id: 'fastel-server',
          label: 'Fastel Server (yerli)',
          baseUrl: kFastelServerBaseUrl,
          apiKey: 'fastel',
          model: 'gemma-4-e2b',
        ),
      );
      expect(manager.requested.last, 'gemma-4-e2b');
      expect(state.chat.remoteEndpoint?.model, 'gemma-4-e2b');
      expect(state.settings.fastelServerModel, 'gemma-4-e2b');

      // Already connected to the same model → no extra spawn.
      final calls = manager.startCalls;
      final ok = await state.ensureServerModel('gemma-4-e2b');
      expect(ok, isTrue);
      expect(manager.startCalls, calls);

      // Unknown key fails cleanly, no spawn.
      final bad = await state.ensureServerModel('unknown-model');
      expect(bad, isFalse);
      expect(state.serverError, contains('Naməlum'));
      expect(manager.startCalls, calls);
      state.clearServerError();
      expect(state.serverError, isNull);

      // Failure from the manager surfaces as serverError.
      manager.failNext = true;
      final failed = await state.ensureServerModel('qwen2.5-7b');
      expect(failed, isFalse);
      expect(state.serverError, contains('test başlatma xətası'));
      expect(state.serverLoading, isFalse);

      state.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 120));
    } finally {
      if (await tmp.exists()) await tmp.delete(recursive: true);
    }
  });

  test('external server with another known alias is adopted with its actual key',
      () async {
    final tmp = Directory.systemTemp.createTempSync('fastel_alias_test');
    try {
      AppPaths.debugSetDataDir(tmp);
      final manager = _FakeFastelServerManager(aliasOverride: 'glm-4.7-flash');
      final state = _state(manager);
      final ok = await state.ensureServerModel('qwen3-30b-a3b');
      expect(ok, isTrue);
      expect(manager.startCalls, 1);
      expect(manager.currentKey, 'glm-4.7-flash');
      expect(manager.startedByUs, isTrue); // fake reports owned; real adopts external
      expect(state.chat.remoteEndpoint?.model, 'glm-4.7-flash');
      expect(state.settings.fastelServerModel, 'glm-4.7-flash');
      final ep = state.settings.apiEndpoints
          .firstWhere((e) => e.id == 'fastel-server');
      expect(ep.model, 'glm-4.7-flash');
      expect(state.serverModelKey, 'glm-4.7-flash');
      state.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 120));
    } finally {
      if (await tmp.exists()) await tmp.delete(recursive: true);
    }
  });

  test('restoreLastSession auto-starts Fastel Server on Windows when enabled',
      () async {
    final tmp = Directory.systemTemp.createTempSync('fastel_restore_test');
    try {
      AppPaths.debugSetDataDir(tmp);
      final settings = AppSettings.defaults();
      settings.fastelServerAuto = true;
      settings.fastelServerModel = 'qwen2.5-7b';
      settings.lastModelFile = ModelStore.qwen30bA3bFile;
      settings.lastConversationId = '';
      final manager = _FakeFastelServerManager();
      final state = _state(manager, settings: settings);
      await state.restoreLastSession();
      expect(manager.requested, ['qwen2.5-7b']);
      expect(state.chat.remoteEndpoint?.id, 'fastel-server');
      expect(state.chat.remoteEndpoint?.model, 'qwen2.5-7b');
      expect(state.chat.model, isNull); // did not load the local file
      state.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 120));
    } finally {
      if (await tmp.exists()) await tmp.delete(recursive: true);
    }
  });

  test('remote conversation file names round-trip id + model key', () {
    const ep = RemoteEndpoint(
      id: 'fastel-server',
      label: 'Fastel Server (yerli)',
      baseUrl: kFastelServerBaseUrl,
      model: 'glm-4.7-flash',
    );
    final name = remoteConversationFileName(ep);
    expect(name, 'api:fastel-server|glm-4.7-flash');
    final parsed = parseRemoteConversationFileName(name);
    expect(parsed?.id, 'fastel-server');
    expect(parsed?.model, 'glm-4.7-flash');
    final legacy = parseRemoteConversationFileName('api:fastel-server');
    expect(legacy?.id, 'fastel-server');
    expect(legacy?.model, '');
    expect(parseRemoteConversationFileName('Qwen3-30B-A3B.gguf'), isNull);
  });

  test('Android allowed-key mapping and default endpoint model', () {
    expect(kFastelAndroidDefaultModel, 'gemma-4-e2b');
    expect(kFastelAndroidServerLib, 'libfastel_llama_server.so');
    for (final k in ['gemma-4-e2b', 'qwen2.5-7b']) {
      expect(FastelServerProfiles.isAllowedOnAndroid(k), isTrue, reason: k);
      expect(
        FastelServerProfiles.normalizeKeyForPlatform(k, android: true),
        k,
      );
    }
    for (final k in [
      'qwen3-30b-a3b',
      'glm-4.7-flash',
      'qwen3-next-80b',
      'gpt-oss-120b',
      'unknown',
      '',
    ]) {
      expect(FastelServerProfiles.isAllowedOnAndroid(k), isFalse, reason: k);
      expect(
        FastelServerProfiles.normalizeKeyForPlatform(k, android: true),
        'gemma-4-e2b',
        reason: k,
      );
    }
    // Desktop keeps known keys and falls back to qwen3-30b-a3b.
    expect(
      FastelServerProfiles.normalizeKeyForPlatform('gemma-4-e2b', android: false),
      'gemma-4-e2b',
    );
    expect(
      FastelServerProfiles.normalizeKeyForPlatform('glm-4.7-flash', android: false),
      'glm-4.7-flash',
    );
    expect(
      FastelServerProfiles.normalizeKeyForPlatform('stale-key', android: false),
      kFastelServerDefaultModel,
    );

    expect(
      AppSettings.defaultServerEndpointFor(android: true).model,
      'gemma-4-e2b',
    );
    expect(
      AppSettings.defaultServerEndpointFor(android: false).model,
      kFastelServerDefaultModel,
    );
    expect(AppSettings.defaults().fastelServerModel, kFastelServerDefaultModel);
  });

  test('Android launch args/env use phone CPU flags and LD_LIBRARY_PATH', () {
    expect(FastelServerProfiles.androidArgsFor('gemma-4-e2b'), [
      '-c',
      '2048',
      '-t',
      '4',
      '-fa',
      'on',
      '-rea',
      'off',
    ]);
    expect(FastelServerProfiles.androidArgsFor('qwen2.5-7b'), [
      '-c',
      '2048',
      '-t',
      '4',
      '-fa',
      'on',
    ]);
    // Best-effort generic for other keys (still no desktop MoE flags).
    expect(FastelServerProfiles.androidArgsFor('qwen3-30b-a3b'), [
      '-c',
      '2048',
      '-t',
      '4',
      '-fa',
      'on',
      '-rea',
      'off',
    ]);

    const nativeDir = '/data/app/~~abc/ai.fastel.fastel_llm-xyz/lib/arm64';
    final spec = buildFastelLaunchSpec(
      platform: 'android',
      key: 'gemma-4-e2b',
      executablePath: '$nativeDir/libfastel_llama_server.so',
      modelPath: '/data/user/0/ai.fastel.fastel_llm/files/models/gemma-4-E2B-it-Q4_K_M.gguf',
      host: kFastelServerHost,
      port: kFastelServerPort,
      profile: kFastelServerProfiles['gemma-4-e2b'],
      draftPath: '/data/user/0/ai.fastel.fastel_llm/files/models/mtp-gemma-4-E2B-it.gguf',
      baseEnvironment: const {'PATH': '/system/bin', 'HOME': '/data'},
    );
    expect(spec.executable, '$nativeDir/libfastel_llama_server.so');
    expect(spec.workingDirectory, nativeDir);
    expect(spec.usesDraft, isFalse); // MTP draft omitted on Android for now
    expect(spec.arguments, [
      '--host',
      '127.0.0.1',
      '--port',
      '11435',
      '-m',
      '/data/user/0/ai.fastel.fastel_llm/files/models/gemma-4-E2B-it-Q4_K_M.gguf',
      '--alias',
      'gemma-4-e2b',
      '--jinja',
      '-c',
      '2048',
      '-t',
      '4',
      '-fa',
      'on',
      '-rea',
      'off',
    ]);
    expect(spec.arguments, isNot(contains('-md')));
    expect(spec.arguments, isNot(contains('--spec-type')));
    expect(spec.arguments, isNot(contains('-ngl')));
    expect(spec.environment['LD_LIBRARY_PATH'], nativeDir);
    expect(spec.environment['PATH'], '/system/bin');
    expect(spec.environment.containsKey('LLAMA_LAYER_MAJOR'), isFalse);
    expect(spec.environment.containsKey('LLAMA_MOE_CPU'), isFalse);

    // Even when a desktop profile is passed, Android ignores its MoE args/env.
    final qwenSpec = buildFastelLaunchSpec(
      platform: 'android',
      key: 'qwen3-30b-a3b',
      executablePath: '$nativeDir/libfastel_llama_server.so',
      modelPath: '/models/Qwen3-30B-A3B-Instruct-2507-UD-Q4_K_XL.gguf',
      host: kFastelServerHost,
      port: kFastelServerPort,
      profile: kFastelServerProfiles['qwen3-30b-a3b'],
      baseEnvironment: const {'LD_LIBRARY_PATH': '/vendor/lib64'},
    );
    expect(qwenSpec.arguments, isNot(contains('--moe-cache-margin-mib')));
    expect(qwenSpec.arguments, isNot(contains('-ctk')));
    expect(qwenSpec.arguments, containsAllInOrder(['-c', '2048']));
    expect(qwenSpec.arguments, containsAllInOrder(['-rea', 'off']));
    expect(qwenSpec.environment['LD_LIBRARY_PATH'], '$nativeDir:/vendor/lib64');
    expect(qwenSpec.environment.containsKey('LLAMA_MOE_ZERO_SPLIT'), isFalse);

    // Desktop spec still carries profile args/env and the MTP draft.
    final desktop = buildFastelLaunchSpec(
      platform: 'desktop',
      key: 'gemma-4-e2b',
      executablePath: r'D:\Fastel\fastel_server\engine\tandem-server.exe',
      modelPath: r'D:\Fastel\models\gemma-4-E2B-it-Q4_K_M.gguf',
      host: kFastelServerHost,
      port: kFastelServerPort,
      profile: kFastelServerProfiles['gemma-4-e2b'],
      draftPath: r'D:\Fastel\models\mtp-gemma-4-E2B-it.gguf',
      baseEnvironment: const {'PATH': r'C:\Windows'},
    );
    expect(desktop.usesDraft, isTrue);
    expect(
      desktop.arguments,
      containsAllInOrder(['-md', r'D:\Fastel\models\mtp-gemma-4-E2B-it.gguf']),
    );
    expect(desktop.arguments, containsAllInOrder(['--spec-type', 'draft-mtp']));
    expect(desktop.arguments, isNot(contains('-t')));
    expect(
      desktop.environment['PATH'],
      r'D:\Fastel\fastel_server\engine;C:\Windows',
    );
    expect(desktop.environment.containsKey('LD_LIBRARY_PATH'), isFalse);

    final qwenDesktop = buildFastelLaunchSpec(
      platform: 'desktop',
      key: 'qwen3-30b-a3b',
      executablePath: r'D:\Fastel\fastel_server\engine\tandem-server.exe',
      modelPath: r'D:\Fastel\models\Qwen3-30B-A3B-Instruct-2507-UD-Q4_K_XL.gguf',
      host: kFastelServerHost,
      port: kFastelServerPort,
      profile: kFastelServerProfiles['qwen3-30b-a3b'],
      baseEnvironment: const {},
    );
    expect(
      qwenDesktop.arguments,
      containsAllInOrder(['--moe-cache-margin-mib', '256']),
    );
    expect(qwenDesktop.environment['LLAMA_LAYER_MAJOR'], '1');
    expect(qwenDesktop.environment['LLAMA_MOE_ZERO_SPLIT'], '1');
  });
}

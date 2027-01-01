import 'dart:async';
import 'dart:io';

import 'package:fastel_core/fastel_core.dart';
import 'package:material_ui/material_ui.dart';

import 'api/fastel_server_manager.dart';
import 'api/local_api_server.dart';
import 'api/remote_api.dart';
import 'benchmarks.dart';
import 'catalog/downloads.dart';
import 'catalog/model_store.dart';
import 'chat/chat_controller.dart';
import 'conversations.dart';
import 'engagement.dart';
import 'platform/app_paths.dart';
import 'settings/app_settings.dart';
import 'tools/mcp_client.dart';
import 'tools/tools_store.dart';

/// Application root state: owns every long-lived controller and the tab index.
///
/// A single [InheritedNotifier] keeps the widget tree honest — screens read
/// `AppScope.of(context)` and rebuild only when something they show changed.
class AppState extends ChangeNotifier {
  AppState({
    required this.settings,
    required this.device,
    required this.store,
    required this.downloads,
    required this.chat,
    required this.benchmarks,
    ToolsStore? tools,
    McpManager? mcp,
    FastelServerManager? fastelServer,
  }) : tools = tools ?? ToolsStore(),
       mcp = mcp ?? McpManager(),
       server = fastelServer ?? FastelServerManager() {
    settings.addListener(_onSettingsChanged);
    downloads.addListener(notifyListeners);
    store.addListener(notifyListeners);
    chat.addListener(_onChatChanged);
    benchmarks.addListener(notifyListeners);
    this.tools.addListener(notifyListeners);
    this.mcp.addListener(notifyListeners);
    chat.onUserMessage = () => recordEngagement('message');
    unawaited(_syncApiServer());
  }

  final AppSettings settings;
  final DeviceProfile device;
  final ModelStore store;
  final DownloadManager downloads;
  final ChatController chat;
  final BenchmarkStore benchmarks;
  final ToolsStore tools;
  final McpManager mcp;

  /// Manages the bundled Fastel Server (Engine A / tandem.cpp) process.
  final FastelServerManager server;

  LocalApiServer? _apiServer;
  LocalApiServer get apiServer => _apiServer ??= LocalApiServer(chat);
  String? apiServerError;
  List<String> apiServerLanUrls = const [];

  int tab = 0;

  bool _serverLoading = false;
  String? _serverError;
  String? _pendingServerKey;
  Future<void> _serverQueue = Future<void>.value();

  /// True while Fastel Server is being started / a model is loading.
  bool get serverLoading => _serverLoading;

  /// Last Fastel Server start/stop error (shown as a banner in chat/settings).
  String? get serverError => _serverError;

  /// Model key currently loading, running, or last selected.
  String get serverModelKey =>
      _pendingServerKey ?? server.currentKey ?? settings.fastelServerModel;

  /// True when the bundled/fallback `tandem-server.exe` can be found.
  bool get serverAvailable => server.isAvailable;

  void clearServerError() {
    if (_serverError == null) return;
    _serverError = null;
    notifyListeners();
  }

  /// Human label of the active model (local FastelCore file or remote API).
  String get activeModelLabel {
    if (_serverLoading) return 'Fastel Server yüklənir… ($serverModelKey)';
    final local = chat.model;
    if (local != null) return local.displayName;
    final remote = chat.remoteEndpoint;
    if (remote != null) {
      if (remote.id == kFastelServerId) {
        final key = remote.model.trim().isNotEmpty
            ? remote.model.trim()
            : serverModelKey;
        return FastelServerProfiles.titleForKey(key) ?? 'Fastel Server · $key';
      }
      return remote.displayLabel;
    }
    return 'Model seçin';
  }

  /// True when [fileName] is the model the chat is currently using, either
  /// via the local FastelCore path or via Fastel Server (alias key).
  bool isFileActive(String fileName) {
    if (chat.model?.fileName == fileName) return true;
    final key = FastelServerProfiles.keyForFile(fileName);
    return key != null &&
        chat.remoteEndpoint?.id == kFastelServerId &&
        chat.remoteEndpoint?.model == key;
  }

  /// True when [model] is the model the chat is currently using, either via
  /// the local FastelCore path or via Fastel Server (alias key).
  bool isModelActive(InstalledModel model) => isFileActive(model.fileName);

  /// Serializes Fastel Server start/stop operations (rapid model clicks).
  Future<T> _serializeServer<T>(Future<T> Function() action) {
    final result = _serverQueue.then((_) => action());
    _serverQueue = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// Starts (or reuses) Fastel Server for [key] and connects the chat to it as
  /// an OpenAI-compatible remote endpoint. Returns true on success.
  Future<bool> ensureServerModel(String key, {bool keepTurns = false}) {
    return _serializeServer(
      () => _ensureServerModelImpl(key, keepTurns: keepTurns),
    );
  }

  Future<bool> _ensureServerModelImpl(
    String rawKey, {
    bool keepTurns = false,
  }) async {
    final fallbackKey = Platform.isAndroid
        ? kFastelAndroidDefaultModel
        : kFastelServerDefaultModel;
    final raw = rawKey.trim().isEmpty
        ? settings.fastelServerModel.trim()
        : rawKey.trim();
    final requested = Platform.isAndroid &&
            !FastelServerProfiles.isAllowedOnAndroid(raw)
        ? FastelServerProfiles.normalizeKeyForPlatform(raw, android: true)
        : raw;
    final key = FastelServerProfiles.isKnownKey(requested)
        ? requested
        : fallbackKey;
    if (!FastelServerProfiles.isKnownKey(requested)) {
      _serverError = 'Naməlum Fastel Server modeli: $raw';
      notifyListeners();
      return false;
    }

    // Already running the requested model and already connected to it.
    final currentRemote = chat.remoteEndpoint;
    if (server.isRunning &&
        server.currentKey == key &&
        currentRemote != null &&
        currentRemote.id == kFastelServerId &&
        currentRemote.model == key &&
        chat.isLoaded) {
      _serverError = null;
      notifyListeners();
      return true;
    }

    _serverLoading = true;
    _serverError = null;
    _pendingServerKey = key;
    notifyListeners();
    try {
      final result = await server.start(key);
      if (!result.ok) {
        _serverError = result.error ?? 'Fastel Server başladılmadı';
        _serverLoading = false;
        _pendingServerKey = null;
        notifyListeners();
        return false;
      }
      final actualKey = result.key ?? key;
      final endpoint = RemoteEndpoint(
        id: kFastelServerId,
        label: kFastelServerLabel,
        baseUrl: kFastelServerBaseUrl,
        apiKey: kFastelServerApiKey,
        model: actualKey,
      );
      chat.configure(
        config: settings.engineConfig,
        sampling: settings.sampling,
        systemPrompt: activePersonaPrompt,
        thinkingEnabled: settings.thinkingEnabled,
      );
      await chat.connectRemote(endpoint, keepTurns: keepTurns);
      if (settings.fastelServerModel != actualKey) {
        settings.update((s) => s.fastelServerModel = actualKey);
      }
      final list = List<RemoteEndpoint>.from(settings.apiEndpoints);
      final i = list.indexWhere((e) => e.id == kFastelServerId);
      if (i >= 0) {
        list[i] = list[i].copyWith(
          label: kFastelServerLabel,
          baseUrl: kFastelServerBaseUrl,
          apiKey: kFastelServerApiKey,
          model: actualKey,
        );
      } else {
        list.insert(0, endpoint);
      }
      settings.update((s) => s.apiEndpoints = list);
      _serverError = null;
      _serverLoading = false;
      _pendingServerKey = null;
      if (chat.isLoaded) tab = 0;
      notifyListeners();
      return true;
    } catch (e) {
      _serverError = 'Fastel Server xətası: $e';
      _serverLoading = false;
      _pendingServerKey = null;
      notifyListeners();
      return false;
    }
  }

  /// Stops the managed server, then starts it again for the saved model.
  Future<bool> restartServer() async {
    final key = settings.fastelServerModel;
    await _serializeServer(() async {
      await server.stop();
    });
    return ensureServerModel(key);
  }

  /// Stops the managed Fastel Server (external servers are left untouched) and
  /// disconnects the chat if it was talking to Fastel Server.
  Future<void> stopServer() async {
    await _serializeServer(() async {
      await server.stop();
      _serverError = null;
      _serverLoading = false;
      _pendingServerKey = null;
      if (chat.remoteEndpoint?.id == kFastelServerId) {
        await chat.unload();
      }
      notifyListeners();
    });
  }

  /// Called on app exit: stops the managed server child and built-in API.
  Future<void> shutdown() async {
    try {
      if (_apiServer?.isRunning == true) await _apiServer!.stop();
    } catch (_) {}
    try {
      await server.stop();
    } catch (_) {}
  }

  /// When true, chat runs the local desktop agent loop (file/system/Python tools).
  bool agentMode = false;

  /// Desktop sidebar visibility (collapsible like Ollama/ChatGPT desktop).
  bool sidebarOpen = true;

  void toggleAgentMode() {
    agentMode = !agentMode;
    notifyListeners();
  }

  void setAgentMode(bool value) {
    if (agentMode == value) return;
    agentMode = value;
    notifyListeners();
  }

  void toggleSidebar() {
    sidebarOpen = !sidebarOpen;
    notifyListeners();
  }

  /// System prompt of the persona the user picked in Settings, plus the
  /// user's saved memories (so the assistant remembers them across chats).
  /// Disabled entirely when `systemPromptEnabled` is off (raw base-model test).
  String get activePersonaPrompt {
    if (!settings.systemPromptEnabled) return '';
    return AppSettings.withMemories(
      settings.personaPrompts[settings.activePersona] ?? '',
      settings.memories,
    );
  }

  void addMemory(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty || settings.memories.contains(trimmed)) return;
    settings.update((s) => s.memories = [...s.memories, trimmed]);
    recordEngagement('memory_saved');
  }

  /// Local engagement: daily streak, XP (level) and unlockable badges. Pure
  /// local state in settings.json. Returns newly unlocked badge ids.
  List<String> recordEngagement(String event) {
    final now = DateTime.now();
    final s = settings;
    final already = s.achievements.toSet();
    var newStreak = s.streakDays;
    var gain = 0;
    if (event == 'message') {
      final res = Engagement.updateStreak(
        currentStreak: s.streakDays,
        lastActiveDate: s.lastActiveDate,
        now: now,
      );
      newStreak = res.$1;
      gain = 5 + (res.$2 ? 5 : 0);
    }
    final newTotal = s.totalMessages + (event == 'message' ? 1 : 0);
    final unlocked = Engagement.evaluate(
      event: event,
      totalUserMessages: newTotal,
      streakDays: newStreak,
      alreadyUnlocked: already,
    );
    final xpGain = gain + unlocked.length * 20;
    settings.update((st) {
      if (event == 'message') {
        st.totalMessages = newTotal;
        st.lastActiveDate = Engagement.todayKey(now);
        st.streakDays = newStreak;
      }
      if (xpGain > 0) st.xp += xpGain;
      if (unlocked.isNotEmpty) {
        st.achievements = [...already, ...unlocked];
      }
    });
    return unlocked;
  }

  /// Starts/stops the local OpenAI/Ollama-compatible HTTP API on port 11435.
  Future<void> _syncApiServer() async {
    final srv = apiServer;
    final host = settings.apiServerLan ? '0.0.0.0' : '127.0.0.1';
    if (settings.apiServerEnabled && (!srv.isRunning || srv.host != host)) {
      try {
        await srv.start(port: settings.apiServerPort, host: host);
        apiServerError = null;
        apiServerLanUrls = const [];
        if (settings.apiServerLan) {
          try {
            final ifs = await NetworkInterface.list(
              type: InternetAddressType.IPv4,
              includeLoopback: false,
            );
            apiServerLanUrls = [
              for (final i in ifs)
                for (final a in i.addresses) 'http://${a.address}:${srv.port}/v1',
            ];
          } catch (_) {}
        }
        if (!settings.achievements.contains('api_server')) {
          recordEngagement('api_server');
        }
      } catch (e) {
        apiServerError = e.toString();
        if (settings.apiServerEnabled) {
          settings.update((s) => s.apiServerEnabled = false);
        }
      }
      notifyListeners();
    } else if (!settings.apiServerEnabled && srv.isRunning) {
      await srv.stop();
      apiServerError = null;
      apiServerLanUrls = const [];
      notifyListeners();
    }
  }

  Future<void> refreshApiServer() => _syncApiServer();

  Future<void> setApiServerEnabled(bool enabled) async {
    settings.update((s) => s.apiServerEnabled = enabled);
    await _syncApiServer();
  }

  /// Switches the chat to an OpenAI-compatible API endpoint (local or remote).
  /// The built-in "Fastel Server (yerli)" endpoint starts/reuses the managed
  /// Engine A server for its model key.
  Future<void> connectRemoteEndpoint(RemoteEndpoint endpoint) async {
    if (endpoint.id == kFastelServerId) {
      final key = endpoint.model.trim().isNotEmpty
          ? endpoint.model.trim()
          : settings.fastelServerModel;
      await ensureServerModel(key);
      return;
    }
    chat.configure(
      config: settings.engineConfig,
      sampling: settings.sampling,
      systemPrompt: activePersonaPrompt,
      thinkingEnabled: settings.thinkingEnabled,
    );
    await chat.connectRemote(endpoint);
    if (chat.isLoaded) tab = 0;
    notifyListeners();
  }

  Future<void> saveApiEndpoint(RemoteEndpoint endpoint) async {
    final list = List<RemoteEndpoint>.from(settings.apiEndpoints);
    final i = list.indexWhere((e) => e.id == endpoint.id);
    if (i >= 0) {
      list[i] = endpoint;
    } else {
      list.add(endpoint);
    }
    settings.update((s) => s.apiEndpoints = list);
    notifyListeners();
  }

  void removeApiEndpoint(String id) {
    settings.update(
      (s) => s.apiEndpoints = s.apiEndpoints.where((e) => e.id != id).toList(),
    );
    if (chat.remoteEndpoint?.id == id) {
      unawaited(chat.unload());
    }
    notifyListeners();
  }

  void removeMemory(String text) {
    if (!settings.memories.contains(text)) return;
    settings.update(
      (s) => s.memories = s.memories.where((m) => m != text).toList(),
    );
  }

  bool isRemembered(String text) => settings.memories.contains(text.trim());

  /// Keeps `lastModelFile` / `lastConversationId` fresh so the next launch can
  /// reopen the working session immediately (no manual model pick).
  void _onChatChanged() {
    if (!settings.achievements.contains('agent_tool') &&
        chat.turns.any((t) => t.toolTrace.isNotEmpty)) {
      recordEngagement('agent_tool');
    }
    final loadedFile = chat.model?.fileName ?? '';
    if (loadedFile.isNotEmpty && settings.lastModelFile != loadedFile) {
      settings.update((s) => s.lastModelFile = loadedFile);
    }
    final convId = chat.currentConversationId ?? '';
    if (settings.lastConversationId != convId) {
      settings.update((s) => s.lastConversationId = convId);
    }
    notifyListeners();
  }

  /// Restores the last session on desktop startup.
  ///
  /// On Windows with [AppSettings.fastelServerAuto] enabled, the bundled
  /// Fastel Server is started/reused for [AppSettings.fastelServerModel] and
  /// the chat connects to it automatically. If that fails, the error is kept
  /// in [serverError] and the old local `lastModelFile` path is tried instead.
  Future<void> restoreLastSession() async {
    if (chat.isLoaded || chat.isLoading) return;
    if (Platform.isAndroid && settings.fastelServerAuto) {
      // Phone: auto-start only when the chosen phone model file is already on
      // the device. If it is missing, stay quiet (no error banner) — the
      // catalog lets the user download Gemma 4 E2B-it in-app.
      final key = FastelServerProfiles.normalizeKeyForPlatform(
        settings.fastelServerModel,
        android: true,
      );
      final fileName = FastelServerProfiles.fileNameForKey(key);
      if (fileName == null) return;
      final modelFile = File(
        '${AppPaths.modelsDir.path}${Platform.pathSeparator}$fileName',
      );
      if (!modelFile.existsSync()) return;
      final ok = await ensureServerModel(key);
      if (ok) {
        final convId = settings.lastConversationId;
        final conv = convId.isEmpty ? null : chat.conversations.byId(convId);
        if (conv != null && conv.modelFileName.startsWith('api:')) {
          await openConversation(conv);
        }
      }
      return;
    }
    if (Platform.isWindows &&
        settings.fastelServerAuto &&
        server.isAvailable) {
      final ok = await ensureServerModel(settings.fastelServerModel);
      if (ok) {
        final convId = settings.lastConversationId;
        final conv = convId.isEmpty ? null : chat.conversations.byId(convId);
        if (conv != null && conv.modelFileName.startsWith('api:')) {
          await openConversation(conv);
        }
        return;
      }
      // Fall through to the old local FastelCore restore below.
    }
    final fileName = settings.lastModelFile;
    if (fileName.isEmpty) return;
    InstalledModel? match;
    for (final m in store.models) {
      if (m.fileName == fileName) {
        match = m;
        break;
      }
    }
    if (match == null) return;
    chat.configure(
      config: settings.engineConfig,
      sampling: settings.sampling,
      systemPrompt: activePersonaPrompt,
      thinkingEnabled: settings.thinkingEnabled,
    );
    final convId = settings.lastConversationId;
    final conv = convId.isEmpty ? null : chat.conversations.byId(convId);
    if (conv != null) {
      await chat.openConversation(conv);
    } else {
      await chat.load(match);
    }
    notifyListeners();
  }

  void _onSettingsChanged() {
    chat.configure(
      config: settings.engineConfig,
      sampling: settings.sampling,
      systemPrompt: activePersonaPrompt,
      thinkingEnabled: settings.thinkingEnabled,
    );
    final host = settings.apiServerLan ? '0.0.0.0' : '127.0.0.1';
    if (settings.apiServerEnabled != apiServer.isRunning ||
        (settings.apiServerEnabled && apiServer.host != host)) {
      unawaited(_syncApiServer());
    }
    notifyListeners();
  }

  void selectTab(int index) {
    if (tab == index) return;
    tab = index;
    notifyListeners();
  }

  /// Loads [model] and jumps to the chat tab. This is the single entry point
  /// used by the catalogue, the detail sheet and the settings screen.
  ///
  /// Models that belong to the Fastel Server lineup are served by the bundled
  /// Engine A process (switching the server model if needed); other files keep
  /// the old local FastelCore FFI path.
  Future<void> openModel(InstalledModel model) async {
    final key = FastelServerProfiles.keyForFile(model.fileName);
    if (key != null) {
      final ok = await ensureServerModel(key);
      if (ok) {
        tab = 0;
        if (model.bytes >= 10 * 1000 * 1000 * 1000 &&
            !settings.achievements.contains('big_model')) {
          recordEngagement('big_model');
        }
      }
      notifyListeners();
      return;
    }
    chat.configure(
      config: settings.engineConfig,
      sampling: settings.sampling,
      systemPrompt: activePersonaPrompt,
      thinkingEnabled: settings.thinkingEnabled,
    );
    await chat.load(model);
    if (chat.isLoaded) {
      tab = 0;
      if (model.bytes >= 10 * 1000 * 1000 * 1000 &&
          !settings.achievements.contains('big_model')) {
        recordEngagement('big_model');
      }
    }
    notifyListeners();
  }

  /// Opens a saved conversation from the sidebar history. API-backed chats
  /// (including Fastel Server chats) reconnect the right endpoint/model first
  /// so the history opens ready to continue.
  Future<void> openConversation(Conversation conversation) async {
    tab = 0;
    notifyListeners();
    final remote = parseRemoteConversationFileName(conversation.modelFileName);
    if (remote != null) {
      if (remote.id == kFastelServerId) {
        final key = remote.model.trim().isNotEmpty
            ? remote.model.trim()
            : settings.fastelServerModel;
        final ok = await ensureServerModel(key, keepTurns: true);
        if (ok) await chat.openConversation(conversation);
        return;
      }
      RemoteEndpoint? ep;
      for (final e in settings.apiEndpoints) {
        if (e.id == remote.id) {
          ep = e;
          break;
        }
      }
      if (ep != null) {
        if (remote.model.trim().isNotEmpty) {
          ep = ep.copyWith(model: remote.model.trim());
        }
        chat.configure(
          config: settings.engineConfig,
          sampling: settings.sampling,
          systemPrompt: activePersonaPrompt,
          thinkingEnabled: settings.thinkingEnabled,
        );
        await chat.connectRemote(ep, keepTurns: true);
      }
      await chat.openConversation(conversation);
      return;
    }
    await chat.openConversation(conversation);
  }

  void startNewChat() {
    chat.newChat();
    tab = 0;
    notifyListeners();
  }

  void setLocale(String code) => settings.update((s) => s.localeCode = code);

  void setTheme(ThemeMode mode) => settings.update((s) => s.themeMode = mode);

  @override
  void dispose() {
    if (_apiServer?.isRunning == true) {
      unawaited(_apiServer!.stop());
    }
    // Never leave a tandem-server child behind when the state is torn down.
    server.stopSync();
    settings.removeListener(_onSettingsChanged);
    downloads.removeListener(notifyListeners);
    store.removeListener(notifyListeners);
    chat.removeListener(_onChatChanged);
    benchmarks.removeListener(notifyListeners);
    tools.removeListener(notifyListeners);
    mcp.removeListener(notifyListeners);
    super.dispose();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope is missing above this widget');
    return scope!.notifier!;
  }

  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

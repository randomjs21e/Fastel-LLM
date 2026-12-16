import 'package:fastel_core/fastel_core.dart';
import 'package:material_ui/material_ui.dart';

import 'benchmarks.dart';
import 'catalog/downloads.dart';
import 'catalog/model_store.dart';
import 'chat/chat_controller.dart';
import 'conversations.dart';
import 'settings/app_settings.dart';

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
  }) {
    settings.addListener(_onSettingsChanged);
    downloads.addListener(notifyListeners);
    store.addListener(notifyListeners);
    chat.addListener(notifyListeners);
    benchmarks.addListener(notifyListeners);
  }

  final AppSettings settings;
  final DeviceProfile device;
  final ModelStore store;
  final DownloadManager downloads;
  final ChatController chat;
  final BenchmarkStore benchmarks;

  int tab = 0;

  /// When true, chat runs the local desktop agent loop (file/system/Python tools).
  bool agentMode = false;

  /// Desktop sidebar visibility (collapsible like Ollama/ChatGPT desktop).
  bool sidebarOpen = true;

  void toggleAgentMode() {
    agentMode = !agentMode;
    notifyListeners();
  }

  void toggleSidebar() {
    sidebarOpen = !sidebarOpen;
    notifyListeners();
  }

  /// System prompt of the persona the user picked in Settings.
  String get activePersonaPrompt =>
      settings.personaPrompts[settings.activePersona] ?? '';

  void _onSettingsChanged() {
    chat.configure(
      config: settings.engineConfig,
      sampling: settings.sampling,
      systemPrompt: activePersonaPrompt,
    );
    notifyListeners();
  }

  void selectTab(int index) {
    if (tab == index) return;
    tab = index;
    notifyListeners();
  }

  /// Loads [model] and jumps to the chat tab. This is the single entry point
  /// used by the catalogue, the detail sheet and the settings screen.
  Future<void> openModel(InstalledModel model) async {
    chat.configure(
      config: settings.engineConfig,
      sampling: settings.sampling,
      systemPrompt: activePersonaPrompt,
    );
    await chat.load(model);
    if (chat.isLoaded) {
      tab = 0;
    }
    notifyListeners();
  }

  /// Opens a saved conversation from the sidebar history.
  Future<void> openConversation(Conversation conversation) async {
    tab = 0;
    notifyListeners();
    await chat.openConversation(conversation);
  }

  void startNewChat() {
    chat.newChat();
    tab = 0;
    notifyListeners();
  }

  void setLocale(String code) =>
      settings.update((s) => s.localeCode = code);

  void setTheme(ThemeMode mode) =>
      settings.update((s) => s.themeMode = mode);

  @override
  void dispose() {
    settings.removeListener(_onSettingsChanged);
    downloads.removeListener(notifyListeners);
    store.removeListener(notifyListeners);
    chat.removeListener(notifyListeners);
    benchmarks.removeListener(notifyListeners);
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

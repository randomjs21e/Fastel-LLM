import 'dart:async';
import 'dart:io';

import 'package:fastel_core/fastel_core.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/agent_tools.dart';
import 'core/app_state.dart';
import 'core/benchmarks.dart';
import 'core/catalog/downloads.dart';
import 'core/catalog/model_store.dart';
import 'core/chat/chat_controller.dart';
import 'core/conversations.dart';
import 'core/platform/app_paths.dart';
import 'core/settings/app_settings.dart';
import 'core/tools/mcp_client.dart';
import 'core/tools/tools_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await AppPaths.init();
  final settings = await AppSettings.load();

  // Device facts come from native code; the catalogue needs them before the
  // first frame so fit badges never flash "unknown".
  DeviceProfile device;
  try {
    device = await FastelEngine.deviceInfo(storagePath: AppPaths.modelsDir.path);
  } catch (e) {
    // Running on a platform where the library is not built yet (e.g. macOS
    // without the CocoaPods target). Keep the app usable but honest.
    stderr.writeln('FastelCore unavailable: $e');
    device = const DeviceProfile(
      ramTotalBytes: 6 << 30,
      ramAvailableBytes: 3 << 30,
      storageFreeBytes: 0,
      cpuCores: 4,
      pageSizeBytes: 4096,
      platform: FastelPlatform.unknown,
      sdkInt: 0,
      features: 0,
    );
  }

  final store = ModelStore();
  await store.load();

  final benchmarks = BenchmarkStore();
  await benchmarks.load();

  final conversations = ConversationStore();
  await conversations.load();

  final tools = ToolsStore();
  await tools.load();
  AgentTools.toolsStore = tools;

  final mcp = McpManager();
  await mcp.load();

  final downloads = DownloadManager(store: store);
  final chat = ChatController(store: store, conversations: conversations)
    ..configure(
      config: settings.engineConfig,
      sampling: settings.sampling,
      systemPrompt: settings.personaPrompts[settings.activePersona] ?? '',
      thinkingEnabled: settings.thinkingEnabled,
    );

  final state = AppState(
    settings: settings,
    device: device,
    store: store,
    downloads: downloads,
    chat: chat,
    benchmarks: benchmarks,
    tools: tools,
    mcp: mcp,
  );

  // Pick up a download that was interrupted by the last app close.
  unawaited(downloads.restore());
  unawaited(mcp.connectEnabled());

  runApp(FastelApp(state: state));

  // Desktop: reopen the last model + conversation in the background so the
  // first question after launch does not wait for a manual model pick.
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    unawaited(state.restoreLastSession());
  }
}

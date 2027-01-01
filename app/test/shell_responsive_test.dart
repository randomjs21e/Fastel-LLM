import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fastel_core/fastel_core.dart';
import 'package:fastel_llm/core/agent_tools.dart';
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
import 'package:fastel_llm/app.dart';

void main() {
  Future<void> pumpShellAtSize(
    WidgetTester tester, {
    required Size size,
    required Brightness brightness,
  }) async {
    final tmp = await tester.runAsync(() async {
      final base = Directory(r'D:\temp');
      return Directory(
        '${base.existsSync() ? base.path : Directory.systemTemp.path}/fastel_shell_test_${DateTime.now().microsecondsSinceEpoch}',
      ).create(recursive: true);
    });
    AppPaths.debugSetDataDir(tmp!);
    AgentTools.debugSandboxDir = '${tmp.path}/sandbox';
    AgentTools.toolsStore = null;

    final settings = AppSettings.defaults();
    settings.onboarded = true;
    settings.themeMode = brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light;
    const device = DeviceProfile(
      ramTotalBytes: 8 << 30,
      ramAvailableBytes: 4 << 30,
      storageFreeBytes: 20 << 30,
      cpuCores: 8,
      pageSizeBytes: 4096,
      platform: FastelPlatform.windows,
      sdkInt: 0,
      features: 0,
    );
    final store = ModelStore();
    final tools = ToolsStore(storageDir: tmp);
    final mcp = McpManager();
    final chat = ChatController(store: store, conversations: ConversationStore());
    final state = AppState(
      settings: settings,
      device: device,
      store: store,
      downloads: DownloadManager(store: store),
      chat: chat,
      benchmarks: BenchmarkStore(),
      tools: tools,
      mcp: mcp,
    );

    try {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(FastelApp(state: state));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'initial tab at $size ($brightness)');

      for (var i = 1; i < 5; i++) {
        state.selectTab(i);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull, reason: 'tab $i at $size ($brightness)');
      }
    } finally {
      
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        try {
          if (await tmp.exists()) await tmp.delete(recursive: true);
        } catch (_) {}
      });
    }
  }

  testWidgets('Shell renders all 5 tabs at mobile 360x800 dark & light without overflow', (tester) async {
    await pumpShellAtSize(tester, size: const Size(360, 800), brightness: Brightness.dark);
    await pumpShellAtSize(tester, size: const Size(360, 800), brightness: Brightness.light);
  });

  testWidgets('Shell renders all 5 tabs at desktop 1366x850 without overflow', (tester) async {
    await pumpShellAtSize(tester, size: const Size(1366, 850), brightness: Brightness.dark);
  });
}

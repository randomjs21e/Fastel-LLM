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
import 'package:fastel_llm/features/tools/tools_screen.dart';
import 'package:fastel_llm/features/widgets/markdown_text.dart';

void main() {
  testWidgets('MarkdownText renders code block and table without errors', (tester) async {
    const md = '# Başlıq\n\nBu **qalın** və `kod` mətnidir.\n\n```html\n<div>Salam</div>\n```\n\n| A | B |\n|---|---|\n| 1 | 2 |';
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: MarkdownText(text: md))),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Brauzerdə aç', findRichText: true), findsOneWidget);
    expect(find.text('Saxla', findRichText: true), findsOneWidget);
  });

  testWidgets('ToolsScreen tabs render, task add and calculator work', (tester) async {
    final tmp = await tester.runAsync(() async {
      final base = Directory(r'D:\temp');
      return Directory(
        '${base.existsSync() ? base.path : Directory.systemTemp.path}/fastel_widget_test_${DateTime.now().microsecondsSinceEpoch}',
      ).create(recursive: true);
    });
    AppPaths.debugSetDataDir(tmp!);
    AgentTools.debugSandboxDir = '${tmp.path}/sandbox';
    AgentTools.toolsStore = null;

    final settings = AppSettings.defaults();
    settings.onboarded = true;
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
      tester.view.physicalSize = const Size(420, 860);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData.dark(),
        home: AppScope(state: state, child: const ToolsScreen()),
      ));
      await tester.pump();

      await tester.enterText(find.byType(TextField).first, 'Widget test tapşırığı');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      expect(tools.tasks.length, 1);
      expect(tools.tasks.first.title, 'Widget test tapşırığı');

      final calcTab = find.text('Hesablayıcı').first;
      await tester.ensureVisible(calcTab);
      await tester.pump();
      await tester.tap(calcTab);
      await tester.pump();
      for (final key in ['7', '×', '8', '=']) {
        final finder = find.text(key).first;
        await tester.ensureVisible(finder);
        await tester.pump();
        await tester.tap(finder);
        await tester.pump();
      }
      expect(tester.takeException(), isNull);
      expect(find.textContaining('56').evaluate().isNotEmpty, isTrue);
    } finally {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        try {
          if (await tmp.exists()) await tmp.delete(recursive: true);
        } catch (_) {}
      });
    }
  });
}

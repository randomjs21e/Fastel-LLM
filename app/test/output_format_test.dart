import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fastel_core/fastel_core.dart';
import 'package:fastel_llm/core/app_state.dart';
import 'package:fastel_llm/core/benchmarks.dart';
import 'package:fastel_llm/core/catalog/downloads.dart';
import 'package:fastel_llm/core/catalog/model_store.dart';
import 'package:fastel_llm/core/chat/chat_controller.dart';
import 'package:fastel_llm/core/chat/thinking_split.dart';
import 'package:fastel_llm/core/conversations.dart';
import 'package:fastel_llm/core/platform/app_paths.dart';
import 'package:fastel_llm/core/settings/app_settings.dart';
import 'package:fastel_llm/core/tools/mcp_client.dart';
import 'package:fastel_llm/core/tools/tools_store.dart';
import 'package:fastel_llm/features/chat/chat_screen.dart';
import 'package:fastel_llm/features/widgets/markdown_text.dart';
import 'package:fastel_llm/features/widgets/thinking_card.dart';
import 'dart:io';

void main() {
  test('splitThinking extracts closed, unclosed and template-preopened tags', () {
    final closed = splitThinking('<thinking>Addım 1\nAddım 2</thinking>\n\nCavab: 42');
    expect(closed.thinking, 'Addım 1\nAddım 2');
    expect(closed.answer, 'Cavab: 42');
    expect(closed.thinkingOpen, isFalse);

    final shortTag = splitThinking('<think>qısa</think>Hazır');
    expect(shortTag.thinking, 'qısa');
    expect(shortTag.answer, 'Hazır');

    final open = splitThinking('<thinking>hələ düşünürəm');
    expect(open.thinkingOpen, isTrue);
    expect(open.answer, isEmpty);
    expect(open.thinking, 'hələ düşünürəm');

    final stray = splitThinking('şablon düşüncəsi</thinking>Son cavab');
    expect(stray.thinking, 'şablon düşüncəsi');
    expect(stray.answer, 'Son cavab');
    expect(stray.thinkingOpen, isFalse);

    expect(stripThinking('<thinking>{"tool":"rm"}</thinking>Yox'), 'Yox');
  });

  testWidgets('ThinkingCard expands while active and auto-collapses when done', (tester) async {
    var active = true;
    late StateSetter setStateOuter;
    await tester.pumpWidget(MaterialApp(
      home: StatefulBuilder(builder: (context, setS) {
        setStateOuter = setS;
        return Scaffold(
          body: ThinkingCard(thinking: 'Bir düşüncə nümunəsi 2+2=4', active: active),
        );
      }),
    ));
    await tester.pump();
    expect(find.text('Düşünür...'), findsOneWidget);
    expect(find.textContaining('2+2=4', findRichText: true), findsOneWidget);

    setStateOuter(() => active = false);
    await tester.pump();
    expect(find.text('Fikirləmə prosesi'), findsOneWidget);
    expect(find.textContaining('2+2=4', findRichText: true), findsNothing);

    await tester.tap(find.text('Fikirləmə prosesi'));
    await tester.pump();
    expect(find.textContaining('2+2=4', findRichText: true), findsOneWidget);
  });

  testWidgets('ChatScreen renders thinking bubble as card, not raw tags', (tester) async {
    AppPaths.debugSetDataDir(Directory.systemTemp);
    final settings = AppSettings.defaults()..onboarded = true;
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
    final chat = ChatController(store: store, conversations: ConversationStore());
    chat.turns.add(ChatTurn(
      role: 'assistant',
      text: '<thinking>Baxaq 1-ci və 2-ci</thinking>\n\nHazır **cavab**: 4',
    ));
    final state = AppState(
      settings: settings,
      device: device,
      store: store,
      downloads: DownloadManager(store: store),
      chat: chat,
      benchmarks: BenchmarkStore(),
      tools: ToolsStore(),
      mcp: McpManager(),
    );

    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(400, 850);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: AppScope(state: state, child: const ChatScreen())));
    await tester.pump();

    expect(find.text('Fikirləmə prosesi'), findsOneWidget);
    expect(find.textContaining('<thinking>', findRichText: true), findsNothing);
    expect(find.textContaining('cavab', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('MarkdownText renders polished table and bar/line/pie charts at 360px', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.reset);

    const tableMd = 'Müqayisə:\n\nModel | Hız | Qual\n|---|---|---|\nA | 40 | 9\nB | 32 | 10\n';
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: MarkdownText(text: tableMd))),
    ));
    await tester.pump();
    expect(find.text('CSV kopyala', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);

    const barMd = '''Qrafik nümayişi:

```chart
{"type":"bar","title":"Aylıq satış","labels":["Yan","Fev","Mar"],"values":[12, 19, 7]}
```
''';
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: MarkdownText(text: barMd))),
    ));
    await tester.pump();
    expect(find.text('Aylıq satış'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Cədvəl'));
    await tester.pump();
    expect(find.text('Etiket'), findsOneWidget);
    await tester.tap(find.text('Qrafik'));
    await tester.pump();
    expect(tester.takeException(), isNull);

    const multiMd = '''```chart
{"type":"line","title":"Trend","labels":["Q1","Q2","Q3","Q4"],"series":[{"name":"2025","values":[10,14,13,20]},{"name":"2026","values":[12,16,19,25]}]}
```

```chart
{"type":"pie","title":"Bazar payı","labels":["A","B","C"],"values":[50,30,20]}
```
''';
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: MarkdownText(text: multiMd))),
    ));
    await tester.pump();
    expect(find.text('Trend'), findsOneWidget);
    expect(find.text('Bazar payı'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

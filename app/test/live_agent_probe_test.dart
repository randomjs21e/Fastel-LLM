// Live end-to-end probe of the REAL app pipeline (ChatController + fastel_core
// FFI + a real GGUF from the new lineup). Skipped in normal `flutter test` runs.
//
// Run from app/build/windows/x64/runner/Debug (fastel_core.dll + CUDA DLLs):
//   $env:FASTEL_LIVE = '1'
//   flutter test --no-pub --packages=D:/Fastel/app/.dart_tool/package_config.json `
//     D:/Fastel/app/test/live_agent_probe_test.dart
// Uses temp D: data dirs only — real user settings/chats are never touched.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fastel_core/fastel_core.dart';
import 'package:fastel_llm/core/agent_tools.dart';
import 'package:fastel_llm/core/catalog/catalog.dart';
import 'package:fastel_llm/core/catalog/model_store.dart';
import 'package:fastel_llm/core/chat/chat_controller.dart';
import 'package:fastel_llm/core/conversations.dart';
import 'package:fastel_llm/core/platform/app_paths.dart';
import 'package:fastel_llm/core/settings/app_settings.dart';
import 'package:fastel_llm/core/tools/tools_store.dart';

void main() {
  test('LIVE: ChatController chat + Agent tools on a new-lineup model (AC/CUDA)',
      () async {
    final tmp = await Directory(
      'D:/temp/fastel_live_probe_${DateTime.now().microsecondsSinceEpoch}',
    ).create(recursive: true);
    AppPaths.debugSetDataDir(tmp);
    await Directory('${tmp.path}/models').create();
    await Directory('${tmp.path}/chats').create();
    final sandbox = Directory('${tmp.path}/agent_sandbox');
    AgentTools.debugSandboxDir = sandbox.path;
    final tools = ToolsStore(storageDir: Directory('${tmp.path}/tools'));
    await tools.load();
    AgentTools.toolsStore = tools;

    // Default to the fast phone model (Gemma 4 E2B-it); override with
    // FASTEL_LIVE_MODEL=<gguf> to probe a bigger model from the lineup.
    final candidates = <String>[
      Platform.environment['FASTEL_LIVE_MODEL'] ?? '',
      'D:/Fastel/models/${ModelStore.gemma4E2bFile}',
      'D:/Fastel/models/${ModelStore.qwen25_7bFile}',
      'D:/Fastel/models/${ModelStore.qwen30bA3bFile}',
    ].where((p) => p.isNotEmpty && File(p).existsSync()).toList();
    if (candidates.isEmpty) {
      throw StateError('No live model GGUF found on D:/Fastel/models');
    }
    final ggufPath = candidates.first;
    final fileName = ggufPath.split('/').last;
    // ignore: avoid_print
    print('LIVE MODEL: $ggufPath');
    final model = InstalledModel(
      fileName: fileName,
      displayName: ModelStore.canonicalName(fileName, fileName),
      repoId: '',
      quant: Fit.parseQuant(fileName),
      bytes: File(ggufPath).lengthSync(),
      addedAt: DateTime.now(),
      dirPath: ggufPath.substring(0, ggufPath.length - fileName.length - 1),
    );
    final store = ModelStore();
    await store.add(model);
    final liveDraft = Platform.environment['FASTEL_LIVE_DRAFT'] ?? '';
    final liveThinking = Platform.environment['FASTEL_LIVE_THINKING'] != '0';
    final chat = ChatController(store: store, conversations: ConversationStore())
      ..configure(
        config: EngineConfig(
          contextLength: 4096,
          specNgram: liveDraft.isNotEmpty ? 0 : 4,
          draftModelPath: liveDraft,
          draftTokens: 4,
        ),
        sampling: const SamplingParams(temperature: 0.7, maxTokens: 400),
        systemPrompt: AppSettings.defaultPersonaPrompt,
        thinkingEnabled: liveThinking,
      );
    addTearDown(chat.dispose);

    void report(String title) {
      final t = chat.turns.isNotEmpty ? chat.turns.last : null;
      final ttft = t?.secondsToFirstToken;
      final tps = t?.tokensPerSecond;
      final text = (t?.text ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
      // ignore: avoid_print
      print(
        '$title\n'
        '  TTFT=${ttft == null ? '-' : '${(ttft * 1000).round()} ms'} '
        'DECODE_TPS=${tps == null ? '-' : tps.toStringAsFixed(1)} '
        'PIECES=${t?.tokenPieces} ERROR=${chat.error ?? 'none'}\n'
        '  TEXT: ${text.length > 480 ? '${text.substring(0, 480)}...' : text}',
      );
      if (t != null && t.toolTrace.isNotEmpty) {
        for (final tr in t.toolTrace) {
          final out = tr.output.replaceAll(RegExp(r'\s+'), ' ').trim();
          // ignore: avoid_print
          print(
            '  TOOL ${tr.tool} args=${tr.argsJson} ok=${tr.ok} '
            'durationMs=${tr.durationMs}\n'
            '    OUTPUT: ${out.length > 300 ? '${out.substring(0, 300)}...' : out}',
          );
        }
      } else {
        // ignore: avoid_print
        print('  TOOL TRACE: (boş)');
      }
    }

    Future<void> sendAndWait(String text, {bool agentMode = false}) async {
      await chat.send(text, agentMode: agentMode);
      while (chat.isGenerating) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }

    final loadStart = DateTime.now();
    await chat.load(model);
    // ignore: avoid_print
    print(
      'LOAD_MS=${DateTime.now().difference(loadStart).inMilliseconds} '
      'isLoaded=${chat.isLoaded}',
    );
    expect(chat.isLoaded, isTrue, reason: chat.error);

    await sendAndWait('Python-da Fibonacci funksiyasını yaz.');
    report('NORMAL_CHAT_1 (system-role persona)');
    expect(chat.error, isNull);
    expect(chat.turns.last.text.trim(), isNotEmpty);
    expect(
      chat.turns.where((t) => t.isUser).any(
            (t) => t.text.contains('You are Fastel LLM'),
          ),
      isFalse,
      reason: 'Persona user turn-ə sızıb',
    );

    await sendAndWait('İndi eyni funksiyanı rekursiv variantda yaz.');
    report('NORMAL_CHAT_2 (KV prefix reuse)');
    expect(chat.error, isNull);

    await sendAndWait('Fastel nədir?');
    report('IDENTITY_Q (Fastel nədir?)');
    expect(chat.error, isNull);

    // Known SFT artefact: the model sometimes collapses to literal
    // "No_answer."; ChatController must retry and never surface that token.
    await sendAndWait('Novruz bayramı nədir?');
    report('NO_ANSWER_GUARD (Novruz bayramı nədir?)');
    expect(chat.error, isNull);
    expect(chat.turns.last.text.trim(), isNotEmpty);
    expect(chat.turns.last.text.toLowerCase(), isNot(contains('no_answer')));

    chat.newChat();
    await sendAndWait(
      'Hesabla: (125 * 4) - 18 nəyə bərabərdir? calculator alətini işlət.',
      agentMode: true,
    );
    report('AGENT_CALC');
    expect(chat.error, isNull);
    expect(
      chat.turns.last.toolTrace,
      isNotEmpty,
      reason: 'AGENT_CALC: alət çağrısı olmadı',
    );

    chat.newChat();
    await sendAndWait(
      'Qeyd yarat: başlıq "Hackathon planı", məzmun "Model və agent test edildi".',
      agentMode: true,
    );
    report('AGENT_NOTE');
    expect(chat.error, isNull);
    expect(tools.notes, isNotEmpty, reason: 'AGENT_NOTE: qeyd saxlanmadı');
    // ignore: avoid_print
    print('  NOTES_STORE: ${tools.notes.map((n) => '${n.title} | ${n.body}').join(' ; ')}');

    chat.newChat();
    await sendAndWait(
      'Sandbox-a "salam_fastel.txt" adlı fayl yaz, məzmunu "Azərbaycan süni intellekt" olsun.',
      agentMode: true,
    );
    report('AGENT_FILE');
    expect(chat.error, isNull);
    final f = File('${sandbox.path}/salam_fastel.txt');
    expect(
      await f.exists(),
      isTrue,
      reason: 'AGENT_FILE: fayl sandbox-da yaranmadı',
    );
    // ignore: avoid_print
    print('  SANDBOX_FILE: ${await f.readAsString()}');
    // ignore: avoid_print
    print('VERIFY_RESULT=PASS (bütün canlı testlər keçdi)');
  },
      skip: Platform.environment['FASTEL_LIVE'] != '1',
      timeout: const Timeout(Duration(minutes: 8)));
}

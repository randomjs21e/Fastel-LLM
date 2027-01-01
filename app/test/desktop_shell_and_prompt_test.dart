import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fastel_core/fastel_core.dart';
import 'package:fastel_llm/core/api/remote_api.dart';
import 'package:fastel_llm/core/engagement.dart';
import 'package:fastel_llm/core/chat/thinking_split.dart';
import 'package:fastel_llm/core/catalog/model_store.dart';
import 'package:fastel_llm/core/device_advisor.dart';
import 'package:fastel_llm/core/chat/chat_controller.dart';
import 'package:fastel_llm/core/chat/follow_ups.dart';
import 'package:fastel_llm/core/platform/app_paths.dart';
import 'package:fastel_llm/core/settings/app_settings.dart';

void main() {
  test('system prompt can be disabled: no system role is sent at all', () {
    final user = ChatTurn(role: 'user', text: 'Bakı harada yerləşir?');
    final history = ChatController.buildHistory(turns: [user], systemPrompt: '');
    expect(history.map((m) => m.role), ['user']);
  });

  test('lossless Turbo draft config wires through EngineConfig and settings', () {
    final tmp = Directory.systemTemp.createTempSync('fastel_turbo_cfg_test');
    try {
      AppPaths.debugSetDataDir(tmp);
      final s = AppSettings.defaults();
      expect(s.turboSpecEnabled, isFalse);
      s.turboSpecEnabled = true;
      s.draftSpecTokens = 6;
      final cfg = s.engineConfig;
      expect(cfg.draftModelPath, endsWith('Qwen3-0.6B-Q4_K_M.gguf'));
      expect(cfg.draftTokens, 6);
      final roundTrip = EngineConfig.fromJson(cfg.toJson());
      expect(roundTrip.draftModelPath, cfg.draftModelPath);
      expect(roundTrip.draftTokens, 6);
      s.turboSpecEnabled = false;
      expect(s.engineConfig.draftModelPath, isEmpty);
    } finally {
      tmp.deleteSync(recursive: true);
    }
  });

  test('Fastel app knowledge block is injected for every new-lineup model', () {
    for (final f in [
      ModelStore.qwen30bA3bFile,
      ModelStore.glm47FlashFile,
      ModelStore.qwen3Next80bFile,
      ModelStore.gptOss120bFile,
      ModelStore.gemma4E2bFile,
      ModelStore.qwen25_7bFile,
    ]) {
      expect(ChatController.needsAppKnowledge(f), isTrue, reason: f);
    }
    expect(ChatController.needsAppKnowledge(''), isFalse);
    expect(AppSettings.fastelKnowledgePrompt, contains('calculator'));
    expect(AppSettings.fastelKnowledgePrompt, contains('Qwen3-30B-A3B'));
    expect(AppSettings.fastelKnowledgePrompt, contains('GLM-4.7-Flash'));
    expect(AppSettings.fastelKnowledgePrompt, contains('Qwen3-Next-80B-A3B'));
    expect(AppSettings.fastelKnowledgePrompt, contains('Gemma 4 E2B-it'));
    expect(AppSettings.fastelKnowledgePrompt, contains('DeepSeek'));
    expect(AppSettings.fastelKnowledgePrompt, contains('127.0.0.1:11435'));
    expect(AppSettings.fastelKnowledgePrompt, contains('Fastel Server'));
    expect(AppSettings.fastelKnowledgePrompt, contains('27.95'));
    expect(AppSettings.fastelKnowledgePrompt, contains('16.18'));
    expect(AppSettings.fastelKnowledgePrompt, contains('2.25'));
    expect(AppSettings.fastelKnowledgePrompt, contains('1.8 tok/s'));
    expect(AppSettings.fastelKnowledgePrompt, contains('113–159'));
    expect(AppSettings.fastelKnowledgePrompt, contains('~36 tok/s'));
    expect(AppSettings.fastelKnowledgePrompt, isNot(contains('Qwen3-8B')));
    expect(AppSettings.fastelKnowledgePrompt, isNot(contains('Fastel-4B')));
    expect(AppSettings.fastelKnowledgePrompt, isNot(contains('gemma-3')));
  });

  test('API endpoint, engagement and link helpers behave', () {
    expect(
      RemoteApi.normalizeBase('http://127.0.0.1:1234/v1/'),
      'http://127.0.0.1:1234/v1',
    );
    expect(
      RemoteApi.normalizeBase('http://127.0.0.1:11435'),
      'http://127.0.0.1:11435/v1',
    );
    expect(
      ModelStore.normalizeModelUrl(
        'https://huggingface.co/unsloth/X-GGUF/blob/main/X-Q4_K_M.gguf',
      ),
      'https://huggingface.co/unsloth/X-GGUF/resolve/main/X-Q4_K_M.gguf',
    );
    final day = DateTime(2026, 12, 30, 10);
    expect(
      Engagement.todayKey(day),
      '2026-12-30',
    );
    final (s0, fresh0) = Engagement.updateStreak(
      currentStreak: 0,
      lastActiveDate: '',
      now: day,
    );
    expect(s0, 1);
    expect(fresh0, isTrue);
    final (s1, fresh1) = Engagement.updateStreak(
      currentStreak: 1,
      lastActiveDate: '2026-12-30',
      now: day,
    );
    expect(s1, 1);
    expect(fresh1, isFalse);
    final (s3, _) = Engagement.updateStreak(
      currentStreak: 2,
      lastActiveDate: '2026-12-29',
      now: day,
    );
    expect(s3, 3);
    expect(Engagement.levelForXp(0), 1);
    expect(Engagement.levelForXp(250), 3);
    final unlocked = Engagement.evaluate(
      event: 'message',
      totalUserMessages: 1,
      streakDays: 1,
      alreadyUnlocked: const {},
    );
    expect(unlocked, contains('first_chat'));
  });

  test('thinking splitter also supports [think] tags and gpt-oss harmony channels', () {
    final a = splitThinking('[think]\nqısa düşüncə\n[/think]\nYekun cavab.');
    expect(a.thinking, 'qısa düşüncə');
    expect(a.answer, 'Yekun cavab.');
    final b = splitThinking(
      '<|channel|>analysis<|message|>17*23=391<|end|><|channel|>final<|message|>391<|return|>',
    );
    expect(b.thinking, contains('391'));
    expect(b.answer, '391');
  });

  test('thinking toggle adds the AZ nudge for Qwen models and never edits user turns', () {
    final user = ChatTurn(role: 'user', text: 'Salam');
    final on = ChatController.buildHistory(
      turns: [user],
      systemPrompt: 'Sən Fastel LLM-sən.',
      arch: 'qwen3moe',
      thinkingEnabled: true,
    );
    expect(on.first.role, 'system');
    expect(on.first.content, contains('addımlarla düşün'));
    expect(on.last.content, 'Salam');
    final off = ChatController.buildHistory(
      turns: [user],
      systemPrompt: 'Sən Fastel LLM-sən.',
      arch: 'qwen3moe',
      thinkingEnabled: false,
    );
    expect(off.first.content, isNot(contains('addımlarla düşün')));
    expect(off.last.content, 'Salam');
    expect(off.last.content, isNot(contains('/no_think')));
  });

  test('thinking toggle adds Gemma 3n trigger in system role, removable', () {
    final user = ChatTurn(role: 'user', text: '2+2?');
    final on = ChatController.buildHistory(
      turns: [user], systemPrompt: '', arch: 'gemma3n', thinkingEnabled: true);
    expect(on.first.role, 'system');
    expect(on.first.content, contains("Let's think carefully"));
    final off = ChatController.buildHistory(
      turns: [user], systemPrompt: '', arch: 'gemma3n', thinkingEnabled: false);
    expect(off.map((m) => m.role), ['user']);
    final qwen = ChatController.buildHistory(
      turns: [user], systemPrompt: '', arch: 'qwen3', thinkingEnabled: true);
    expect(qwen.first.role, 'system');
    expect(qwen.first.content, contains('addımlarla düşün'));
    final qwenOff = ChatController.buildHistory(
      turns: [user], systemPrompt: '', arch: 'qwen3', thinkingEnabled: false);
    expect(qwenOff.map((m) => m.role), ['user']);
  });

  test(
    'buildHistory passes persona via system role and keeps user turn clean',
    () {
      final user = ChatTurn(role: 'user', text: 'Python-da Fibonacci yaz.');
      final history1 = ChatController.buildHistory(
        turns: [user],
        systemPrompt: 'Sən Fastel LLM-sən.',
      );
      expect(history1.first.role, 'system');
      expect(history1.first.content, contains('Sən Fastel LLM-sən.'));
      expect(history1.last.role, 'user');
      expect(history1.last.content, 'Python-da Fibonacci yaz.');
      expect(history1.last.content, isNot(contains('Sən Fastel LLM')));

      // Second turn: leading system prompt (and therefore KV prefix) stays
      // byte-identical so fastel.cpp reuse_cache can keep it cached.
      final assistant = ChatTurn(
        role: 'assistant',
        text: '```python\npass\n```',
      );
      final history2 = ChatController.buildHistory(
        turns: [
          user,
          assistant,
          ChatTurn(role: 'user', text: 'İzah et'),
        ],
        systemPrompt: 'Sən Fastel LLM-sən.',
      );
      expect(history2.first.role, 'system');
      expect(history2.first.content, history1.first.content);
      expect(history2.map((m) => m.role), [
        'system',
        'user',
        'assistant',
        'user',
      ]);

      final agentHistory = ChatController.buildHistory(
        turns: [user],
        systemPrompt: 'Sən Fastel LLM-sən.',
        agentMode: true,
      );
      expect(agentHistory.first.role, 'system');
      expect(agentHistory.first.content, contains('Available tools'));
      expect(agentHistory.last.content, 'Python-da Fibonacci yaz.');
    },
  );

  test('ModelStore canonical names match the new lineup', () {
    expect(
      ModelStore.canonicalName(ModelStore.qwen30bA3bFile, 'x'),
      'Qwen3-30B-A3B (30B-A3B · Q4)',
    );
    expect(
      ModelStore.canonicalName(ModelStore.glm47FlashFile, 'x'),
      'GLM-4.7-Flash (31B · Q4)',
    );
    expect(
      ModelStore.canonicalName(ModelStore.qwen3Next80bFile, 'x'),
      'Qwen3-Next-80B-A3B (80B · Q2_K_XL)',
    );
    expect(
      ModelStore.canonicalName(ModelStore.gptOss120bFile, 'x'),
      'gpt-oss-120b (MoE · MXFP4)',
    );
    expect(
      ModelStore.canonicalName(ModelStore.gemma4E2bFile, 'x'),
      'Gemma 4 E2B-it (Telefon · 4B sinfi)',
    );
    expect(
      ModelStore.canonicalName(ModelStore.qwen25_7bFile, 'x'),
      'Qwen2.5-7B-Instruct (7B)',
    );
    expect(
      ModelStore.canonicalName(ModelStore.deepseekV41FlashFile, 'x'),
      'DeepSeek V4.1 Flash (763B · IQ1_S)',
    );
    expect(ModelStore.canonicalName('custom-model.gguf', 'Custom'), 'Custom');
  });

  DeviceProfile device(int ramGb, int freeGb, int platform) =>
      DeviceProfile(
        ramTotalBytes: ramGb << 30,
        ramAvailableBytes: (ramGb ~/ 2) << 30,
        storageFreeBytes: freeGb << 30,
        cpuCores: 8,
        pageSizeBytes: 4096,
        platform: platform,
        sdkInt: 0,
        features: 0,
      );

  test('Curated catalog covers the 7-model lineup with measured AC numbers', () {
    expect(kCuratedModels.map((m) => m.fileName).toList(), [
      ModelStore.qwen30bA3bFile,
      ModelStore.glm47FlashFile,
      ModelStore.qwen3Next80bFile,
      ModelStore.gptOss120bFile,
      ModelStore.qwen25_7bFile,
      ModelStore.gemma4E2bFile,
      ModelStore.deepseekV41FlashFile,
    ]);
    expect(
      kCuratedModels.any((m) => m.fileName == ModelStore.gemma4E2bMtpFile),
      isFalse,
    );
    for (final m in kCuratedModels) {
      if (m.available) {
        expect(m.measured, isTrue, reason: m.fileName);
        expect(m.description, contains('tok/s'), reason: m.fileName);
      } else {
        expect(m.measured, isFalse, reason: m.fileName);
        expect(m.description, isNot(contains('tok/s')), reason: m.fileName);
      }
    }
    final qwen30 = kCuratedModels.first;
    expect(qwen30.title, 'Qwen3-30B-A3B (30B-A3B · Q4)');
    expect(qwen30.quant, 'UD-Q4_K_XL');
    expect(qwen30.isMoe, isTrue);
    expect(qwen30.description, contains('27.95'));
    expect(qwen30.description, contains('42.14'));
    expect(qwen30.description, contains('13.5'));
    expect(qwen30.description, contains('7.3 GB'));
    final glm = kCuratedModels[1];
    expect(glm.description, contains('16.18'));
    expect(glm.description, contains('-rea off'));
    final next = kCuratedModels[2];
    expect(next.description, contains('~27 tok/s'));
    expect(next.description, contains('Q2'));
    final gpt = kCuratedModels[3];
    expect(gpt.description, contains('~1.8 tok/s'));
    expect(gpt.description, contains('27 s'));
    final q7 = kCuratedModels[4];
    expect(q7.description, contains('~36 tok/s'));
    final gemma = kCuratedModels[5];
    expect(gemma.description, contains('113–159'));
    expect(gemma.description, contains('0.57 s'));
    final deepseek = kCuratedModels.last;
    expect(deepseek.title, 'DeepSeek V4.1 Flash (763B · IQ1_S)');
    expect(deepseek.available, isFalse);
    expect(deepseek.description, contains('ölçüləcək'));
  });

  test('DeviceAdvisor recommends the new lineup per platform', () {
    expect(
      DeviceAdvisor.desktopOrder.map((m) => m.fileName).toList(),
      [
        ModelStore.qwen30bA3bFile,
        ModelStore.glm47FlashFile,
        ModelStore.qwen3Next80bFile,
        ModelStore.gptOss120bFile,
        ModelStore.qwen25_7bFile,
        ModelStore.gemma4E2bFile,
        ModelStore.deepseekV41FlashFile,
      ],
    );
    expect(
      DeviceAdvisor.androidOrder.map((m) => m.fileName).toList(),
      [ModelStore.gemma4E2bFile, ModelStore.qwen25_7bFile],
    );
    final win = device(16, 200, FastelPlatform.windows);
    expect(
      DeviceAdvisor.recommended(win).fileName,
      ModelStore.qwen30bA3bFile,
    );
    expect(
      DeviceAdvisor.recommended(device(8, 6, FastelPlatform.windows)).fileName,
      ModelStore.qwen25_7bFile,
    );
    expect(
      DeviceAdvisor.recommended(device(4, 4, FastelPlatform.windows)).fileName,
      ModelStore.gemma4E2bFile,
    );
    expect(
      DeviceAdvisor.recommended(device(8, 20, FastelPlatform.android)).fileName,
      ModelStore.gemma4E2bFile,
    );
    expect(
      DeviceAdvisor.androidOrder[1].fileName,
      ModelStore.qwen25_7bFile,
    );
    final deepseek = kCuratedModels.firstWhere((m) => !m.available);
    expect(DeviceAdvisor.verdictLabel(win, deepseek), 'Hazırlanır');
    expect(DeviceAdvisor.verdictLevel(win, deepseek), 3);
  });

  test('ModelStore lists the lineup in rank order and hides the Gemma 4 MTP helper',
      () async {
    final tmp = Directory.systemTemp.createTempSync('fastel_store_lineup_test');
    try {
      AppPaths.debugSetDataDir(tmp);
      final modelsDir = Directory(
        '${tmp.path}${Platform.pathSeparator}models',
      );
      await modelsDir.create(recursive: true);
      final files = [
        ModelStore.deepseekV41FlashFile,
        ModelStore.gemma4E2bFile,
        ModelStore.qwen25_7bFile,
        ModelStore.gptOss120bFile,
        ModelStore.qwen3Next80bFile,
        ModelStore.glm47FlashFile,
        ModelStore.qwen30bA3bFile,
        ModelStore.gemma4E2bMtpFile,
      ];
      for (final name in files) {
        await File(
          '${modelsDir.path}${Platform.pathSeparator}$name',
        ).writeAsBytes(const [0, 1, 2, 3]);
      }
      final store = ModelStore();
      await store.load();
      expect(store.models.map((m) => m.fileName).toList(), [
        ModelStore.qwen30bA3bFile,
        ModelStore.glm47FlashFile,
        ModelStore.qwen3Next80bFile,
        ModelStore.gptOss120bFile,
        ModelStore.qwen25_7bFile,
        ModelStore.gemma4E2bFile,
        ModelStore.deepseekV41FlashFile,
      ]);
      expect(
        store.models.any((m) => m.fileName == ModelStore.gemma4E2bMtpFile),
        isFalse,
      );
      expect(store.models.first.displayName, 'Qwen3-30B-A3B (30B-A3B · Q4)');
      expect(ModelStore.roleTag(store.models.first), contains('tok/s'));
      expect(ModelStore.roleDescription(store.models.first), contains('27.95'));
      expect(ModelStore.roleDescription(store.models.first), contains('VRAM'));
      expect(
        store.models[5].displayName,
        'Gemma 4 E2B-it (Telefon · 4B sinfi)',
      );
    } finally {
      if (await tmp.exists()) await tmp.delete(recursive: true);
    }
  });

  test('AppSettings seeds the Fastel Server endpoint when none is saved', () async {
    final defaults = AppSettings.defaults();
    expect(defaults.apiEndpoints, hasLength(1));
    final ep = defaults.apiEndpoints.first;
    expect(ep.id, 'fastel-server');
    expect(ep.label, 'Fastel Server (yerli)');
    expect(ep.baseUrl, 'http://127.0.0.1:11435/v1');
    expect(ep.apiKey, 'fastel');
    expect(ep.model, 'qwen3-30b-a3b');
    expect(defaults.apiServerEnabled, isFalse);

    final tmp = Directory.systemTemp.createTempSync('fastel_endpoint_seed_test');
    try {
      AppPaths.debugSetDataDir(tmp);
      // Missing apiEndpoints (old settings) → seeded with Fastel Server.
      await File('${tmp.path}/settings.json').writeAsString(
        '{"schema": 2, "apiServerEnabled": true}',
      );
      final seeded = await AppSettings.load();
      expect(seeded.apiEndpoints, hasLength(1));
      expect(seeded.apiEndpoints.first.toJson(), {
        'id': 'fastel-server',
        'label': 'Fastel Server (yerli)',
        'baseUrl': 'http://127.0.0.1:11435/v1',
        'apiKey': 'fastel',
        'model': 'qwen3-30b-a3b',
      });
      expect(seeded.apiServerEnabled, isTrue);

      // Existing custom endpoints are preserved (no forced duplicate).
      await File('${tmp.path}/settings.json').writeAsString(
        '{"schema": 3, "apiEndpoints": [{"id": "custom", "label": "Mine", "baseUrl": "http://127.0.0.1:1234/v1", "apiKey": "", "model": "m"}], "apiServerEnabled": false}',
      );
      final custom = await AppSettings.load();
      expect(custom.apiEndpoints.map((e) => e.id).toList(), ['custom']);
      expect(custom.apiServerEnabled, isFalse);
    } finally {
      if (await tmp.exists()) await tmp.delete(recursive: true);
    }
  });

  test(
    'AppSettings migrates legacy FastLLM 2.3 persona key and prompt',
    () async {
      final tmp = await Directory(
        'D:/temp/fastel_settings_mig_${DateTime.now().microsecondsSinceEpoch}',
      ).create(recursive: true);
      try {
        AppPaths.debugSetDataDir(tmp);
        await File('${tmp.path}/settings.json').writeAsString(
          '{"schema": 1, "personaPrompts": {"FastLLM 2.3": "You are FastLLM 2.3, an open-source assistant."}, "activePersona": "FastLLM 2.3"}',
        );
        final s = await AppSettings.load();
        expect(s.personaPrompts.containsKey('FastLLM 2.3'), isFalse);
        expect(s.activePersona, AppSettings.defaultPersonaName);
        expect(
          s.personaPrompts[AppSettings.defaultPersonaName],
          AppSettings.defaultPersonaPrompt,
        );
      } finally {
        if (await tmp.exists()) await tmp.delete(recursive: true);
      }
    },
  );

  test('AppSettings upgrades the old English default persona but keeps custom '
      'personas, memories and last session', () async {
    final tmp = await Directory(
      'D:/temp/fastel_settings_v3_${DateTime.now().microsecondsSinceEpoch}',
    ).create(recursive: true);
    try {
      AppPaths.debugSetDataDir(tmp);
      await File('${tmp.path}/settings.json').writeAsString(
        '{"schema": 2, "personaPrompts": {'
        '"Fastel LLM 2.3": "You are Fastel LLM, a precise local assistant.\\nOld.",'
        '"OldV2": "Sən Fastel LLM-sən — ... \\"Fastel nədir?\\" sualına qısa cavab: Fastel LLM ...",'
        '"Custom": "Write haiku about Baku."},'
        '"activePersona": "Fastel LLM 2.3", "systemPromptEnabled": false,'
        '"memories": ["Adım Rüstəmdir", "Adım Rüstəmdir", "  "],'
        '"lastModelFile": "${ModelStore.qwen30bA3bFile}",'
        '"lastConversationId": "conv-42"}',
      );
      final s = await AppSettings.load();
      expect(
        s.personaPrompts[AppSettings.defaultPersonaName],
        AppSettings.defaultPersonaPrompt,
      );
      expect(s.personaPrompts['OldV2'], AppSettings.defaultPersonaPrompt);
      expect(s.personaPrompts['Custom'], 'Write haiku about Baku.');
      expect(s.systemPromptEnabled, isFalse);
      expect(s.memories, ['Adım Rüstəmdir']);
      expect(s.lastModelFile, ModelStore.qwen30bA3bFile);
      expect(s.lastConversationId, 'conv-42');
    } finally {
      if (await tmp.exists()) await tmp.delete(recursive: true);
    }
  });

  test('withMemories appends saved facts to the system prompt', () {
    final base = AppSettings.defaultPersonaPrompt;
    expect(AppSettings.withMemories(base, const []), base);
    final withMem = AppSettings.withMemories(base, const [
      'Adım Rüstəmdir',
      '  ',
    ]);
    expect(withMem, contains(base.trim()));
    expect(withMem, contains('İstifadəçi haqqında yaddaş'));
    expect(withMem, contains('- Adım Rüstəmdir'));
  });

  test('buildFollowUps suggests context-appropriate next actions', () {
    final code = buildFollowUps(
      question: 'Python yaz',
      answer: '```python\nprint(1)\n```',
    );
    expect(code.map((f) => f.label), contains('Kodu izah et'));

    final math = buildFollowUps(question: '17 × 23 neçədir?', answer: '391');
    expect(math.map((f) => f.label), contains('Addım-addım izah et'));

    final long = buildFollowUps(
      question: 'Fastel nədir?',
      answer: 'A' * 400,
    );
    expect(long.map((f) => f.label), contains('Daha qısa'));
  });
}

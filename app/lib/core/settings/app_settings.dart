import 'dart:convert';
import 'dart:io';

import 'package:fastel_core/fastel_core.dart';
import 'package:material_ui/material_ui.dart';

import '../api/fastel_server_manager.dart';
import '../api/remote_api.dart';
import '../platform/app_paths.dart';

/// User preferences, persisted as a small JSON file.
///
/// No `shared_preferences` plugin: a single JSON document is easier to migrate
/// and inspect, and it keeps the native build plugin-free.
class AppSettings extends ChangeNotifier {
  AppSettings._({
    required this.localeCode,
    required this.themeMode,
    required this.threads,
    required this.contextLength,
    required this.kvType,
    required this.memoryBudgetMb,
    required this.temperature,
    required this.repeatPenalty,
    required this.maxTokens,
    required this.specNgram,
    required this.showExperimental,
    required this.systemPromptEnabled,
    required this.thinkingEnabled,
    required this.turboSpecEnabled,
    required this.draftSpecTokens,
    required this.moeCacheCpuShare,
    required this.moeCacheMb,
    required this.apiEndpoints,
    required this.apiServerEnabled,
    required this.apiServerLan,
    required this.apiServerPort,
    required this.fastelServerModel,
    required this.fastelServerAuto,
    required this.xp,
    required this.streakDays,
    required this.lastActiveDate,
    required this.totalMessages,
    required this.achievements,
    required this.personaPrompts,
    required this.activePersona,
    required this.onboarded,
    required this.hfToken,
    required this.memories,
    required this.lastModelFile,
    required this.lastConversationId,
  });

  static const String defaultPersonaName = 'Fastel LLM 2.3';
  // Prompt v6 (2026-12-29): kept short and without quoted canned answers or
  // table rules, because earlier A/B runs showed those caused broken Markdown
  // tables (Qwen family) and parroted identity sentences (Gemma) on simple
  // questions. Re-validate on the 2026-12-31 model lineup before changing.
  static const String defaultPersonaPrompt =
      r'''Sən Fastel LLM-sən — Azərbaycan dilində işləyən, istifadəçinin cihazında lokal (offline) çalışan süni intellekt köməkçisi.

Qaydalar:
- Həmişə Azərbaycan dilində, qısa və birbaşa cavab ver.
- Özünü yalnız sual veriləndə təqdim et; adın Fastel LLM-dir, "Sən kimsən?" sualına birinci şəxslə cavab ver.
- Faktı dəqiq bilmirsənsə uydurma; "Dəqiq bilmirəm" yaz.
- Kod yalnız istənəndə yaz: qısa, işlək kod blokda (```python ... ```).
- Riyaziyyat: qısa addımlar və son cavab.
- Qısa suallara cədvəl, başlıq və uzun izah yazma.''';

  /// Default local Fastel Server endpoint (Engine A / tandem.cpp, port 11435).
  /// Seeded when settings have no saved API endpoints; appears in the model
  /// picker under "API MODELLƏRİ". The model field is the alias that
  /// `fastel_server.py run <key>` serves (default key: qwen3-30b-a3b).
  static const RemoteEndpoint defaultServerEndpoint = RemoteEndpoint(
    id: kFastelServerId,
    label: kFastelServerLabel,
    baseUrl: kFastelServerBaseUrl,
    apiKey: kFastelServerApiKey,
    model: kFastelServerDefaultModel,
  );

  /// Same endpoint, but with the phone model (`gemma-4-e2b`) on Android.
  static RemoteEndpoint defaultServerEndpointFor({required bool android}) =>
      RemoteEndpoint(
        id: kFastelServerId,
        label: kFastelServerLabel,
        baseUrl: kFastelServerBaseUrl,
        apiKey: kFastelServerApiKey,
        model: android ? kFastelAndroidDefaultModel : kFastelServerDefaultModel,
      );

  /// Verified, compact facts about the Fastel app injected into the system
  /// prompt for the general models in the lineup (Qwen3-30B-A3B,
  /// GLM-4.7-Flash, Qwen3-Next-80B-A3B, gpt-oss-120b, Gemma 4 E2B-it,
  /// Qwen2.5-7B) so they can answer questions about our project accurately.
  /// Never injected for our own narrow fine-tunes (none in the current lineup).
  static const String fastelKnowledgePrompt =
      'Fastel layihəsi haqqında dəqiq faktlar (yalnız bunları əsas götür):\n'
      '- Sən Fastel LLM-sən — Fastel komandasının cihazda lokal işləyən Azərbaycan dilli köməkçisisən. ChatGPT və ya OpenAI/Google məhsulu deyilsən.\n'
      '- FastelCore mühərriki llama.cpp fork-u əsasında C++/CUDA ilə yazılıb, GGUF modellərini (Q4, Q2_K_XL, MXFP4 və s.) işlədir. Qalib mühərrik Engine A (tandem.cpp) əsaslı Fastel Server-dir (port 11435, OpenAI-uyğun; tətbiqdə "Fastel Server (yerli)" endpoint-i).\n'
      '- Tətbiq internet olmadan işləyir; Windows-da söhbət/ayarlar D:\\Fastel\\data, modellər D:\\Fastel\\models qovluğundadır.\n'
      '- Agent rejimində alətlər: calculator, unit_convert, datetime, note_add/note_list/note_delete, task_add/task_list/task_toggle/task_delete, weather, web_fetch, system_info, list_dir, read_file, search_files, write_file; Windows-da run_python (20 s) və MCP də var. Limit: 6 model addımı, 8 alət çağırışı.\n'
      '- UI-da tok/s yalnız decode müddəti ilə ölçülür; ilk token gecikməsi (TTFT) ayrıca göstərilir. KV cache ikinci sualın TTFT-sini qısaldır.\n'
      '- Yaddaş (Memory): əlfəcin düyməsi və ya Ayarlar ilə əlavə olunan faktlar sistem promptuna yazılır.\n'
      '- Ayarlarda: Düşünmə rejimi (thinking) açarı, sistem promptu açarı, Fastel Server endpoint-i və ya yerli API serveri (127.0.0.1:11435, OpenAI-uyğun), MoE CPU payı.\n'
      '- Komandanın düzəlişləri: persona ayrı system rolunda, tok/s decode-dan hesablanır, cədvəl qaydası promptdan çıxarıldı, uzun cavablar üçün yaddaş (Memory) dəstəyi.\n'
      '- Model xətti və ölçülmüş sürətlər (AC, Fastel Server / Engine A, təkbaşına): Qwen3-30B-A3B (30B-A3B · Q4; 30.5B ümumi / 3.3B aktiv, əsas model; isti ~28–42 tok/s (tuning medianı 27.95), soyuq ilk sorğu ~13.5 tok/s / TTFT ~4.3 s, yüklənmə 4.7–6.5 s, VRAM ~7.3 GB); GLM-4.7-Flash (31B · Q4; ~16 tok/s (6 run medianı 16.18), TTFT ~3.7 s, yüklənmə 6.4–7.8 s, -rea off ilə birbaşa AZ cavab); Qwen3-Next-80B-A3B (80B · Q2_K_XL; 80B ümumi / 3B aktiv, isti ~27 tok/s, soyuq 16.0, TTFT ~2.25 s, yüklənmə ~4.7 s, Q2 keyfiyyət güzəşti); gpt-oss-120b (MoE · MXFP4; 117B / ~5.1B aktiv, ~1.8 tok/s, soyuq TTFT ~27 s, harmony reasoning); Gemma 4 E2B-it (Telefon · 4B sinfi; 2.3B effektiv / 5.1B ümumi, 140+ dil, Android/telefon default; MTP draft ilə ~113–159 tok/s, TTFT 0.57 s); Qwen2.5-7B-Instruct (7B dense; ~36 tok/s, riyaziyyat və kod yaxşı, Azərbaycan nəsri zəif); DeepSeek V4.1 Flash (763B · IQ1_S) hələ hazır deyil (fayl yoxdur).\n'
      '- Yalnız yuxarıdakı ölçülmüş rəqəmləri de; başqa sürət rəqəmi uydurma.';

  /// Appends the user's saved memories (if any) to a persona prompt.
  /// Memory changes system prompt only — never user turns — so KV prefix
  /// reuse still works between turns with the same memory set.
  static String withMemories(String basePrompt, List<String> memories) {
    final items = memories
        .map((m) => m.trim())
        .where((m) => m.isNotEmpty)
        .map((m) => '- $m')
        .toList(growable: false);
    if (items.isEmpty) return basePrompt;
    return '${basePrompt.trim()}\n\n'
        'İstifadəçi haqqında yaddaş (əvvəlki söhbətlərdən, istifadəçi özü saxlayıb):\n'
        '${items.join('\n')}';
  }

  static const String codeMentorPersonaName = 'Kod mentoru';
  static const String mathTeacherPersonaName = 'Riyaziyyat müəllimi';
  static const String creativeWriterPersonaName = 'Yaradıcı yazıçı';

  static Map<String, String> get _defaultPersonas => {
    defaultPersonaName: defaultPersonaPrompt,
    codeMentorPersonaName:
        'Sən Fastel LLM-sən — Azərbaycan dilində danışan təcrübəli proqramlaşdırma '
        'mentoru. Qısa, işlək kod nümunələri ver, xətanı izah et və düzəlişi göstər. '
        'İstifadəçi hansı proqramlaşdırma dilini istəsə, onunla yaz.',
    mathTeacherPersonaName:
        'Sən Fastel LLM-sən — riyaziyyatı sadə və addım-addım izah edən müəllimsən. '
        'Həmişə Azərbaycan dilində, qısa addımlarla yaz və sonda aydın yekun cavab ver.',
    creativeWriterPersonaName:
        'Sən Fastel LLM-sən — Azərbaycan dilində canlı, təbii və yaradıcı mətnlər yazan '
        'köməkçisən. İstənilən janrda qısa hekayə, şeir və ya mətn yaz.',
  };

  factory AppSettings.defaults() => AppSettings._(
    localeCode: 'az',
    themeMode: ThemeMode.dark,
    threads: 0,
    contextLength: 0,
    kvType: KvType.auto,
    memoryBudgetMb: 0,
    temperature: 0.7,
    repeatPenalty: 1.1,
    maxTokens: 0,
    specNgram: 4,
    showExperimental: false,
    systemPromptEnabled: true,
    thinkingEnabled: true,
    turboSpecEnabled: false,
    draftSpecTokens: 4,
    moeCacheCpuShare: 0.5,
    moeCacheMb: 0,
    apiEndpoints: [defaultServerEndpointFor(android: Platform.isAndroid)],
    apiServerEnabled: false,
    apiServerLan: false,
    apiServerPort: 11435,
    fastelServerModel: Platform.isAndroid
        ? kFastelAndroidDefaultModel
        : kFastelServerDefaultModel,
    fastelServerAuto: true,
    xp: 0,
    streakDays: 0,
    lastActiveDate: '',
    totalMessages: 0,
    achievements: const [],
    personaPrompts: _defaultPersonas,
    activePersona: defaultPersonaName,
    onboarded: false,
    hfToken: '',
    memories: const [],
    lastModelFile: '',
    lastConversationId: '',
  );

  String localeCode;
  ThemeMode themeMode;

  /// 0 = auto.
  int threads;

  /// 0 = auto-fit.
  int contextLength;
  int kvType;

  /// Streaming MoE working-set cap in MB: 0 = auto, -1 = off, N = MB.
  int memoryBudgetMb;
  double temperature;

  /// Repeat penalty applied by the sampler (1.0 = off).
  double repeatPenalty;

  /// 0 = generate until EOS / context limit.
  int maxTokens;

  /// Speculative ngram draft length; 0 = off.
  int specNgram;
  bool showExperimental;

  /// When false, no persona/system prompt (and no memory block) is sent to the
  /// model — the raw base model answers. Used to A/B-test base models.
  bool systemPromptEnabled;

  /// Thinking mode: user can toggle it on/off. For Gemma 3n it adds Google's
  /// thinking trigger phrase to the system message; for Qwen models it adds
  /// the Azerbaijani step-by-step directive; other models use their template.
  bool thinkingEnabled;

  /// Lossless draft-model speculative decoding ("Fastel Turbo"): a small helper
  /// model guesses tokens ahead and the target verifies them with its exact
  /// logits. Takes effect only when the draft GGUF exists and vocab matches
  /// (engine checks both; otherwise normal decode runs).
  bool turboSpecEnabled;

  /// Max draft tokens proposed per verification pass in Turbo mode.
  int draftSpecTokens;

  /// Share of MoE expert cache misses computed on CPU in parallel with the GPU
  /// (LocalMaxxer-style hybrid). Ignored for dense models.
  double moeCacheCpuShare;

  /// MoE VRAM expert cache in MiB: 0 = auto, -1 = off, N = MiB.
  int moeCacheMb;

  /// Saved OpenAI-compatible API endpoints (local or remote server links).
  List<RemoteEndpoint> apiEndpoints;

  /// Exposes the app's loaded model as a local OpenAI-compatible HTTP API on
  /// 127.0.0.1:[apiServerPort] (default 11435 — never Ollama's 11434).
  bool apiServerEnabled;
  /// When true the API binds 0.0.0.0 (LAN / Docker / other device) instead of
  /// loopback 127.0.0.1. Use for Open WebUI running in Docker or another PC.
  bool apiServerLan;
  int apiServerPort;

  /// Last Fastel Server profile key (Engine A / tandem.cpp) selected in the
  /// app, e.g. `qwen3-30b-a3b`. Auto-started on desktop when [fastelServerAuto]
  /// is true.
  String fastelServerModel;

  /// When true (default), the desktop app launches the bundled Fastel Server
  /// for [fastelServerModel] on startup and keeps it alive for the session.
  bool fastelServerAuto;

  /// Engagement state (local only): XP, daily streak, total user messages and
  /// unlocked achievement ids.
  int xp;
  int streakDays;
  String lastActiveDate;
  int totalMessages;
  List<String> achievements;

  /// Persona name -> system prompt (e.g. "Writer" => "You are a prose writer…").
  Map<String, String> personaPrompts;

  /// The persona currently driving the chat.
  String activePersona;

  /// False until the first-run setup screen has been completed.
  bool onboarded;

  String hfToken;

  /// Persistent user facts the assistant should remember across chats.
  List<String> memories;

  /// Last successfully loaded model file — auto-loaded on next launch so the
  /// first question does not wait for a manual model pick + cold load.
  String lastModelFile;

  /// Last open conversation id — restored together with [lastModelFile].
  String lastConversationId;

  static const int _schema = 3;

  static Future<AppSettings> load() async {
    final file = AppPaths.settingsFile;
    if (!file.existsSync()) return AppSettings.defaults();
    try {
      final json =
          jsonDecode(await file.readAsString()) as Map<String, Object?>;
      final d = AppSettings.defaults();

      // Personas: tolerate missing, empty or malformed maps.
      var personas = Map<String, String>.from(d.personaPrompts);
      final rawPersonas = json['personaPrompts'];
      if (rawPersonas is Map) {
        final parsed = <String, String>{};
        rawPersonas.forEach((key, value) {
          final name = key.toString().trim();
          if (name.isEmpty) return;
          parsed[name] = value.toString();
        });
        if (parsed.isNotEmpty) personas = parsed;
      }
      // Migrate old identity prompts (FastLLM branding, verbose v2.3 prompt or
      // the previous English default) to the current Azerbaijani-first prompt.
      // Custom personas are left untouched.
      for (final entry in personas.entries.toList()) {
        final v = entry.value;
        final legacy =
            v.contains('You are FastLLM') ||
            v.contains('FastLLM 2.3') ||
            v.contains('You are Fastel LLM 2.3') ||
            v.contains('Fastel LLM 2.3, an open-source') ||
            v.contains('You are Fastel LLM, a precise') ||
            // Previous in-repo default (prompt v2) that forced format rules.
            v.contains('"Fastel nədir?" sualına qısa cavab:') ||
            v.contains('Sual qısadırsa 1–4 cümlə ilə cavab ver.');
        if (legacy && v.trim() != defaultPersonaPrompt.trim()) {
          personas[entry.key] = defaultPersonaPrompt;
        }
      }
      // Migrate legacy persona key name to the Fastel-branded default key.
      if (personas.containsKey('FastLLM 2.3')) {
        final legacy = personas.remove('FastLLM 2.3')!;
        personas.putIfAbsent(defaultPersonaName, () => legacy);
      }
      // Add newly shipped built-in presets without touching custom personas.
      for (final e in d.personaPrompts.entries) {
        personas.putIfAbsent(e.key, () => e.value);
      }
      var active = json['activePersona'] as String? ?? d.activePersona;
      if (active == 'FastLLM 2.3' && !personas.containsKey(active)) {
        active = defaultPersonaName;
      }
      if (!personas.containsKey(active)) active = personas.keys.first;

      // Seed the local Fastel Server endpoint when no API endpoint is saved
      // yet (fresh install or pre-endpoint settings). A user who already has
      // endpoints keeps their list untouched.
      final android = Platform.isAndroid;
      var endpoints = _parseEndpoints(json['apiEndpoints']);
      if (endpoints.isEmpty) {
        endpoints = [defaultServerEndpointFor(android: android)];
      } else if (android) {
        // Phone: only Gemma 4 E2B / Qwen2.5-7B are valid server profiles.
        endpoints = [
          for (final e in endpoints)
            e.id == kFastelServerId
                ? e.copyWith(
                    model: FastelServerProfiles.normalizeKeyForPlatform(
                      e.model,
                      android: true,
                    ),
                  )
                : e,
        ];
      }
      final rawServerModel =
          (json['fastelServerModel'] as String? ?? '').trim();
      // Android only accepts the phone keys (Gemma 4 E2B / Qwen2.5-7B);
      // desktop accepts any known key. Unknown/stale keys fall back to the
      // platform default.
      final serverModel = FastelServerProfiles.normalizeKeyForPlatform(
        rawServerModel,
        android: Platform.isAndroid,
      );

      return AppSettings._(
        localeCode: json['locale'] as String? ?? d.localeCode,
        themeMode: _themeFromName(json['theme'] as String?),
        threads: json['threads'] as int? ?? d.threads,
        contextLength: json['contextLength'] as int? ?? d.contextLength,
        kvType: json['kvType'] as int? ?? d.kvType,
        memoryBudgetMb: json['memoryBudgetMb'] as int? ?? d.memoryBudgetMb,
        temperature: (json['temperature'] as num?)?.toDouble() ?? d.temperature,
        repeatPenalty:
            (json['repeatPenalty'] as num?)?.toDouble() ?? d.repeatPenalty,
        maxTokens: json['maxTokens'] as int? ?? d.maxTokens,
        specNgram: json['specNgram'] as int? ?? d.specNgram,
        showExperimental:
            json['showExperimental'] as bool? ?? d.showExperimental,
        systemPromptEnabled:
            json['systemPromptEnabled'] as bool? ?? d.systemPromptEnabled,
        thinkingEnabled:
            json['thinkingEnabled'] as bool? ?? d.thinkingEnabled,
        turboSpecEnabled:
            json['turboSpecEnabled'] as bool? ?? d.turboSpecEnabled,
        draftSpecTokens: json['draftSpecTokens'] as int? ?? d.draftSpecTokens,
        moeCacheCpuShare:
            (json['moeCacheCpuShare'] as num?)?.toDouble() ?? d.moeCacheCpuShare,
        moeCacheMb: json['moeCacheMb'] as int? ?? d.moeCacheMb,
        apiEndpoints: endpoints,
        apiServerEnabled:
            json['apiServerEnabled'] as bool? ?? d.apiServerEnabled,
        apiServerLan: json['apiServerLan'] as bool? ?? d.apiServerLan,
        apiServerPort: json['apiServerPort'] as int? ?? d.apiServerPort,
        fastelServerModel: serverModel,
        fastelServerAuto:
            json['fastelServerAuto'] as bool? ?? d.fastelServerAuto,
        xp: json['xp'] as int? ?? d.xp,
        streakDays: json['streakDays'] as int? ?? d.streakDays,
        lastActiveDate: json['lastActiveDate'] as String? ?? d.lastActiveDate,
        totalMessages: json['totalMessages'] as int? ?? d.totalMessages,
        achievements: _parseStringList(json['achievements']),
        personaPrompts: personas,
        activePersona: active,
        onboarded: json['onboarded'] as bool? ?? d.onboarded,
        hfToken: json['hfToken'] as String? ?? d.hfToken,
        memories: _parseMemories(json['memories']),
        lastModelFile: json['lastModelFile'] as String? ?? d.lastModelFile,
        lastConversationId:
            json['lastConversationId'] as String? ?? d.lastConversationId,
      );
    } catch (_) {
      // A corrupt settings file must never block startup.
      return AppSettings.defaults();
    }
  }

  static List<RemoteEndpoint> _parseEndpoints(Object? raw) {
    if (raw is! List) return const [];
    final out = <RemoteEndpoint>[];
    for (final item in raw) {
      if (item is Map) {
        final ep = RemoteEndpoint.fromJson(item.cast<String, Object?>());
        if (ep.baseUrl.trim().isNotEmpty) out.add(ep);
      }
    }
    return out;
  }

  static List<String> _parseStringList(Object? raw) {
    if (raw is! List) return const [];
    final out = <String>[];
    for (final item in raw) {
      final s = item.toString().trim();
      if (s.isEmpty || out.contains(s)) continue;
      out.add(s);
    }
    return out;
  }

  static List<String> _parseMemories(Object? raw) {
    if (raw is! List) return const [];
    final out = <String>[];
    for (final item in raw) {
      final text = item.toString().trim();
      if (text.isEmpty || out.contains(text)) continue;
      out.add(text);
    }
    return out;
  }

  static ThemeMode _themeFromName(String? name) => switch (name) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  String get themeName => switch (themeMode) {
    ThemeMode.light => 'light',
    ThemeMode.dark => 'dark',
    ThemeMode.system => 'system',
  };

  EngineConfig get engineConfig => EngineConfig(
    threads: threads,
    contextLength: contextLength,
    kvType: kvType,
    memoryBudgetMb: memoryBudgetMb,
    specNgram: specNgram,
    thinking: thinkingEnabled ? 1 : 0,
    draftModelPath: turboSpecEnabled ? draftModelFile.path : '',
    draftTokens: draftSpecTokens,
    moeCacheCpuShare: moeCacheCpuShare,
    moeCacheMb: moeCacheMb,
  );

  /// Local draft helper model for lossless speculative decoding (on D:, never C:).
  static File get draftModelFile => File(
    '${AppPaths.modelsDir.path}${Platform.pathSeparator}drafts'
    '${Platform.pathSeparator}Qwen3-0.6B-Q4_K_M.gguf',
  );

  SamplingParams get sampling => SamplingParams(
    temperature: temperature,
    repeatPenalty: repeatPenalty,
    maxTokens: maxTokens,
  );

  void update(void Function(AppSettings s) mutate) {
    mutate(this);
    notifyListeners();
    _scheduleSave();
  }

  Future<void>? _saveFuture;
  bool _saveQueued = false;

  void _scheduleSave() {
    _saveQueued = true;
    _saveFuture ??= _flush();
  }

  Future<void> _flush() async {
    while (_saveQueued) {
      _saveQueued = false;
      try {
        await AppPaths.settingsFile.writeAsString(
          jsonEncode({
            'schema': _schema,
            'locale': localeCode,
            'theme': themeName,
            'threads': threads,
            'contextLength': contextLength,
            'kvType': kvType,
            'memoryBudgetMb': memoryBudgetMb,
            'temperature': temperature,
            'repeatPenalty': repeatPenalty,
            'maxTokens': maxTokens,
            'specNgram': specNgram,
            'showExperimental': showExperimental,
            'systemPromptEnabled': systemPromptEnabled,
            'thinkingEnabled': thinkingEnabled,
            'turboSpecEnabled': turboSpecEnabled,
            'draftSpecTokens': draftSpecTokens,
            'moeCacheCpuShare': moeCacheCpuShare,
            'moeCacheMb': moeCacheMb,
            'apiEndpoints': apiEndpoints.map((e) => e.toJson()).toList(),
            'apiServerEnabled': apiServerEnabled,
            'apiServerLan': apiServerLan,
            'apiServerPort': apiServerPort,
            'fastelServerModel': fastelServerModel,
            'fastelServerAuto': fastelServerAuto,
            'xp': xp,
            'streakDays': streakDays,
            'lastActiveDate': lastActiveDate,
            'totalMessages': totalMessages,
            'achievements': achievements,
            'personaPrompts': personaPrompts,
            'activePersona': activePersona,
            'onboarded': onboarded,
            'hfToken': hfToken,
            'memories': memories,
            'lastModelFile': lastModelFile,
            'lastConversationId': lastConversationId,
          }),
        );
      } on FileSystemException {
        // Persisting preferences is best-effort.
      }
    }
    _saveFuture = null;
  }
}

/// Exposes [AppSettings] to the widget tree.
class SettingsScope extends InheritedNotifier<AppSettings> {
  const SettingsScope({
    super.key,
    required AppSettings settings,
    required super.child,
  }) : super(notifier: settings);

  static AppSettings of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<SettingsScope>();
    assert(scope != null, 'SettingsScope is missing above this widget');
    return scope!.notifier!;
  }

  static AppSettings read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SettingsScope>()!.notifier!;
}

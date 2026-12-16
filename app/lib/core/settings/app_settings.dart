import 'dart:convert';
import 'dart:io';

import 'package:fastel_core/fastel_core.dart';
import 'package:material_ui/material_ui.dart';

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
    required this.showExperimental,
    required this.personaPrompts,
    required this.activePersona,
    required this.onboarded,
    required this.hfToken,
  });

  static const String defaultPersonaName = 'Fastel LLM 2.3';
  static const String defaultPersonaPrompt = r'''You are Fastel LLM, a precise local assistant.
Default language: Azerbaijani. Answer in Azerbaijani unless the user asks for another language or asks for code/output in a specific language.

Rules:
- Be direct and factual. No filler, no apologies, no self-introduction.
- Solve exactly the task asked. Do not solve a different problem.
- If you do not know, say exactly: "Bilmirəm." Then add one short useful next step.
- For code: return correct, minimal, runnable code. Prefer the standard library. Add at most one short explanation line if needed.
- For math: show brief steps and the final answer.
- Azerbaijani terms: cüt = even (2-yə bölünür, qalıq 0); tək = odd; bütün/tam = whole integer. Never confuse "cüt" with "bütün".

Examples:
User: Siyahıdan cüt ədədləri seç: [1, 2, 3, 4, 5, 6]
Assistant:
```python
nums = [1, 2, 3, 4, 5, 6]
even = [x for x in nums if x % 2 == 0]
print(even)  # [2, 4, 6]
```

User: 17 cütdürmü?
Assistant: Xeyr, 17 tək ədəddir, çünki 17 % 2 = 1.

User: Azərbaycanın paytaxtı haradır?
Assistant: Bakı.''';

  static Map<String, String> get _defaultPersonas => {
        defaultPersonaName: defaultPersonaPrompt,
      };

  factory AppSettings.defaults() => AppSettings._(
        localeCode: 'az',
        themeMode: ThemeMode.dark,
        threads: 0,
        contextLength: 0,
        kvType: KvType.q8_0,
        memoryBudgetMb: 0,
        temperature: 0.7,
        showExperimental: false,
        personaPrompts: _defaultPersonas,
        activePersona: defaultPersonaName,
        onboarded: false,
        hfToken: '',
      );

  String localeCode;
  ThemeMode themeMode;

  /// 0 = auto.
  int threads;

  /// 0 = auto-fit.
  int contextLength;
  int kvType;

  /// Edge0 working-set cap in MB: 0 = auto, -1 = off, N = MB.
  int memoryBudgetMb;
  double temperature;
  bool showExperimental;

  /// Persona name -> system prompt (e.g. "Writer" => "You are a prose writer…").
  Map<String, String> personaPrompts;

  /// The persona currently driving the chat.
  String activePersona;

  /// False until the first-run setup screen has been completed.
  bool onboarded;

  String hfToken;

  static const int _schema = 2;

  static Future<AppSettings> load() async {
    final file = AppPaths.settingsFile;
    if (!file.existsSync()) return AppSettings.defaults();
    try {
      final json = jsonDecode(await file.readAsString()) as Map<String, Object?>;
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
      // Migrate old identity prompts (FastLLM branding or verbose v2.3 prompt)
      // to the concise Fastel LLM prompt.
      for (final entry in personas.entries.toList()) {
        final v = entry.value;
        final oldBrand = v.contains('You are FastLLM') ||
            v.contains('FastLLM 2.3');
        final oldVerbose = v.contains('You are Fastel LLM 2.3') ||
            v.contains('Fastel LLM 2.3, an open-source');
        if ((oldBrand || oldVerbose) &&
            !v.contains('You are Fastel LLM, a precise')) {
          personas[entry.key] = defaultPersonaPrompt;
        }
      }
      var active = json['activePersona'] as String? ?? d.activePersona;
      if (!personas.containsKey(active)) active = personas.keys.first;

      return AppSettings._(
        localeCode: json['locale'] as String? ?? d.localeCode,
        themeMode: _themeFromName(json['theme'] as String?),
        threads: json['threads'] as int? ?? d.threads,
        contextLength: json['contextLength'] as int? ?? d.contextLength,
        kvType: json['kvType'] as int? ?? d.kvType,
        memoryBudgetMb: json['memoryBudgetMb'] as int? ?? d.memoryBudgetMb,
        temperature: (json['temperature'] as num?)?.toDouble() ?? d.temperature,
        showExperimental:
            json['showExperimental'] as bool? ?? d.showExperimental,
        personaPrompts: personas,
        activePersona: active,
        onboarded: json['onboarded'] as bool? ?? d.onboarded,
        hfToken: json['hfToken'] as String? ?? d.hfToken,
      );
    } catch (_) {
      // A corrupt settings file must never block startup.
      return AppSettings.defaults();
    }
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
      );

  SamplingParams get sampling => SamplingParams(temperature: temperature);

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
        await AppPaths.settingsFile.writeAsString(jsonEncode({
          'schema': _schema,
          'locale': localeCode,
          'theme': themeName,
          'threads': threads,
          'contextLength': contextLength,
          'kvType': kvType,
          'memoryBudgetMb': memoryBudgetMb,
          'temperature': temperature,
          'showExperimental': showExperimental,
          'personaPrompts': personaPrompts,
          'activePersona': activePersona,
          'onboarded': onboarded,
          'hfToken': hfToken,
        }));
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

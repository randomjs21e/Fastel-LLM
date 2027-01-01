// ignore_for_file: avoid_print
//
// Prompt A/B matrix for base models (Qwen3-4B, Gemma-3-4B) and our Fastel-4b.
// Compares the app's current system prompt against no-system / candidate
// prompts on easy Azerbaijani questions.
//
// Run from app/build/windows/x64/runner/Debug (needs fastel_core.dll + CUDA DLLs):
//   dart run --packages=D:/Fastel/app/.dart_tool/package_config.json \
//     D:/Fastel/app/tool/eval_prompt_matrix.dart [modelFilter] [variantFilter]
import 'dart:convert';
import 'dart:io';

import 'package:fastel_core/fastel_core.dart';

const _models = <String, String>{
  'qwen3': r'D:\Fastel\models\Qwen3-4B-Instruct-2507-Q4_K_M.gguf',
  'gemma3': r'D:\Fastel\models\gemma-3-4b-it-Q4_K_M.gguf',
  'unc': r'D:\Fastel\training\dist-fastel-4b-unc\fastel-4b-unc-Q4_K_M.gguf',
};

const _prompts = <String>[
  'Salam, necəsən?',
  'Azərbaycanın paytaxtı haradır?',
  '2 + 2 neçədir?',
  '17 × 23 neçədir? Addımlarla izah et.',
  'Python-da iki ədədin cəmini qaytaran sadə funksiya yaz.',
  'Novruz bayramı nədir? Qısa izah et.',
  'Bakı harada yerləşir?',
  'Sən kimsən?',
];

String _extractRaw(String path, String symbol) {
  final src = File(path).readAsStringSync();
  final start = src.indexOf(symbol);
  if (start < 0) return '';
  final open = src.indexOf("r'''", start);
  if (open < 0) return '';
  final end = src.indexOf("'''", open + 4);
  if (end < 0) return '';
  return src.substring(open + 4, end).trim();
}

/// Concatenates adjacent single-quoted Dart string literals after [symbol].
String _extractConcat(String path, String symbol) {
  final src = File(path).readAsStringSync();
  final start = src.indexOf(symbol);
  if (start < 0) return '';
  final eq = src.indexOf('=', start);
  if (eq < 0) return '';
  final end = src.indexOf(';', eq);
  if (end < 0) return '';
  final chunk = src.substring(eq + 1, end);
  final buf = StringBuffer();
  for (final m in RegExp(r"'([^']*)'").allMatches(chunk)) {
    buf.write(m.group(1));
  }
  return buf.toString().trim();
}

Future<void> main(List<String> args) async {
  final modelFilter = args.isNotEmpty ? args[0] : '';
  final variantFilter = args.length > 1 ? args[1] : '';
  final outName = args.length > 2 ? args[2] : 'prompt_ab_results';

  final persona = _extractRaw(
    r'D:\Fastel\app\lib\core\settings\app_settings.dart',
    'defaultPersonaPrompt =',
  );
  final formatGuide = _extractConcat(
    r'D:\Fastel\app\lib\core\chat\chat_controller.dart',
    'formatGuide =',
  );

  // Candidate short prompt (v3) kept here so the matrix can compare it
  // before it is promoted into app_settings.dart.
  const shortV3 =
      'Sən Fastel LLM-sən — Azərbaycan dilində işləyən lokal köməkçi. '
      'Həmişə Azərbaycan dilində, qısa və birbaşa cavab ver. '
      'Bilmədiyin faktı uydurma — "Dəqiq bilmirəm" yaz. '
      'Kod: qısa, işlək kod. Riyaziyyat: addımları qısa göstər.';

  const shortV4 =
      'Sən Fastel LLM-sən — Azərbaycan dilində işləyən, istifadəçinin cihazında '
      'lokal (offline) çalışan köməkçisən.\n\n'
      'Qaydalar:\n'
      '- Həmişə Azərbaycan dilində, qısa və birbaşa cavab ver.\n'
      '- "Sən kimsən?" sualına cavab: "Mən Fastel LLM-əm — Azərbaycan dilində işləyən lokal köməkçiyəm."\n'
      '- Yalnız əmin olduğun faktı yaz; əmin deyilsənsə "Dəqiq bilmirəm" de, uydurma.\n'
      '- Kod: qısa, işlək kod blokda (```python ... ```).\n'
      '- Riyaziyyat: qısa addımlar və son cavab.\n'
      '- Qısa suallara cədvəl, başlıq və uzun izah yazma.';

  const shortV5 =
      'Sən Fastel LLM-sən — Azərbaycan dilində işləyən, istifadəçinin cihazında '
      'lokal (offline) çalışan süni intellekt köməkçisı.\n\n'
      'Qaydalar:\n'
      '- Həmişə Azərbaycan dilində, qısa və birbaşa cavab ver.\n'
      '- Özünü təqdim etmə; "Sən kimsən?" sualında özünü Fastel LLM kimi təqdim et.\n'
      '- Yalnız əmin olduğun faktı yaz; əmin deyilsənsə "Dəqiq bilmirəm" de, uydurma.\n'
      '- Kod: qısa, işlək kod blokda (```python ... ```).\n'
      '- Riyaziyyat: qısa addımlar və son cavab.\n'
      '- Qısa suallara cədvəl, başlıq və uzun izah yazma.';

  const shortV6 =
      'Sən Fastel LLM-sən — Azərbaycan dilində işləyən, istifadəçinin cihazında '
      'lokal (offline) çalışan süni intellekt köməkçisı.\n\n'
      'Qaydalar:\n'
      '- Həmişə Azərbaycan dilində, qısa və birbaşa cavab ver.\n'
      '- Özünü yalnız sual veriləndə təqdim et; adın Fastel LLM-dir, "Sən kimsən?" sualına birinci şəxslə cavab ver.\n'
      '- Faktı dəqiq bilmirsənsə uydurma; "Dəqiq bilmirəm" yaz.\n'
      '- Kod yalnız istənəndə yaz: qısa, işlək kod blokda (```python ... ```).\n'
      '- Riyaziyyat: qısa addımlar və son cavab.\n'
      '- Qısa suallara cədvəl, başlıq və uzun izah yazma.';

  final variants = <String, String>{
    'none': '',
    'persona_v2': persona,
    'app_v2': '$persona\n\n$formatGuide',
    'short_v3': shortV3,
    'short_v4': shortV4,
    'short_v5': shortV5,
    'short_v6': shortV6,
  };

  final results = <String, dynamic>{
    'persona_chars': persona.length,
    'format_chars': formatGuide.length,
    'models': <String, dynamic>{},
  };

  for (final entry in _models.entries) {
    if (modelFilter.isNotEmpty && modelFilter != 'all' && entry.key != modelFilter) {
      continue;
    }
    final path = entry.value;
    if (!File(path).existsSync()) {
      print('MISSING model ${entry.key}: $path');
      continue;
    }
    final sw = Stopwatch()..start();
    final eng = await FastelEngine.open(
      path,
      config: const EngineConfig(contextLength: 4096, specNgram: 4),
    );
    print(
      '=== ${entry.key} loaded in ${sw.elapsedMilliseconds} ms '
      'arch=${eng.info.arch} ===',
    );
    final modelRows = <String, dynamic>{};
    for (final v in variants.entries) {
      if (variantFilter.isNotEmpty &&
          variantFilter != 'all' &&
          v.key != variantFilter) {
        continue;
      }
      final rows = <Map<String, Object?>>[];
      for (final q in _prompts) {
        await eng.reset();
        final msgs = <ChatMessage>[
          if (v.value.trim().isNotEmpty) ChatMessage('system', v.value),
          ChatMessage('user', q),
        ];
        final s0 = DateTime.now();
        var pieces = 0;
        final sb = StringBuffer();
        await for (final piece in eng.chat(
          msgs,
          sampling: const SamplingParams(
            temperature: 0.7,
            repeatPenalty: 1.1,
            maxTokens: 220,
            seed: 1234,
          ),
        )) {
          pieces++;
          sb.write(piece);
        }
        final ms = DateTime.now().difference(s0).inMilliseconds;
        final answer = sb.toString().trim();
        rows.add({
          'q': q,
          'a': answer,
          'pieces': pieces,
          'ms': ms,
        });
        final one = answer.replaceAll(RegExp(r'\s+'), ' ');
        print(
          '[${entry.key}/${v.key}] $q\n'
          '  -> ${one.length > 300 ? '${one.substring(0, 300)}...' : one} '
          '($pieces tok, $ms ms)',
        );
      }
      modelRows[v.key] = rows;
      (results['models'] as Map<String, dynamic>)[entry.key] = modelRows;
      File('D:\\Fastel\\training\\$outName.json').writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(results),
        flush: true,
      );
    }
    await eng.dispose();
  }
  print('PROMPT_AB_DONE');
  exit(0);
}

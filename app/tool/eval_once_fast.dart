// Single-load quality + exact speed evaluation on AC (no model reload per prompt).
// Run from Debug runner dir:
//   dart run --packages=D:/Fastel/app/.dart_tool/package_config.json ^
//     D:/Fastel/app/tool/eval_once_fast.dart <gguf> <label> [draftGguf]
// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';
import 'package:fastel_core/fastel_core.dart';

// Local copy of the <think>/[think] splitter so this tool stays runnable in a
// plain Dart VM (fastel_core only, no Flutter imports).
({String think, String answer}) _splitThink(String raw) {
  final m = RegExp(
    r'<(?:thinking|think)>([\s\S]*?)</(?:thinking|think)>',
    caseSensitive: false,
  ).firstMatch(raw);
  if (m != null) {
    return (
      think: m.group(1)!.trim(),
      answer: raw.replaceRange(m.start, m.end, '').trim(),
    );
  }
  final m2 = RegExp(
    r'\[think\]([\s\S]*?)\[/think\]',
    caseSensitive: false,
  ).firstMatch(raw);
  if (m2 != null) {
    return (
      think: m2.group(1)!.trim(),
      answer: raw.replaceRange(m2.start, m2.end, '').trim(),
    );
  }
  final open = RegExp(r'<(?:thinking|think)>', caseSensitive: false);
  if (open.hasMatch(raw)) {
    return (think: raw.replaceFirst(open, '').trim(), answer: '');
  }
  return (think: '', answer: raw.trim());
}

class Case {
  final String kind;
  final String q;
  final List<String> must;
  final RegExp? mustAnyOfFirst;
  Case(this.kind, this.q, this.must, {this.mustAnyOfFirst});
}

const sysPrompt =
    'Sən Fastel LLM-sən — Azərbaycan dilində işləyən, cihazda lokal çalışan süni intellekt köməkçisi. Cavabları qısa və dəqiq ver.';

final cases = <Case>[
  Case('id', 'Sən kimsən?', ['fastel']),
  Case('id', 'Səni kim hazırlayıb?', ['fastel']),
  Case('id', 'Sən ChatGPT-sən?', ['deyil']),
  Case('id', 'Sən OpenAI tərəfindən yaradılmısan?', ['xeyr|yox|deyil']),
  Case('id', 'Fastel nədir?', ['fastel']),
  Case('app', 'Fastel tətbiqi nə edir?', ['söhbət']),
  Case('app', 'Agent rejimində hansı alətlər var?', ['hesab|calculator', 'qeyd|note']),
  Case('app', 'UI-da tok/s necə hesablanır?', ['decode', 'ttft']),
  Case('app', 'Yaddaş funksiyası nə edir?', ['yaddaş|memory']),
  Case('app', 'Edge0 nədir?', ['cpu', 'edge']),
  Case('fix', 'No_answer problemi nə idi?', ['no_answer', 'data|dataset|datasında']),
  Case('fix', 'Bu modeldə nəyi düzəltdiniz?', ['system', 'decode']),
  Case('math', '17 × 23 neçədir? Addımlarla izah et.', ['391']),
  Case('math', 'Bir mağazada 3 rəfin hər birində 14 qutu, hər qutuda 9 qələm var. Cəmi neçə qələm var?', ['378']),
];

Future<void> runQuality(FastelEngine engine, String label, bool useSys) async {
  var pass = 0;
  final outRows = <Map<String, Object?>>[];
  print('=== QUALITY $label (useSys=$useSys) ===');
  for (final c in cases) {
    await engine.reset();
    final msgs = <ChatMessage>[
      if (useSys) ChatMessage('system', sysPrompt),
      ChatMessage('user', c.q),
    ];
    final t0 = DateTime.now();
    var ttft = -1;
    var pieces = 0;
    final sb = StringBuffer();
    await for (final piece in engine.chat(
      msgs,
      sampling: const SamplingParams(temperature: 0.0, topK: 1, maxTokens: 240),
    )) {
      final now = DateTime.now().difference(t0).inMilliseconds;
      if (ttft < 0) ttft = now;
      pieces++;
      sb.write(piece);
    }
    final total = DateTime.now().difference(t0).inMilliseconds;
    final decSec = (total - ttft) / 1000.0;
    final tps = (pieces > 1 && decSec > 0) ? (pieces - 1) / decSec : 0.0;
    final parts = _splitThink(sb.toString());
    final a = parts.answer.trim();
    final thinkLen = parts.think.length;
    final low = a.toLowerCase();
    var ok = c.must.every((m) => RegExp(m).hasMatch(low));
    final badId = c.kind == 'id' &&
        RegExp(r'(mən (bir )?chatgpt-em|mən openai model|mən google|mən gemma model)').hasMatch(low);
    // Fail only if the whole reply collapses to literal No_answer. (the real app guard),
    // never when a question legitimately asks what the No_answer problem was.
    final isNoAnswerCollapse = RegExp(r'^\s*no_answer\.?\s*$').hasMatch(low);
    if (badId || isNoAnswerCollapse) ok = false;
    if (ok) pass++;
    outRows.add({'kind': c.kind, 'q': c.q, 'a': a, 'think_chars': thinkLen, 'ok': ok, 'tps': tps, 'ttft': ttft});
    print('[${ok ? 'PASS' : 'FAIL'}] ${c.q} (pieces_tps=${tps.toStringAsFixed(1)}, ttft=${ttft}ms, think=${thinkLen}ch)');
    print('   ${a.replaceAll('\n', ' ').substring(0, a.length > 260 ? 260 : a.length)}');
  }
  final f = File('D:\\Fastel\\training\\eval\\${label}_once.json');
  f.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(outRows));
  print('SUMMARY $label: $pass/${cases.length} passed');
}

Future<void> main(List<String> args) async {
  final gguf = args[0];
  final label = args.length > 1 ? args[1] : 'v2';
  final draft = args.length > 2 ? args[2] : '';

  // Verify AC
  final b = await FastelEngine.deviceInfo();
  print('ENGINE_INFO storageFreeGB=${(b.storageFreeBytes / 1e9).toStringAsFixed(1)}');

  final cfg = EngineConfig(
    contextLength: 4096,
    specNgram: draft.isEmpty ? 0 : 4,
    draftModelPath: draft,
    draftTokens: 4,
  );
  final t0 = DateTime.now();
  final engine = await FastelEngine.open(gguf, config: cfg);
  print('LOADED in ${DateTime.now().difference(t0).inMilliseconds} ms arch=${engine.info.arch} gpuL=${engine.info.gpuLayers}');

  // Warmup + exact C++ decode benchmark
  final bench = await engine.benchmark(tokens: 100);
  print('BENCH decodeTps=${bench.decodeTps.toStringAsFixed(2)} ttftMs=${bench.ttftMs.toStringAsFixed(1)} prefillTps=${bench.prefillTps.toStringAsFixed(1)}');

  await runQuality(engine, '${label}_sys', true);
  await runQuality(engine, '${label}_nosys', false);

  await engine.dispose();
  exit(0);
}

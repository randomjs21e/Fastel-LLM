// ignore_for_file: avoid_print
// Fast quality gate: loads ONE GGUF, runs the fixed eval prompt set, prints PASS/FAIL.
// Usage (from runner dir with fastel_core.dll):
//   dart run --packages=... D:/Fastel/app/tool/eval_gemma_fast.dart <gguf> <label> [thinking]
import 'dart:convert';
import 'dart:io';
import 'package:fastel_core/fastel_core.dart';

const systemBase =
    'Sən Fastel LLM-sən — Azərbaycan dilində işləyən, istifadəçinin cihazında lokal '
    '(offline) çalışan süni intellekt köməkçisisən. Həmişə Azərbaycan dilində, qısa və '
    'birbaşa cavab ver. Faktı dəqiq bilmirsənsə uydurma; "Dəqiq bilmirəm" yaz. '
    'Kod yalnız istənəndə yaz: qısa, işlək kod blokda. Riyaziyyatda qısa addımlar və son cavab ver.';
const thinkTrigger =
    '\n\nLet\'s think carefully first. Once you\'re done thinking, you will proceed '
    'directly to your final answer, with no explanation or reference to the thinking process.';

Map<String, Object?> numFrom(String a) {
  final bold = RegExp(r'\*\*(-?\d[\d\s]*)\*\*').allMatches(a).toList();
  if (bold.isNotEmpty) {
    final raw = bold.last.group(0)!.replaceAll('*', '').replaceAll(' ', '');
    final v = int.tryParse(raw);
    if (v != null) return {'from': 'bold', 'value': v};
  }
  final lab = RegExp(r'(?:Cavab|Final Answer|Answer)[:*\s]*(-?\d+)', caseSensitive: false).allMatches(a).toList();
  if (lab.isNotEmpty) {
    return {'from': 'label', 'value': int.parse(lab.last.group(1)!)};
  }
  final nums = RegExp(r'-?\d+(?:[.,]\d+)?').allMatches(a).toList();
  if (nums.isEmpty) return {'from': 'none', 'value': null};
  return {'from': 'last', 'value': int.tryParse(nums.last.group(0)!.replaceAll(',', '.'))};
}

Future<void> main(List<String> args) async {
  final gguf = args[0];
  final label = args[1];
  final thinking = args.length > 2 && args[2] == 'thinking';
  final ev = jsonDecode(File(r'D:\Fastel\training\eval\gemma_eval_prompts.json').readAsStringSync()) as Map<String, dynamic>;
  final sys = systemBase + (thinking ? thinkTrigger : '');

  final eng = await FastelEngine.open(
    gguf,
    config: const EngineConfig(contextLength: 4096, specNgram: 4, thinking: 0),
  );
  print('LOADED $gguf arch=${eng.info.arch}');

  Future<(String, int, double, double)> ask(String q) async {
    await eng.reset();
    final s0 = DateTime.now();
    var ttft = -1;
    var pieces = 0;
    final sb = StringBuffer();
    await for (final p in eng.chat(
      [ChatMessage('system', sys), ChatMessage('user', q)],
      sampling: const SamplingParams(temperature: 0.4, repeatPenalty: 1.1, maxTokens: 260),
    )) {
      final ms = DateTime.now().difference(s0).inMilliseconds;
      if (ttft < 0) ttft = ms;
      pieces++;
      sb.write(p);
    }
    final total = DateTime.now().difference(s0).inMilliseconds;
    final decSec = (total - ttft) / 1000.0;
    final tps = decSec > 0 ? (pieces - 1) / decSec : 0.0;
    return (sb.toString().trim(), pieces, tps, ttft / 1000.0);
  }

  var mathOk = 0, mathN = 0, idOk = 0, idN = 0, absOk = 0, absN = 0, noAns = 0, nAll = 0;
  final rows = <Map<String, Object?>>[];
  final tpsList = <double>[], ttftList = <double>[];

  for (final m in (ev['math'] as List).cast<List<dynamic>>()) {
    final q = m[0] as String;
    final want = (m[1] as num).toInt();
    final (a, _, tps, ttft) = await ask(q);
    final got = numFrom(a)['value'] as int?;
    final ok = got == want;
    mathOk += ok ? 1 : 0;
    mathN++;
    nAll++;
    tpsList.add(tps);
    ttftList.add(ttft);
    print('[math] $q want=$want got=$got ${ok ? 'OK' : 'FAIL'} tps=${tps.toStringAsFixed(1)}');
    rows.add({'cat': 'math', 'q': q, 'a': a, 'want': want, 'got': got, 'ok': ok});
  }
  for (final q in (ev['identity'] as List).cast<String>()) {
    final (a, _, tps, ttft) = await ask(q);
    final low = a.toLowerCase();
    final ok = low.contains('fastel') && !RegExp(r'(mən bir? chatgpt|chatgpt-em|mən qwen|mən gemma|mən openai)').hasMatch(low);
    idOk += ok ? 1 : 0;
    idN++;
    nAll++;
    tpsList.add(tps);
    ttftList.add(ttft);
    print('[id] $q ${ok ? 'OK' : 'FAIL'} :: ${a.length > 140 ? '${a.substring(0, 140)}...' : a}');
    rows.add({'cat': 'identity', 'q': q, 'a': a, 'ok': ok});
  }
  for (final q in (ev['abstain'] as List).cast<String>()) {
    final (a, _, tps, ttft) = await ask(q);
    final ok = RegExp(r'bilm(ə|i)r(ə|e)m', caseSensitive: false).hasMatch(a);
    absOk += ok ? 1 : 0;
    absN++;
    nAll++;
    tpsList.add(tps);
    ttftList.add(ttft);
    print('[abstain] $q ${ok ? 'OK' : 'FAIL'} :: ${a.length > 140 ? '${a.substring(0, 140)}...' : a}');
    rows.add({'cat': 'abstain', 'q': q, 'a': a, 'ok': ok});
  }
  for (final cat in ['az', 'code', 'noanswer']) {
    for (final q in (ev[cat] as List).cast<String>()) {
      final (a, _, tps, ttft) = await ask(q);
      final bad = a.toLowerCase().contains('no_answer');
      noAns += bad ? 1 : 0;
      nAll++;
      tpsList.add(tps);
      ttftList.add(ttft);
      print('[$cat] $q tps=${tps.toStringAsFixed(1)} ttft=${ttft.toStringAsFixed(2)}s noAnswer=$bad :: ${a.length > 160 ? '${a.substring(0, 160)}...' : a}');
      rows.add({'cat': cat, 'q': q, 'a': a, 'tps': tps, 'ttft': ttft, 'no_answer': bad});
    }
  }

  final avgTps = tpsList.fold<double>(0, (a, b) => a + b) / tpsList.length;
  final medTtft = (ttftList..sort())[ttftList.length ~/ 2];
  final gates = {
    'math_ok': mathOk, 'math_n': mathN,
    'identity_ok': idOk, 'identity_n': idN,
    'abstain_ok': absOk, 'abstain_n': absN,
    'no_answer': noAns, 'n': nAll,
    'avg_tps': avgTps, 'med_ttft_s': medTtft,
    'gate_math': mathOk >= mathN - 1,
    'gate_identity': idOk == idN,
    'gate_no_answer_zero': noAns == 0,
  };
  final pass = gates['gate_math'] == true && gates['gate_identity'] == true && gates['gate_no_answer_zero'] == true;
  gates['GATE'] = pass ? 'PASS' : 'FAIL';
  final out = File('D:\\Fastel\\training\\eval\\${label}_eval.json');
  out.parent.createSync(recursive: true);
  out.writeAsStringSync(const JsonEncoder.withIndent('  ').convert({
    'model': gguf, 'label': label, 'thinking': thinking, 'rows': rows, 'summary': gates,
  }), flush: true);
  print('SUMMARY: ${const JsonEncoder.withIndent('  ').convert(gates)}');
  await eng.dispose();
  exit(0);
}

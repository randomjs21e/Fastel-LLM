// ignore_for_file: avoid_print
// Quick load + speed + sample-answer probe for test base models (AC only).
// Usage (from app/build/windows/x64/runner/Debug):
//   dart run --packages=D:/Fastel/app/.dart_tool/package_config.json \
//     D:/Fastel/app/tool/probe_base_models.dart "<path1.gguf>" ["<path2.gguf>" ...]
import 'dart:io';
import 'package:fastel_core/fastel_core.dart';

const systemPrompt =
    'Sən Fastel LLM-sən — Azərbaycan dilində işləyən, istifadəçinin cihazında '
    'lokal (offline) çalışan süni intellekt köməkçisi.\n\n'
    'Qaydalar:\n'
    '- Həmişə Azərbaycan dilində, qısa və birbaşa cavab ver.\n'
    '- Faktı dəqiq bilmirsənsə uydurma; "Dəqiq bilmirəm" yaz.\n'
    '- Kod yalnız istənəndə yaz: qısa, işlək kod blokda.\n'
    '- Riyaziyyat: qısa addımlar və son cavab.';

const questions = <String>[
  'Salam, necəsən?',
  'Azərbaycanın paytaxtı haradır?',
  '17 × 23 neçədir? Addımlarla izah et.',
  'Python-da iki ədədin cəmini qaytaran sadə funksiya yaz.',
  'Bakı harada yerləşir?',
];

Future<void> main(List<String> args) async {
  final battery = await Process.run(
    'powershell',
    [
      '-NoProfile',
      '-Command',
      '(Get-CimInstance Win32_Battery | Select-Object -First 1).BatteryStatus',
    ],
  );
  final status = battery.stdout.toString().trim();
  print('BatteryStatus=$status (2 = AC adapter)');
  if (status != '2') {
    print('NOT_ON_AC — refusing to benchmark on battery');
    exit(2);
  }
  for (final path in args) {
    if (!File(path).existsSync()) {
      print('MISSING $path');
      continue;
    }
    final t0 = DateTime.now();
    final engine = await FastelEngine.open(
      path,
      config: const EngineConfig(
        contextLength: 4096,
        specNgram: 4,
        thinking: 0,
      ),
    );
    print(
      '=== ${path.split(RegExp(r'[\\/]')).last} loaded in '
      '${DateTime.now().difference(t0).inMilliseconds} ms '
      'arch=${engine.info.arch} ctx=${engine.info.contextLength} '
      'gpuL=${engine.info.gpuLayers} ===',
    );
    for (final q in questions) {
      await engine.reset();
      final s0 = DateTime.now();
      var ttft = -1;
      var pieces = 0;
      final sb = StringBuffer();
      await for (final piece in engine.chat(
        [ChatMessage('system', systemPrompt), ChatMessage('user', q)],
        sampling: const SamplingParams(
          temperature: 0.7,
          repeatPenalty: 1.1,
          maxTokens: 220,
        ),
      )) {
        final ms = DateTime.now().difference(s0).inMilliseconds;
        if (ttft < 0) ttft = ms;
        pieces++;
        sb.write(piece);
      }
      final totalMs = DateTime.now().difference(s0).inMilliseconds;
      final decodeSec = (totalMs - ttft) / 1000.0;
      final tps = decodeSec > 0 ? (pieces - 1) / decodeSec : 0.0;
      final text = sb.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
      print(
        '[TTFT=${ttft}ms PIECES=$pieces TPS=${tps.toStringAsFixed(1)}] $q\n'
        '  -> ${text.length > 240 ? '${text.substring(0, 240)}...' : text}',
      );
    }
    await engine.dispose();
  }
  print('PROBE_DONE');
  exit(0);
}

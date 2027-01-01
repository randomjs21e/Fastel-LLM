// ignore_for_file: avoid_print
import 'dart:io';
import 'package:fastel_core/fastel_core.dart';

Future<(String, int)> chatOnce(FastelEngine e, List<ChatMessage> msgs) async {
  final t0 = DateTime.now();
  var ttft = -1;
  final sb = StringBuffer();
  await for (final p in e.chat(msgs, sampling: const SamplingParams(temperature: 0.0, topK: 1, maxTokens: 40))) {
    final now = DateTime.now().difference(t0).inMilliseconds;
    if (ttft < 0) ttft = now;
    sb.write(p);
  }
  return (sb.toString().trim(), ttft);
}

Future<void> main(List<String> args) async {
  final disabled = Platform.environment['FASTEL_DISABLE_KV_SNAP'] != null;
  final e = await FastelEngine.open(
    args[0],
    config: const EngineConfig(contextLength: 4096, specNgram: 0, reuseCache: true),
  );

  // ~900-token realistic history (25 repetitions ≈ ~1150 tokens total)
  final para = List.filled(25, 'Fastel layihəsi cihazda lokal süni intellekt üçün qurulub; söhbətlər şifrələnir və serverə göndərilmir.').join(' ');
  final aUser1 = '$para\n\nYuxarıdakı mətndə hansı layihədən bəhs olunur? Qısa yaz.';
  final r1 = await chatOnce(e, [ChatMessage('user', aUser1)]);
  print('A1 TTFT=${r1.$2}ms answer=${r1.$1}');

  await e.reset();
  await chatOnce(e, [ChatMessage('user', 'Başqa söhbət: 5+7 neçədir? Rəqəmi yaz.')]);
  await e.reset();
  final aBack = await chatOnce(e, [
    ChatMessage('user', aUser1),
    ChatMessage('assistant', r1.$1),
    ChatMessage('user', 'Yenidən: ilk mesajımda hansı layihənin adı var idi? Bir sözlə yaz.'),
  ]);
  print('MID switch-back snapshot=${!disabled} TTFT=${aBack.$2}ms answer="${aBack.$1}" hasFastel=${aBack.$1.toLowerCase().contains('fastel')}');
  await e.dispose();
  exit(0);
}

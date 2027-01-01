class ThinkingSplit {
  const ThinkingSplit({
    required this.thinking,
    required this.answer,
    required this.thinkingOpen,
  });

  final String thinking;
  final String answer;

  /// True while the stream is still inside an unclosed `<thinking>` / `<think>` tag.
  final bool thinkingOpen;
}

// Special tags (<think>, <thinking>) plus plain-text bracket tags ([think])
// used by our second own model so LoRA does not depend on rare special tokens.
final RegExp _openRe = RegExp(
  r'(?:<(?:thinking|think)>|\[(?:thinking|think)\])',
  caseSensitive: false,
);
final RegExp _closeRe = RegExp(
  r'(?:</(?:thinking|think)>|\[/(?:thinking|think)\])',
  caseSensitive: false,
);
final RegExp _closedBlockRe = RegExp(
  r'(?:<(?:thinking|think)>|\[(?:thinking|think)\])([\s\S]*?)(?:</(?:thinking|think)>|\[/(?:thinking|think)\])',
  caseSensitive: false,
);

ThinkingSplit splitThinking(String raw) {
  // gpt-oss "harmony" channels → fold analysis into a thinking block and keep
  // the final channel as the answer; strip remaining <|...|> control tokens.
  var source = raw;
  if (raw.contains('<|channel|>') || raw.contains('<|message|>')) {
    source = raw
        .replaceAll(RegExp(r'<\|start\|>assistant\s*'), '')
        .replaceAll('<|channel|>analysis<|message|>', '[think]\n')
        .replaceAll('<|channel|>final<|message|>', '\n[/think]\n')
        .replaceAll(RegExp(r'<\|(?:end|return|start|message)\|>'), '')
        .replaceAll('<|channel|>', '');
  }
  final parts = <String>[];
  var rest = source.replaceAllMapped(_closedBlockRe, (m) {
    final inner = (m.group(1) ?? '').trim();
    if (inner.isNotEmpty) parts.add(inner);
    return '\n';
  });

  var open = false;
  final opens = _openRe.allMatches(rest).toList();
  if (opens.isNotEmpty) {
    final last = opens.last;
    final inner = rest.substring(last.end).trim();
    if (inner.isNotEmpty) parts.add(inner);
    rest = rest.substring(0, last.start);
    open = true;
    // If there was a stray closing tag earlier in the prefix, fold that prefix in too.
    final strayClose = _closeRe.firstMatch(rest);
    if (strayClose != null) {
      final pre = rest.substring(0, strayClose.start).trim();
      if (pre.isNotEmpty) parts.insert(0, pre);
      rest = rest.substring(strayClose.end);
      open = false;
    }
  } else {
    final close = _closeRe.firstMatch(rest);
    if (close != null) {
      // Some chat templates pre-open the thinking block, leaving only </thinking>.
      final pre = rest.substring(0, close.start).trim();
      if (pre.isNotEmpty) parts.add(pre);
      rest = rest.substring(close.end);
    }
  }

  rest = rest.replaceAll(_closeRe, '').replaceAll(_openRe, '');
  return ThinkingSplit(
    thinking: parts.join('\n\n').trim(),
    answer: rest.trim(),
    thinkingOpen: open,
  );
}

/// Clean answer text without reasoning blocks (used for history and tool parsing).
String stripThinking(String raw) {
  final s = splitThinking(raw);
  return s.answer.isEmpty ? s.thinking : s.answer;
}

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform/app_paths.dart';
import '../../core/theme/fastel_theme.dart';
import '../../core/theme/palette.dart';
import 'app_toast.dart';
import 'chart_card.dart';

/// Lightweight, dependency-free Markdown renderer tuned for LLM chat output:
/// fenced code blocks (copy / save / open HTML), tables, headings, lists,
/// quotes and inline bold / italic / code.
class MarkdownText extends StatelessWidget {
  const MarkdownText({
    super.key,
    required this.text,
    this.baseStyle,
  });

  final String text;
  final TextStyle? baseStyle;

  @override
  Widget build(BuildContext context) {
    final style = baseStyle ?? Theme.of(context).textTheme.bodyMedium!;
    final blocks = _parseBlocks(text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < blocks.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          blocks[i].build(context, style),
        ],
      ],
    );
  }

  List<_Block> _parseBlocks(String src) {
    final lines = src.replaceAll('\r\n', '\n').split('\n');
    final blocks = <_Block>[];
    var i = 0;
    while (i < lines.length) {
      final line = lines[i];
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        i++;
        continue;
      }
      if (trimmed.startsWith('```')) {
        final lang = trimmed.substring(3).trim();
        final buf = StringBuffer();
        i++;
        while (i < lines.length && !lines[i].trim().startsWith('```')) {
          buf.writeln(lines[i]);
          i++;
        }
        if (i < lines.length) i++; // skip closing fence
        final code = buf.toString().trimRight();
        final fl = lang.toLowerCase();
        if (fl == 'chart' || fl == 'graph' || fl == 'qrafik' || fl == 'diaqram') {
          blocks.add(_WidgetBlock(ChartCard(code, fallback: _CodeBlock('json', code))));
        } else {
          blocks.add(_WidgetBlock(_CodeBlock(lang, code)));
        }
        continue;
      }
      // Pipe table: header row + separator row of ---
      if (trimmed.contains('|') &&
          i + 1 < lines.length &&
          RegExp(r'^\|?[\s:|-]+\|?$').hasMatch(lines[i + 1].trim()) &&
          lines[i + 1].contains('-')) {
        final rows = <List<String>>[_splitRow(trimmed)];
        i += 2;
        while (i < lines.length && lines[i].trim().startsWith('|')) {
          rows.add(_splitRow(lines[i].trim()));
          i++;
        }
        blocks.add(_TableBlock(rows));
        continue;
      }
      final heading = RegExp(r'^(#{1,4})\s+(.+)$').firstMatch(trimmed);
      if (heading != null) {
        blocks.add(_HeadingBlock(
          heading.group(2)!,
          5 - heading.group(1)!.length,
        ));
        i++;
        continue;
      }
      if (RegExp(r'^(-{3,}|\*{3,}|_{3,})$').hasMatch(trimmed)) {
        blocks.add(const _HrBlock());
        i++;
        continue;
      }
      if (trimmed.startsWith('>')) {
        final buf = StringBuffer();
        while (i < lines.length && lines[i].trim().startsWith('>')) {
          buf.writeln(lines[i].trim().replaceFirst(RegExp(r'^>\s?'), ''));
          i++;
        }
        blocks.add(_QuoteBlock(buf.toString().trim()));
        continue;
      }
      final bullet = RegExp(r'^([-*•]|\d+[.)])\s+(.+)$');
      if (bullet.hasMatch(trimmed)) {
        final items = <(String, String)>[];
        while (i < lines.length) {
          final m = bullet.firstMatch(lines[i].trim());
          if (m == null) break;
          items.add((m.group(1)!, m.group(2)!));
          i++;
        }
        blocks.add(_ListBlock(items));
        continue;
      }
      final buf = StringBuffer(trimmed);
      i++;
      while (i < lines.length) {
        final next = lines[i].trim();
        if (next.isEmpty ||
            next.startsWith('```') ||
            next.startsWith('#') ||
            next.startsWith('>') ||
            next.startsWith('|') ||
            bullet.hasMatch(next)) {
          break;
        }
        buf.write(' $next');
        i++;
      }
      blocks.add(_ParaBlock(buf.toString()));
    }
    return blocks;
  }

  static List<String> _splitRow(String line) {
    var s = line.trim();
    if (s.startsWith('|')) s = s.substring(1);
    if (s.endsWith('|')) s = s.substring(0, s.length - 1);
    return s.split('|').map((e) => e.trim()).toList();
  }
}

abstract class _Block {
  const _Block();
  Widget build(BuildContext context, TextStyle style);
}

class _WidgetBlock extends _Block {
  const _WidgetBlock(this.widget);
  final Widget widget;

  @override
  Widget build(BuildContext context, TextStyle style) => widget;
}

class _ParaBlock extends _Block {
  const _ParaBlock(this.text);
  final String text;

  @override
  Widget build(BuildContext context, TextStyle style) =>
      SelectableText.rich(TextSpan(style: style, children: _inlineSpans(context, text, style)));
}

class _HeadingBlock extends _Block {
  const _HeadingBlock(this.text, this.level);
  final String text;
  final int level;

  @override
  Widget build(BuildContext context, TextStyle style) {
    final size = switch (level) {
      4 => 20.0,
      3 => 17.5,
      2 => 16.0,
      _ => 15.0,
    };
    final s = style.copyWith(fontSize: size, fontWeight: FontWeight.w800, height: 1.3);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: SelectableText.rich(TextSpan(style: s, children: _inlineSpans(context, text, s))),
    );
  }
}

class _HrBlock extends _Block {
  const _HrBlock();
  @override
  Widget build(BuildContext context, TextStyle style) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Divider(color: context.line, height: 1),
      );
}

class _QuoteBlock extends _Block {
  const _QuoteBlock(this.text);
  final String text;
  @override
  Widget build(BuildContext context, TextStyle style) {
    final s = style.copyWith(color: context.sub, fontStyle: FontStyle.italic);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: context.accentInk, width: 3)),
        color: context.fill.withValues(alpha: 0.5),
      ),
      child: Text(text, style: s),
    );
  }
}

class _ListBlock extends _Block {
  const _ListBlock(this.items);
  final List<(String, String)> items;
  @override
  Widget build(BuildContext context, TextStyle style) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 4, left: 4, right: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: item.$1.length > 2 ? 26 : 18,
                  child: Text(
                    RegExp(r'^\d').hasMatch(item.$1) ? item.$1 : '•',
                    style: style.copyWith(color: context.accentInk, fontWeight: FontWeight.w700),
                  ),
                ),
                Expanded(
                  child: Text.rich(
                    TextSpan(style: style, children: _inlineSpans(context, item.$2, style)),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _TableBlock extends _Block {
  const _TableBlock(this.rows);
  final List<List<String>> rows;

  String _csv() {
    String esc(String s) {
      final clean = s.replaceAll(RegExp(r'\*\*|`'), '');
      return s.contains(',') || s.contains('"') || s.contains('\n')
          ? '"${clean.replaceAll('"', '""')}"'
          : clean;
    }
    return rows.map((r) => r.map(esc).join(',')).join('\n');
  }

  @override
  Widget build(BuildContext context, TextStyle style) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final cols = rows.map((r) => r.length).reduce((a, b) => a > b ? a : b);
    final fontSize = style.fontSize != null ? style.fontSize! - 1.0 : 12.5;

    bool isNumCol(int c) {
      var found = false;
      for (var r = 1; r < rows.length; r++) {
        final v = c < rows[r].length ? rows[r][c].trim() : '';
        if (v.isEmpty || v == '—' || v == '-') continue;
        final cleaned = v.replaceAll(RegExp(r'[%\s]'), '').replaceAll(',', '.');
        if (num.tryParse(cleaned) == null) return false;
        found = true;
      }
      return found;
    }

    final numCols = {for (var c = 0; c < cols; c++) if (isNumCol(c)) c};
    final headerColor = context.isDark ? const Color(0xFF2A2A28) : const Color(0xFFF0EFEA);
    final altColor = context.isDark ? const Color(0xFF1D1D1C) : const Color(0xFFF8F8F5);
    final innerBorder = BorderSide(color: context.line.withValues(alpha: 0.6), width: 0.6);

    return LayoutBuilder(
      builder: (context, constraints) => Container(
        margin: const EdgeInsets.symmetric(vertical: 2),
        decoration: BoxDecoration(
          border: Border.all(color: context.line),
          borderRadius: BorderRadius.circular(11),
          color: context.isDark ? const Color(0xFF181817) : Colors.white,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(11, 4, 4, 4),
              color: context.fill.withValues(alpha: 0.45),
              child: Row(
                children: [
                  Icon(Icons.table_rows_outlined, size: 13, color: context.sub),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${rows.length - 1} sətir · $cols sütun',
                      style: TextStyle(fontSize: 10.5, color: context.sub),
                    ),
                  ),
                  InkWell(
                    onTap: () async {
                      await Clipboard.setData(ClipboardData(text: _csv()));
                      if (context.mounted) {
                        showAppToast(context, 'Cədvəl CSV kimi kopyalandı');
                      }
                    },
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.content_copy_rounded, size: 12, color: context.accentInk),
                          const SizedBox(width: 4),
                          Text('CSV kopyala', style: TextStyle(fontSize: 11, color: context.accentInk)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: constraints.maxWidth),
                child: Table(
                  defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                  border: TableBorder(
                    horizontalInside: innerBorder,
                    verticalInside: innerBorder,
                    top: innerBorder,
                  ),
                  columnWidths: {
                    for (var c = 0; c < cols; c++)
                      c: const IntrinsicColumnWidth(),
                  },
                  children: [
                    for (var r = 0; r < rows.length; r++)
                      TableRow(
                        decoration: BoxDecoration(
                          color: r == 0 ? headerColor : (r.isEven ? altColor : null),
                        ),
                        children: [
                          for (var c = 0; c < cols; c++)
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                              child: Text.rich(
                                TextSpan(
                                  style: r == 0
                                      ? style.copyWith(
                                          fontSize: fontSize,
                                          fontWeight: FontWeight.w700,
                                          color: context.fg,
                                        )
                                      : numCols.contains(c)
                                          ? FastelText.mono.copyWith(fontSize: fontSize - 0.5, color: context.fg)
                                          : style.copyWith(fontSize: fontSize, color: context.fg),
                                  children: _inlineSpans(
                                    context,
                                    c < rows[r].length ? rows[r][c] : '',
                                    r == 0
                                        ? style.copyWith(fontSize: fontSize, fontWeight: FontWeight.w700, color: context.fg)
                                        : numCols.contains(c)
                                            ? FastelText.mono.copyWith(fontSize: fontSize - 0.5, color: context.fg)
                                            : style.copyWith(fontSize: fontSize, color: context.fg),
                                  ),
                                ),
                                textAlign: r > 0 && numCols.contains(c) ? TextAlign.right : TextAlign.left,
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CodeBlock extends StatelessWidget {
  const _CodeBlock(this.lang, this.code);
  final String lang;
  final String code;

  String get _ext {
    final l = lang.toLowerCase();
    if (l.contains('html')) return 'html';
    if (l.contains('py')) return 'py';
    if (l.contains('dart')) return 'dart';
    if (l.contains('js')) return 'js';
    if (l.contains('json')) return 'json';
    if (l.contains('md')) return 'md';
    return 'txt';
  }

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (context.mounted) {
      showAppToast(context, 'Kod kopyalandı');
    }
  }

  Future<void> _saveAndOpen(BuildContext context, {required bool open}) async {
    final name = 'fastel_${DateTime.now().millisecondsSinceEpoch}.$_ext';
    final file = await AppPaths.saveSandboxText(name, code);
    if (!context.mounted) return;
    if (open && (Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
      await AppPaths.openInSystem(file.path);
    } else {
      showAppToast(context, 'Saxlanıldı: ${file.path}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isHtml = lang.toLowerCase().contains('html');
    final canOpen = Platform.isWindows || Platform.isMacOS || Platform.isLinux;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      decoration: BoxDecoration(
        color: context.isDark ? const Color(0xFF141414) : const Color(0xFFF7F7F5),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: context.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 6, 4),
            child: Row(
              children: [
                Text(
                  lang.isEmpty ? 'code' : lang,
                  style: TextStyle(fontSize: 11, color: context.sub, fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                if (isHtml && canOpen)
                  TextButton.icon(
                    onPressed: () => _saveAndOpen(context, open: true),
                    icon: const Icon(Icons.open_in_browser_rounded, size: 14),
                    label: const Text('Brauzerdə aç', style: TextStyle(fontSize: 11.5)),
                    style: TextButton.styleFrom(minimumSize: Size.zero, padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4)),
                  ),
                TextButton.icon(
                  onPressed: () => _saveAndOpen(context, open: false),
                  icon: const Icon(Icons.save_alt_rounded, size: 14),
                  label: const Text('Saxla', style: TextStyle(fontSize: 11.5)),
                  style: TextButton.styleFrom(minimumSize: Size.zero, padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4)),
                ),
                IconButton(
                  tooltip: 'Kopyala',
                  onPressed: () => _copy(context),
                  icon: const Icon(Icons.content_copy_rounded, size: 14),
                  iconSize: 14,
                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                  padding: EdgeInsets.zero,
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
            child: SelectableText(
              code,
              style: FastelText.mono.copyWith(fontSize: 12.5, height: 1.5, color: context.fg),
            ),
          ),
        ],
      ),
    );
  }
}

List<InlineSpan> _inlineSpans(BuildContext context, String text, TextStyle base) {
  final spans = <InlineSpan>[];
  final pattern = RegExp(r'(\*\*[^*]+\*\*|`[^`]+`|\*[^*\s][^*]*\*)');
  var last = 0;
  for (final m in pattern.allMatches(text)) {
    if (m.start > last) spans.add(TextSpan(text: text.substring(last, m.start)));
    final token = m.group(0)!;
    if (token.startsWith('**')) {
      spans.add(TextSpan(
        text: token.substring(2, token.length - 2),
        style: base.copyWith(fontWeight: FontWeight.w700),
      ));
    } else if (token.startsWith('`')) {
      spans.add(TextSpan(
        text: token.substring(1, token.length - 1),
        style: FastelText.mono.copyWith(
          fontSize: (base.fontSize ?? 13.5) - 1,
          color: context.accentInk,
          backgroundColor: context.fill,
        ),
      ));
    } else {
      spans.add(TextSpan(
        text: token.substring(1, token.length - 1),
        style: base.copyWith(fontStyle: FontStyle.italic),
      ));
    }
    last = m.end;
  }
  if (last < text.length) spans.add(TextSpan(text: text.substring(last)));
  return spans;
}

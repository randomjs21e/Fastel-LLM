import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/fastel_theme.dart';
import '../../core/theme/palette.dart';
import 'app_toast.dart';

class ChartCard extends StatefulWidget {
  const ChartCard(this.code, {super.key, this.fallback});

  final String code;
  final Widget? fallback;

  @override
  State<ChartCard> createState() => _ChartCardState();
}

class _ChartCardState extends State<ChartCard> {
  bool _showTable = false;

  List<Color> _colors(BuildContext context) => [
        context.isDark ? const Color(0xFFE0B341) : const Color(0xFFD29A17),
        const Color(0xFF10A37F),
        const Color(0xFF4F8FF7),
        const Color(0xFFEF4444),
        const Color(0xFFA855F7),
        const Color(0xFFEC4899),
      ];

  @override
  Widget build(BuildContext context) {
    final spec = _ChartSpec.tryParse(widget.code);
    if (spec == null) {
      return widget.fallback ??
          Padding(
            padding: const EdgeInsets.all(10),
            child: Text(widget.code, style: FastelText.mono.copyWith(fontSize: 12)),
          );
    }

    final colors = _colors(context);
    final icon = switch (spec.type) {
      'pie' => Icons.pie_chart_outline_rounded,
      'line' || 'area' => Icons.show_chart_rounded,
      _ => Icons.bar_chart_rounded,
    };

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      decoration: BoxDecoration(
        color: context.isDark ? const Color(0xFF161616) : const Color(0xFFFAFAF8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 6, 4),
            child: Row(
              children: [
                Icon(icon, size: 16, color: context.accentInk),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    spec.title.isEmpty ? 'Qrafik' : spec.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: context.fg,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _showTable = !_showTable),
                  style: TextButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  ),
                  child: Text(
                    _showTable ? 'Qrafik' : 'Cədvəl',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
                IconButton(
                  tooltip: 'JSON kopyala',
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: widget.code));
                    if (context.mounted) {
                      showAppToast(context, 'Qrafik JSON-u kopyalandı');
                    }
                  },
                  icon: const Icon(Icons.content_copy_rounded, size: 14),
                  iconSize: 14,
                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                  padding: EdgeInsets.zero,
                ),
              ],
            ),
          ),
          if (_showTable)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: _buildDataTable(context, spec),
            )
          else ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
              child: SizedBox(
                height: spec.type == 'pie' ? 196 : 218,
                child: LayoutBuilder(
                  builder: (context, bc) => CustomPaint(
                    size: Size(bc.maxWidth, spec.type == 'pie' ? 196 : 218),
                    painter: _ChartPainter(
                      spec: spec,
                      colors: colors,
                      gridColor: context.line.withValues(alpha: 0.65),
                      labelColor: context.sub,
                      surfaceColor: context.isDark
                          ? const Color(0xFF161616)
                          : const Color(0xFFFAFAF8),
                    ),
                  ),
                ),
              ),
            ),
            if (spec.type == 'pie' || spec.series.length > 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 5,
                  children: [
                    if (spec.type == 'pie')
                      for (var i = 0; i < spec.labels.length; i++)
                        _LegendDot(
                          color: colors[i % colors.length],
                          label:
                              '${spec.labels[i]} (${_fmtValue(spec.series.first.values[i])})',
                        )
                    else
                      for (var i = 0; i < spec.series.length; i++)
                        _LegendDot(
                          color: colors[i % colors.length],
                          label: spec.series[i].name,
                        ),
                  ],
                ),
              )
            else
              const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }

  Widget _buildDataTable(BuildContext context, _ChartSpec spec) {
    final headers = ['', for (final s in spec.series) s.name.isEmpty ? 'Dəyər' : s.name];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Table(
        border: TableBorder(
          horizontalInside: BorderSide(color: context.line, width: 0.6),
          verticalInside: BorderSide(color: context.line, width: 0.6),
          top: BorderSide(color: context.line, width: 0.6),
          bottom: BorderSide(color: context.line, width: 0.6),
        ),
        children: [
          TableRow(
            decoration: BoxDecoration(color: context.fill),
            children: [
              for (final h in headers)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  child: Text(
                    h.isEmpty ? 'Etiket' : h,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: context.fg,
                    ),
                  ),
                ),
            ],
          ),
          for (var r = 0; r < spec.labels.length; r++)
            TableRow(
              children: [
                for (var c = 0; c <= spec.series.length; c++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: Text(
                      c == 0
                          ? spec.labels[r]
                          : r < spec.series[c - 1].values.length
                              ? _fmtValue(spec.series[c - 1].values[r])
                              : '—',
                      style: FastelText.mono.copyWith(fontSize: 11.5, color: context.fg),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(label, style: TextStyle(fontSize: 11, color: context.sub)),
      ],
    );
  }
}

String _fmtValue(double v) {
  if (v == v.roundToDouble() && v.abs() < 1e15) return v.toStringAsFixed(0);
  return v.toStringAsFixed(v.abs() >= 10 ? 1 : 2);
}

String _fmtAxis(double v) {
  final a = v.abs();
  if (a >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}M';
  if (a >= 10000) return '${(v / 1000).toStringAsFixed(1)}K';
  return _fmtValue(v);
}

class _ChartSeries {
  const _ChartSeries(this.name, this.values);
  final String name;
  final List<double> values;
}

class _ChartSpec {
  const _ChartSpec({
    required this.type,
    required this.title,
    required this.labels,
    required this.series,
  });

  final String type; // 'bar' | 'line' | 'area' | 'pie'
  final String title;
  final List<String> labels;
  final List<_ChartSeries> series;

  static _ChartSpec? tryParse(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final m = decoded.cast<String, dynamic>();
      final t = (m['type'] ?? m['chartType'] ?? 'bar').toString().toLowerCase();
      final type = t.contains('pie') || t.contains('daire') || t.contains('dairə')
          ? 'pie'
          : t.contains('area') || t.contains('alan')
              ? 'area'
              : t.contains('line') || t.contains('xett') || t.contains('xətt')
                  ? 'line'
                  : 'bar';
      final title = (m['title'] ?? '').toString();

      List<String> labels = [];
      for (final key in ['labels', 'categories', 'x']) {
        if (m[key] is List) {
          labels = (m[key] as List).map((e) => e.toString()).toList();
          break;
        }
      }

      final series = <_ChartSeries>[];
      List<double>? nums(dynamic list) {
        if (list is! List) return null;
        final out = <double>[];
        for (final e in list) {
          final v = e is num
              ? e.toDouble()
              : num.tryParse(e.toString().trim())?.toDouble();
          if (v == null || !v.isFinite) return null;
          out.add(v);
        }
        return out;
      }

      if (m['series'] is List) {
        var idx = 0;
        for (final s in m['series'] as List) {
          if (s is Map) {
            final vals = nums(s['values'] ?? s['data'] ?? s['y']);
            if (vals != null && vals.isNotEmpty) {
              series.add(_ChartSeries(
                s['name']?.toString() ?? 'Seriya ${++idx}',
                vals,
              ));
            }
          }
        }
      }
      if (series.isEmpty) {
        final v = nums(m['values'] ?? m['y']);
        if (v != null && v.isNotEmpty) {
          series.add(_ChartSeries(m['label']?.toString() ?? '', v));
        }
      }
      if (series.isEmpty && m['data'] is List) {
        final data = m['data'] as List;
        if (data.isNotEmpty && data.first is Map) {
          final labelsFromData = <String>[];
          final vals = <double>[];
          for (final item in data) {
            final im = (item as Map).cast<String, dynamic>();
            final v = im['value'] ?? im['y'];
            final dv = v is num ? v.toDouble() : num.tryParse(v.toString())?.toDouble();
            if (dv == null) {
              vals.clear();
              break;
            }
            vals.add(dv);
            labelsFromData.add((im['label'] ?? im['name'] ?? im['x'] ?? '').toString());
          }
          if (vals.isNotEmpty) {
            series.add(_ChartSeries('', vals));
            if (labels.isEmpty) labels = labelsFromData;
          }
        } else {
          final v = nums(data);
          if (v != null && v.isNotEmpty) series.add(_ChartSeries('', v));
        }
      }
      if (series.isEmpty) return null;

      if (type == 'pie') {
        series.removeRange(1, series.length);
        final nonNeg = series.first.values.map((v) => math.max(0.0, v)).toList();
        if (nonNeg.fold<double>(0, (a, b) => a + b) <= 0) return null;
        series[0] = _ChartSeries(series.first.name, nonNeg);
      }

      var count = labels.length;
      for (final s in series) {
        if (s.values.length > count) count = s.values.length;
      }
      if (count == 0) return null;
      final padded = List<String>.from(labels);
      while (padded.length < count) {
        padded.add('${padded.length + 1}');
      }
      return _ChartSpec(type: type, title: title, labels: padded, series: series);
    } catch (_) {
      return null;
    }
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.spec,
    required this.colors,
    required this.gridColor,
    required this.labelColor,
    required this.surfaceColor,
  });

  final _ChartSpec spec;
  final List<Color> colors;
  final Color gridColor;
  final Color labelColor;
  final Color surfaceColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (spec.type == 'pie') {
      _paintPie(canvas, size);
    } else if (spec.type == 'line' || spec.type == 'area') {
      _paintCartesian(canvas, size, isLine: true);
    } else {
      _paintCartesian(canvas, size, isLine: false);
    }
  }

  void _paintPie(Canvas canvas, Size size) {
    final values = spec.series.first.values;
    final total = values.fold<double>(0, (a, b) => a + b);
    final cx = size.width / 2;
    final cy = size.height / 2;
    final outer = math.min(size.width * 0.34, size.height * 0.46);
    final inner = outer * 0.58;
    final center = Offset(cx, cy);

    var angle = -math.pi / 2;
    final linePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = surfaceColor;

    for (var i = 0; i < values.length; i++) {
      final sweep = (values[i] / total) * 2 * math.pi;
      if (sweep <= 0) continue;
      final path = Path()
        ..moveTo(
          cx + outer * math.cos(angle),
          cy + outer * math.sin(angle),
        )
        ..arcTo(
          Rect.fromCircle(center: center, radius: outer),
          angle,
          sweep,
          false,
        )
        ..lineTo(
          cx + inner * math.cos(angle + sweep),
          cy + inner * math.sin(angle + sweep),
        )
        ..arcTo(
          Rect.fromCircle(center: center, radius: inner),
          angle + sweep,
          -sweep,
          false,
        )
        ..close();
      canvas.drawPath(path, Paint()..color = colors[i % colors.length]);
      canvas.drawPath(path, linePaint);

      if (sweep >= 0.4) {
        final mid = angle + sweep / 2;
        final r = (outer + inner) / 2;
        _drawText(
          canvas,
          Offset(cx + r * math.cos(mid), cy + r * math.sin(mid)),
          '${(values[i] / total * 100).toStringAsFixed(0)}%',
          const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
          maxW: 48,
        );
      }
      angle += sweep;
    }

    _drawText(
      canvas,
      Offset(cx, cy - 7),
      _fmtAxis(total),
      TextStyle(color: labelColor, fontSize: 16, fontWeight: FontWeight.w800),
      maxW: inner * 1.6,
    );
  }

  void _paintCartesian(Canvas canvas, Size size, {required bool isLine}) {
    final left = 44.0;
    final right = size.width - 10;
    final top = 12.0;
    final bottom = size.height - 26;
    final plotW = math.max(20, right - left);
    final plotH = math.max(20, bottom - top);

    var minV = 0.0;
    var maxV = 0.0;
    for (final s in spec.series) {
      for (final v in s.values) {
        if (v < minV) minV = v;
        if (v > maxV) maxV = v;
      }
    }
    if (!isLine) {
      minV = math.min(0, minV);
      maxV = math.max(0, maxV);
    }
    var range = maxV - minV;
    if (range <= 0) {
      range = math.max(1, maxV.abs());
      maxV = minV + range;
    }
    final step = _niceStep(range / 4);
    final niceMin = (minV / step).floorToDouble() * step;
    final niceMax = math.max(niceMin + step, (maxV / step).ceilToDouble() * step);
    double yOf(double v) => bottom - ((v - niceMin) / (niceMax - niceMin)) * plotH;

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var g = 0; g <= 4; g++) {
      final v = niceMin + step * g;
      final y = yOf(v);
      canvas.drawLine(Offset(left, y), Offset(right, y), gridPaint);
      _drawText(
        canvas,
        Offset(left - 6, y),
        _fmtAxis(v),
        TextStyle(color: labelColor, fontSize: 9.5),
        maxW: 38,
        align: TextAlign.right,
        centerVertically: true,
      );
    }

    final n = spec.labels.length;
    final zeroY = yOf(0).clamp(top, bottom);

    if (isLine) {
      for (var s = 0; s < spec.series.length; s++) {
        final vals = spec.series[s].values;
        final color = colors[s % colors.length];
        final pts = <Offset>[
          for (var i = 0; i < vals.length && i < n; i++)
            Offset(left + (n == 1 ? plotW / 2 : plotW * i / (n - 1)), yOf(vals[i]).clamp(top, bottom)),
        ];
        if (pts.isEmpty) continue;
        final path = Path()..moveTo(pts.first.dx, pts.first.dy);
        for (final p in pts.skip(1)) {
          path.lineTo(p.dx, p.dy);
        }
        if (spec.type == 'area' || s == 0) {
          final area = Path.from(path)
            ..lineTo(pts.last.dx, bottom)
            ..lineTo(pts.first.dx, bottom)
            ..close();
          canvas.drawPath(
            area,
            Paint()
              ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  color.withValues(alpha: spec.type == 'area' ? 0.28 : 0.12),
                  color.withValues(alpha: 0.02),
                ],
              ).createShader(Rect.fromLTRB(left, top, right, bottom)),
          );
        }
        canvas.drawPath(
          path,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
        for (final p in pts) {
          canvas.drawCircle(p, 3.2, Paint()..color = color);
          canvas.drawCircle(p, 1.5, Paint()..color = surfaceColor);
        }
      }
    } else {
      final groupW = plotW / n;
      final barGroupW = math.min(groupW * 0.66, 68.0);
      final barW = barGroupW / spec.series.length;
      for (var i = 0; i < n; i++) {
        for (var s = 0; s < spec.series.length; s++) {
          final vals = spec.series[s].values;
          if (i >= vals.length) continue;
          final v = vals[i];
          final x0 = left + i * groupW + (groupW - barGroupW) / 2 + s * barW;
          final yv = yOf(v).clamp(top, bottom);
          final topRect = math.min(yv, zeroY);
          final h = math.max(1.0, (yv - zeroY).abs());
          canvas.drawRRect(
            RRect.fromRectAndCorners(
              Rect.fromLTWH(x0, topRect, math.max(1, barW - 1.5), h),
              topLeft: const Radius.circular(3.5),
              topRight: const Radius.circular(3.5),
            ),
            Paint()..color = colors[s % colors.length],
          );
        }
      }
      canvas.drawLine(
        Offset(left, zeroY),
        Offset(right, zeroY),
        Paint()..color = labelColor.withValues(alpha: 0.5)..strokeWidth = 1,
      );
    }

    final labelStyle = TextStyle(color: labelColor, fontSize: 9.5);
    for (var i = 0; i < n; i++) {
      final cx = isLine
          ? left + (n == 1 ? plotW / 2 : plotW * i / (n - 1))
          : left + (i + 0.5) * (plotW / n);
      final tp = TextPainter(
        text: TextSpan(text: spec.labels[i], style: labelStyle),
        maxLines: 1,
        ellipsis: '…',
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: math.max(12, plotW / math.max(n, 1) - 2));
      tp.paint(canvas, Offset(cx - tp.width / 2, bottom + 7));
    }
  }

  double _niceStep(double raw) {
    final pow10 = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    final norm = raw / pow10;
    final mult = norm <= 1
        ? 1.0
        : norm <= 2
            ? 2.0
            : norm <= 2.5
                ? 2.5
                : norm <= 5
                    ? 5.0
                    : 10.0;
    return mult * pow10;
  }

  void _drawText(
    Canvas canvas,
    Offset center,
    String text,
    TextStyle style, {
    required double maxW,
    TextAlign align = TextAlign.center,
    bool centerVertically = true,
  }) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textAlign: align,
      maxLines: 1,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxW.clamp(4, 1000));
    tp.paint(
      canvas,
      Offset(
        center.dx - (align == TextAlign.right ? tp.width : tp.width / 2),
        center.dy - (centerVertically ? tp.height / 2 : 0),
      ),
    );
  }

  @override
  bool shouldRepaint(covariant _ChartPainter oldDelegate) =>
      oldDelegate.spec != spec || oldDelegate.colors != colors;
}

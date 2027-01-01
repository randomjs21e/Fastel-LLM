import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/benchmarks.dart';
import '../../core/theme/fastel_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/util/format.dart';

class _ReferenceRow {
  const _ReferenceRow(this.model, this.config, this.tps, this.ram);
  final String model;
  final String config;
  final String tps;
  final String ram;
}

// Measured on this machine with the CLI bench (ctx 4096, 48 tokens, GPU/CPU).
// Updated together with benchmarks/REPORT.md.
// The old CLI/Vulkan measurements were removed together with the old
// models. The new lineup has not been benchmarked yet: every row is an
// explicit "ölçüləcək" placeholder until the tuning team fills in real AC
// numbers. Live measurements always come from the Benchmark button above.
// Measured AC numbers from the 2026-12-31 tuning session with Engine A
// (Fastel Server / tandem.cpp), recorded in
// D:\Fastel\fastel_server\profiles.json and swarm tuning-report.md.
// Static reference only — the live numbers always come from the Benchmark
// button above. Session-to-session variance is significant (GPU clock, OS
// file cache); DeepSeek V4.1 Flash is not measured yet (file missing).
const List<_ReferenceRow> _referenceRows = [
  _ReferenceRow('Qwen3-30B-A3B (30B-A3B · Q4)', 'AC · Fastel Server · isti (soyuq 13.5)', '~28–42 tok/s', '~7.3 GB'),
  _ReferenceRow('GLM-4.7-Flash (31B · Q4)', 'AC · Fastel Server · -rea off', '~16 tok/s', '~7.3 GB'),
  _ReferenceRow('Qwen3-Next-80B-A3B (80B · Q2_K_XL)', 'AC · Fastel Server · isti (soyuq 16.0)', '~27 tok/s', '~7.3 GB'),
  _ReferenceRow('gpt-oss-120b (MoE · MXFP4)', 'AC · Fastel Server · harmony', '~1.8 tok/s', '~7.3 GB'),
  _ReferenceRow('Qwen2.5-7B-Instruct (7B)', 'AC · Fastel Server · baseline', '~36 tok/s', '~5.2 GB'),
  _ReferenceRow('Gemma 4 E2B-it (Telefon · 4B sinfi)', 'AC · Fastel Server · MTP draft', '~113–159 tok/s', '~2.3 GB'),
  _ReferenceRow('DeepSeek V4.1 Flash (763B · IQ1_S)', 'gələcək · fayl hələ yoxdur', 'ölçüləcək', '—'),
];

class BenchmarkScreen extends StatefulWidget {
  const BenchmarkScreen({super.key});

  @override
  State<BenchmarkScreen> createState() => _BenchmarkScreenState();
}

class _BenchmarkScreenState extends State<BenchmarkScreen> {
  bool _busy = false;
  BenchmarkRecord? _last;
  String? _error;

  Future<void> _run(AppState state) async {
    final chat = state.chat;
    final model = chat.model;
    if (!chat.isLoaded || model == null || _busy || chat.isGenerating) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await chat.benchmark(tokens: 32);
      if (res == null) {
        final detail = chat.error;
        if (mounted) {
          setState(() {
            _error = detail == null || detail.trim().isEmpty
                ? 'Benchmark alınmadı. Yenidən cəhd edin.'
                : 'Benchmark alınmadı: ${_shortError(detail)}';
          });
        }
        return;
      }
      final mem = await chat.engine?.memoryStats();
      final record = BenchmarkRecord(
        modelName: model.displayName,
        fileName: model.fileName,
        decodeTps: res.decodeTps,
        ttftMs: res.ttftMs,
        prefillTps: res.prefillTps,
        promptTokens: res.promptTokens,
        generatedTokens: res.generatedTokens,
        peakRssBytes: res.peakRssBytes,
        wsLimitBytes: mem?.wsLimitBytes ?? 0,
        at: DateTime.now(),
      );
      await state.benchmarks.add(record);
      if (mounted) setState(() => _last = record);
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = 'Benchmark xətası: ${_shortError(e.toString())}',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _shortError(String raw) {
    final oneLine = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (oneLine.length <= 140) return oneLine;
    return '${oneLine.substring(0, 137)}...';
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final chat = state.chat;
    final theme = Theme.of(context);
    final history = state.benchmarks.records;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: const Text('Benchmark')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 920),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: FastelPalette.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: FastelPalette.stroke),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Cihazınızda sürət testi',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          chat.model != null
                              ? 'Açıq model: ${chat.model!.displayName}. Test modelin '
                                    'cari kontekst pəncərəsi ilə 32 token cavab ölçür. '
                                    'Aşağıdakı istinad cədvəli bu kompüterdə 48 tokenlə '
                                    'ölçülmüş nəticələrdir; telefonunuzda sürət fərqli olacaq.'
                              : chat.remoteEndpoint != null
                              ? 'Fastel Server modeli (${state.activeModelLabel}) API ilə '
                                    'işləyir; canlı benchmark yalnız lokal FastelCore modeli '
                                    'üçün mövcuddur. Aşağıdakı istinad cədvəli 2026-12-31 AC '
                                    'tuning nəticələridir.'
                              : 'Test modelin cari kontekst pəncərəsi ilə 32 token cavab '
                                    'ölçür. Test üçün əvvəlcə model açılmalıdır — Modellər '
                                    'bölməsindən bir model seçin. İstinad cədvəli bu '
                                    'kompüterdə 48 tokenlə ölçülmüş nəticələrdir; '
                                    'telefonunuzda fərqli olacaq.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: FastelPalette.muted,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              onPressed:
                                  !chat.isLoaded ||
                                      chat.model == null ||
                                      _busy ||
                                      chat.isGenerating
                                  ? null
                                  : () => _run(state),
                              icon: _busy
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.speed_rounded, size: 18),
                              label: Text(
                                _busy ? 'Ölçülür...' : 'Benchmark başlat',
                              ),
                            ),
                            if (!chat.isLoaded)
                              OutlinedButton(
                                onPressed: () => state.selectTab(1),
                                child: const Text('Modellərə keç'),
                              ),
                          ],
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.error_outline_rounded,
                                size: 16,
                                color: FastelPalette.danger,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _error!,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: FastelPalette.danger,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (_last != null) ...[
                    const SizedBox(height: 14),
                    _ResultCard(record: _last!, highlight: true),
                  ],
                  const SizedBox(height: 22),
                  _SectionTitle(
                    title: 'CANLI ÖLÇMƏLƏRİNİZ (BU TƏTBİQDƏ)',
                    trailing: '${history.length} nəticə',
                    theme: theme,
                  ),
                  const SizedBox(height: 10),
                  if (history.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: FastelPalette.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: FastelPalette.stroke),
                      ),
                      child: Text(
                        'Hələ canlı benchmark yoxdur. Model açıq olduqda yuxarıdakı '
                        '"Benchmark başlat" düyməsi ilə ölçün. Qeyd: batareyada sürət '
                        'düşür — dəqiq nəticə üçün AC adapter taxın.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: FastelPalette.muted,
                          height: 1.45,
                        ),
                      ),
                    )
                  else ...[
                    for (final r in history) ...[
                      _ResultCard(record: r),
                      const SizedBox(height: 10),
                    ],
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (dialogContext) => AlertDialog(
                              title: const Text('Tarixçə təmizlənsin?'),
                              content: const Text(
                                'Bütün benchmark nəticələri bu cihazdan silinəcək.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(dialogContext, false),
                                  child: const Text('Ləğv et'),
                                ),
                                FilledButton(
                                  onPressed: () =>
                                      Navigator.pop(dialogContext, true),
                                  child: const Text('Təmizlə'),
                                ),
                              ],
                            ),
                          );
                          if (ok != true) return;
                          state.benchmarks.clear();
                        },
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 17,
                        ),
                        label: const Text('Tarixçəni təmizlə'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 28),
                  _SectionTitle(
                    title: 'STATİK İSTİNAD CƏDVƏLİ (CANLI NƏTİCƏ DEYİL)',
                    trailing: 'Engine A · AC · 2026-12-31 tuning',
                    theme: theme,
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: FastelPalette.accent.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: FastelPalette.accent.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Text(
                      'Diqqət: Aşağıdakı sətirlər bu sessiyanın canlı ölçmələri deyil — '
                      '2026-12-31 AC tuning sessiyasının (Fastel Server / Engine A, '
                      'tandem.cpp) statik istinad rəqəmləridir. Ölçmələr təkbaşına, '
                      'AC adapterlə və 3/6 run medianı ilə alınıb; sessiyalar arası '
                      'dəyişkənlik (GPU clock, fayl keşi) böyükdür. Canlı nəticələr '
                      'üçün model açıq ikən yuxarıdaki "Benchmark başlat" düyməsi ilə '
                      'ölçün. Gemma 4 E2B rəqəmləri MTP draft ilədir; telefon '
                      'emulyatoru nəticələri ayrıcadır. DeepSeek V4.1 Flash hələ '
                      'ölçülməyib (fayl yoxdur).',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: FastelPalette.muted,
                        height: 1.45,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    decoration: BoxDecoration(
                      color: FastelPalette.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: FastelPalette.stroke),
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < _referenceRows.length; i++)
                          _ReferenceTile(
                            row: _referenceRows[i],
                            last: i == _referenceRows.length - 1,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Ölçmə qeydi: dəqiq nəticələr yalnız AC adapterlə, təkbaşına və '
                    '3 ölçmənin medianı ilə alınır (i7-13620H, 16 GB RAM, '
                    'RTX 4060 8 GB, Windows; Engine A / Fastel Server). Fon '
                    'prosesləri və batareya rejimi sürəti kəskin düşürür. İstinad '
                    'sətirləri "SİZİN ÖLÇMƏLƏRİNİZ" bölməsinə yazılmır.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: FastelPalette.muted,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
    required this.title,
    required this.trailing,
    required this.theme,
  });

  final String title;
  final String trailing;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 2,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          title,
          style: theme.textTheme.labelSmall?.copyWith(
            letterSpacing: 1.1,
            fontWeight: FontWeight.w700,
            color: FastelPalette.muted,
          ),
        ),
        Text(
          trailing,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: 10.5,
            color: FastelPalette.muted,
          ),
        ),
      ],
    );
  }
}

class _ReferenceTile extends StatelessWidget {
  const _ReferenceTile({required this.row, required this.last});

  final _ReferenceRow row;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(bottom: BorderSide(color: FastelPalette.stroke)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final rowWidget = Row(
            children: [
              Container(
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: FastelPalette.stroke),
                ),
                child: const Text(
                  'İSTİNAD',
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w800,
                    color: FastelPalette.muted,
                  ),
                ),
              ),
              Expanded(
                flex: 4,
                child: Text(
                  row.model,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Expanded(
                flex: 4,
                child: Text(
                  row.config,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: FastelPalette.muted,
                  ),
                ),
              ),
              SizedBox(
                width: 88,
                child: Text(
                  row.tps,
                  textAlign: TextAlign.right,
                  style: FastelText.mono.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              SizedBox(
                width: 76,
                child: Text(
                  row.ram,
                  textAlign: TextAlign.right,
                  style: FastelText.mono.copyWith(
                    fontSize: 11,
                    color: FastelPalette.muted,
                  ),
                ),
              ),
            ],
          );
          if (constraints.maxWidth >= 620) return rowWidget;
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(width: 660, child: rowWidget),
          );
        },
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.record, this.highlight = false});

  final BenchmarkRecord record;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: FastelPalette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: highlight
              ? FastelPalette.primary.withValues(alpha: 0.40)
              : FastelPalette.stroke,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  record.modelName,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                _time(record.at),
                style: FastelText.mono.copyWith(
                  fontSize: 10.5,
                  color: FastelPalette.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              const spacing = 8.0;
              final width = constraints.maxWidth;
              final columns = ((width + spacing) / (140 + spacing))
                  .floor()
                  .clamp(1, 5)
                  .toInt();
              final boxWidth = (width - spacing * (columns - 1)) / columns;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  SizedBox(
                    width: boxWidth,
                    child: _MetricBox(
                      label: 'Sürət',
                      value: record.decodeTps.toStringAsFixed(1),
                      unit: 'tok/s',
                    ),
                  ),
                  SizedBox(
                    width: boxWidth,
                    child: _MetricBox(
                      label: 'İlk token',
                      value: record.ttftMs.toStringAsFixed(0),
                      unit: 'ms',
                    ),
                  ),
                  SizedBox(
                    width: boxWidth,
                    child: _MetricBox(
                      label: 'Prefill',
                      value: record.prefillTps.toStringAsFixed(1),
                      unit: 'tok/s',
                    ),
                  ),
                  SizedBox(
                    width: boxWidth,
                    child: _MetricBox(
                      label: 'Pik RAM',
                      value: formatBytes(record.peakRssBytes),
                      unit: '',
                    ),
                  ),
                  SizedBox(
                    width: boxWidth,
                    child: _MetricBox(
                      label: 'RAM limiti',
                      value: record.wsLimitBytes > 0
                          ? formatBytes(record.wsLimitBytes)
                          : 'Yoxdur',
                      unit: '',
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 8),
          Text(
            '${record.promptTokens} prompt tokenı · ${record.generatedTokens} cavab tokenı'
            '${record.fileName.isNotEmpty ? ' · ${record.fileName}' : ''}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 10.5,
              color: FastelPalette.muted,
            ),
          ),
        ],
      ),
    );
  }

  static String _time(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')} '
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

class _MetricBox extends StatelessWidget {
  const _MetricBox({
    required this.label,
    required this.value,
    required this.unit,
  });

  final String label;
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: FastelPalette.surfaceHigh,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: FastelPalette.stroke),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10, color: FastelPalette.muted),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (unit.isNotEmpty) ...[
                  const SizedBox(width: 3),
                  Text(
                    unit,
                    style: const TextStyle(
                      fontSize: 10,
                      color: FastelPalette.muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

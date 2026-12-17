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
const List<_ReferenceRow> _referenceRows = [
  _ReferenceRow('Edge0-8B-A1B', 'GPU · 1.5 GB limit', '37.9 tok/s', '1.45 GB'),
  _ReferenceRow('Edge0-8B-A1B', 'GPU · auto (2 GB)', '40.6 tok/s', '1.95 GB'),
  _ReferenceRow('Edge0-8B-A1B', 'GPU · auto, ctx 8192', '41.0 tok/s', '1.95 GB'),
  _ReferenceRow('Edge0-8B-A1B', 'CPU · auto (2 GB)', '19.8 tok/s', '2.00 GB'),
  _ReferenceRow('Edge0-8B-A1B', 'CPU · limitsiz', '29.3 tok/s', '2.92 GB'),
  _ReferenceRow('Gemma 3 4B', 'GPU · auto (3.17 GB)', '41.7 tok/s', '2.45 GB'),
  _ReferenceRow('Gemma 3 4B', 'GPU · 2 GB limit', '43.2 tok/s', '1.79 GB'),
  _ReferenceRow('Gemma 3 4B', 'GPU · auto, ctx 8192', '47.4 tok/s', '2.46 GB'),
  _ReferenceRow('Gemma 3 4B', 'CPU · auto', '6.5 tok/s', '2.72 GB'),
  _ReferenceRow('Gemma 3 4B', 'CPU · 2 GB limit (tövbəsiz)', '0.64 tok/s', '2.00 GB'),
  _ReferenceRow('Qwen2.5-1.5B-Instruct', 'GPU · auto (2 GB)', '67.2 tok/s', '1.06 GB'),
  _ReferenceRow('Qwen2.5-1.5B-Instruct', 'CPU · auto (2 GB)', '22.4 tok/s', '1.12 GB'),
  _ReferenceRow('Qwen2.5-1.5B-abliterated', 'GPU · auto (2 GB)', '69.2 tok/s', '1.06 GB'),
  _ReferenceRow('Qwen2.5-1.5B-abliterated', 'CPU · auto (2 GB)', '20.4 tok/s', '1.12 GB'),
  _ReferenceRow('Qwen3-4B-Instruct-2507', 'GPU · auto (3.01 GB)', '48.8 tok/s', '2.47 GB'),
  _ReferenceRow('Qwen3-4B-Instruct-2507', 'CPU · auto (3.01 GB)', '5.7 tok/s', '2.77 GB'),
  _ReferenceRow('Qwen3-4B-2507-abliterated', 'GPU · auto (3.01 GB)', '48.3 tok/s', '2.47 GB'),
  _ReferenceRow('Qwen3-4B-2507-abliterated', 'CPU · auto (3.01 GB)', '4.6 tok/s', '2.77 GB'),
  _ReferenceRow('Gemma 3 4B abliterated', 'GPU · auto (3.17 GB)', '40.8 tok/s', '2.45 GB'),
  _ReferenceRow('Gemma 3 4B abliterated', 'CPU · auto (3.17 GB)', '5.0 tok/s', '2.74 GB'),
  _ReferenceRow('Fastel LLM 2.3 Lite', 'GPU · auto (2 GB, EOS*)', '58.8 tok/s', '1.00 GB'),
  _ReferenceRow('Fastel LLM 2.3 Lite', 'CPU · auto (2 GB, EOS*)', '30.3 tok/s', '1.03 GB'),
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
      backgroundColor: FastelPalette.voidBg,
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
                          chat.isLoaded
                              ? 'Açıq model: ${chat.model!.displayName}. Test modelin '
                                  'cari kontekst pəncərəsi ilə 32 token cavab ölçür. '
                                  'Aşağıdakı istinad cədvəli bu kompüterdə 48 tokenlə '
                                  'ölçülmüş nəticələrdir; telefonunuzda sürət fərqli olacaq.'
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
                        Row(
                          children: [
                            FilledButton.icon(
                              onPressed: !chat.isLoaded ||
                                      _busy ||
                                      chat.isGenerating
                                  ? null
                                  : () => _run(state),
                              icon: _busy
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Icon(Icons.speed_rounded, size: 18),
                              label: Text(_busy ? 'Ölçülür...' : 'Benchmark başlat'),
                            ),
                            const SizedBox(width: 10),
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
                  const SizedBox(height: 20),
                  _SectionTitle(
                    title: 'CİHAZDA ÖLÇÜLMÜŞ NƏTİCƏLƏR',
                    trailing: 'CLI · GPU/CPU · ctx 4096 · 48 token',
                    theme: theme,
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
                    'Qeyd: rəqəmlər bu kompüterdə (i7-13620H, 16 GB RAM, RTX 4060 8 GB, '
                    'Windows) 2 ölçmənin ortalamasıdır; GPU sətirləri Vulkan ilə, CPU '
                    'sətirləri CPU ilə ölçülmüşdür. Fon prosesləri (brauzer, oyunlar) '
                    'sürəti 30–50% aşağı sala bilər; Ollama (CUDA) ilə müqayisə '
                    'benchmarks/REPORT.md faylındadır. * Fastel LLM 2.3 Lite cavabı EOS '
                    'ilə tez bitir (GPU 30, CPU 42 token). Telefonda və digər '
                    'cihazlarda sürət fərqli olacaq.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: FastelPalette.muted,
                      height: 1.45,
                    ),
                  ),
                  if (history.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    _SectionTitle(
                      title: 'SİZİN ÖLÇMƏLƏRİNİZ',
                      trailing: '${history.length} nəticə',
                      theme: theme,
                    ),
                    const SizedBox(height: 10),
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
                        icon: const Icon(Icons.delete_outline_rounded, size: 17),
                        label: const Text('Tarixçəni təmizlə'),
                      ),
                    ),
                  ],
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
    return Row(
      children: [
        Text(
          title,
          style: theme.textTheme.labelSmall?.copyWith(
            letterSpacing: 1.1,
            fontWeight: FontWeight.w700,
            color: FastelPalette.muted,
          ),
        ),
        const Spacer(),
        Flexible(
          child: Text(
            trailing,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 10.5,
              color: FastelPalette.muted,
            ),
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
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Text(
              row.model,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ),
          Expanded(
            flex: 4,
            child: Text(
              row.config,
              style: const TextStyle(fontSize: 11.5, color: FastelPalette.muted),
            ),
          ),
          SizedBox(
            width: 88,
            child: Text(
              row.tps,
              textAlign: TextAlign.right,
              style: FastelText.mono.copyWith(fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
          ),
          SizedBox(
            width: 76,
            child: Text(
              row.ram,
              textAlign: TextAlign.right,
              style: FastelText.mono.copyWith(fontSize: 11, color: FastelPalette.muted),
            ),
          ),
        ],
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
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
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
  const _MetricBox({required this.label, required this.value, required this.unit});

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
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                if (unit.isNotEmpty) ...[
                  const SizedBox(width: 3),
                  Text(
                    unit,
                    style: const TextStyle(fontSize: 10, color: FastelPalette.muted),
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

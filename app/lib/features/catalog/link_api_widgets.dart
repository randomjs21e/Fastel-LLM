part of 'catalog_screen.dart';

/// "Link ilə model yüklə" + "API bağlantısı əlavə et" — Ollama/LM Studio style:
/// add a GGUF straight from a URL, or connect to any OpenAI-compatible server
/// (localhost llama.cpp / LM Studio or a remote server link).
class _LinkApiSection extends StatelessWidget {
  const _LinkApiSection({required this.state});

  final AppState state;

  Future<void> _showUrlDialog(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _UrlDownloadDialog(state: state),
    );
  }

  Future<void> _showApiDialog(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _ApiEndpointDialog(state: state),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final endpoints = state.settings.apiEndpoints;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: FastelPalette.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: FastelPalette.stroke),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.hub_rounded, size: 18),
              const SizedBox(width: 8),
              Text(
                'LİNK VƏ API İLƏ MODEL',
                style: theme.textTheme.labelSmall?.copyWith(
                  letterSpacing: 1.0,
                  fontWeight: FontWeight.w700,
                  color: FastelPalette.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'GGUF modelini birbaşa linkdən (HuggingFace və ya istənilən URL) yükləyib '
            'lokal işlət, və ya localhost / uzaq serverdəki OpenAI-uyğun API-yə qoşulub '
            'onunla söhbət et.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: FastelPalette.muted,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _showUrlDialog(context),
                icon: const Icon(Icons.link_rounded, size: 17),
                label: const Text('Link ilə model yüklə'),
              ),
              OutlinedButton.icon(
                onPressed: () => _showApiDialog(context),
                icon: const Icon(Icons.add_link_rounded, size: 17),
                label: const Text('API bağlantısı əlavə et'),
              ),
            ],
          ),
          if (endpoints.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final ep in endpoints)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: context.fill,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: state.chat.remoteEndpoint?.id == ep.id
                          ? FastelPalette.primary
                          : FastelPalette.stroke,
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.cloud_outlined, size: 17),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              ep.displayLabel,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              '${ep.baseUrl}${ep.model.isNotEmpty ? ' · ${ep.model}' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: FastelPalette.muted,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          await state.connectRemoteEndpoint(ep);
                          if (!context.mounted) return;
                          showAppToast(context, 'API modelinə qoşuldu: ${ep.displayLabel}');
                        },
                        icon: const Icon(Icons.play_arrow_rounded, size: 17),
                        label: const Text('Bağlan'),
                      ),
                      IconButton(
                        tooltip: 'Sil',
                        onPressed: () => state.removeApiEndpoint(ep.id),
                        icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _UrlDownloadDialog extends StatefulWidget {
  const _UrlDownloadDialog({required this.state});
  final AppState state;

  @override
  State<_UrlDownloadDialog> createState() => _UrlDownloadDialogState();
}

class _UrlDownloadDialogState extends State<_UrlDownloadDialog> {
  final _url = TextEditingController();
  final _name = TextEditingController();
  bool _busy = false;
  bool _cancel = false;
  int _received = 0;
  int _total = 0;
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _download() async {
    final url = _url.text.trim();
    if (url.isEmpty) {
      setState(() => _error = 'Linki yazın');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _received = 0;
      _total = 0;
      _cancel = false;
    });
    try {
      final model = await widget.state.store.downloadFromUrl(
        url,
        displayName: _name.text.trim(),
        isCancelled: () => _cancel,
        onProgress: (got, total) {
          if (!mounted) return;
          setState(() {
            _received = got;
            _total = total;
          });
        },
      );
      if (!mounted) return;
      showAppToast(context, 'Model yükləndi: ${model.displayName}');
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString().replaceFirst('HttpException: ', '');
      });
    }
  }

  String _fmt(int bytes) {
    if (bytes <= 0) return '0 MB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pct = _total > 0 ? (_received / _total).clamp(0.0, 1.0) : null;
    return AlertDialog(
      title: const Text('Link ilə model yüklə'),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _url,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: 'GGUF linki (URL)',
                hintText:
                    'https://huggingface.co/<repo>/resolve/main/<model>.gguf',
                helperText:
                    'HuggingFace /blob/ linki də ola bilər — avtomatik /resolve/ edilir. '
                    'Fayl D:\\Fastel\\models qovluğuna yüklənir.',
                helperMaxLines: 3,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _name,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: 'Görünən ad (istəyə bağlı)',
                hintText: 'Məsələn: Qwen3-30B-A3B (MoE)',
              ),
            ),
            if (_busy) ...[
              const SizedBox(height: 14),
              LinearProgressIndicator(value: pct),
              const SizedBox(height: 6),
              Text(
                _total > 0
                    ? '${_fmt(_received)} / ${_fmt(_total)} (${((pct ?? 0) * 100).toStringAsFixed(0)}%)'
                    : '${_fmt(_received)} yüklənir...',
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                'Xəta: $_error',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy
              ? () => setState(() => _cancel = true)
              : () => Navigator.of(context).pop(),
          child: Text(_busy ? 'Ləğv et' : 'Bağla'),
        ),
        FilledButton.icon(
          onPressed: _busy ? null : _download,
          icon: const Icon(Icons.download_rounded, size: 18),
          label: const Text('Yüklə'),
        ),
      ],
    );
  }
}

class _ApiEndpointDialog extends StatefulWidget {
  const _ApiEndpointDialog({required this.state});
  final AppState state;

  @override
  State<_ApiEndpointDialog> createState() => _ApiEndpointDialogState();
}

class _ApiEndpointDialogState extends State<_ApiEndpointDialog> {
  final _label = TextEditingController();
  final _baseUrl = TextEditingController(text: 'http://127.0.0.1:1234/v1');
  final _apiKey = TextEditingController();
  final _model = TextEditingController();
  List<String> _models = const [];
  bool _fetching = false;
  String? _error;

  @override
  void dispose() {
    _label.dispose();
    _baseUrl.dispose();
    _apiKey.dispose();
    _model.dispose();
    super.dispose();
  }

  Future<void> _fetchModels() async {
    setState(() {
      _fetching = true;
      _error = null;
      _models = const [];
    });
    try {
      final list = await RemoteApi.listModels(_baseUrl.text, _apiKey.text);
      if (!mounted) return;
      setState(() {
        _fetching = false;
        _models = list;
        if (list.isNotEmpty && _model.text.trim().isEmpty) {
          _model.text = list.first;
        }
        if (list.isEmpty) _error = 'Server model siyahısı boş qaytardı.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _fetching = false;
        _error = e.toString().replaceFirst('HttpException: ', '');
      });
    }
  }

  Future<void> _saveAndConnect() async {
    final base = _baseUrl.text.trim();
    if (base.isEmpty) {
      setState(() => _error = 'Server URL-ni yazın');
      return;
    }
    final label = _label.text.trim().isNotEmpty
        ? _label.text.trim()
        : Uri.tryParse(base)?.host ?? base;
    final ep = RemoteEndpoint(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      label: label,
      baseUrl: RemoteApi.normalizeBase(base),
      apiKey: _apiKey.text.trim(),
      model: _model.text.trim(),
    );
    await widget.state.saveApiEndpoint(ep);
    await widget.state.connectRemoteEndpoint(ep);
    if (!mounted) return;
    showAppToast(context, 'API modelinə qoşuldu: ${ep.displayLabel}');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('API bağlantısı əlavə et'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'OpenAI-uyğun server (llama.cpp server, LM Studio, vLLM, uzaq server və s.) '
                'linkini yazın. Tətbiq həmin linklə söhbət edəcək — model lokal yüklənmir.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: FastelPalette.muted,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _label,
                decoration: const InputDecoration(
                  labelText: 'Ad (istəyə bağlı)',
                  hintText: 'Məsələn: LM Studio (localhost)',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _baseUrl,
                decoration: const InputDecoration(
                  labelText: 'Server linki (base URL)',
                  hintText: 'http://127.0.0.1:1234/v1 və ya https://server/v1',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _apiKey,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'API açarı (lazımdırsa)',
                  hintText: 'Bearer token — yalnız tələb olunarsa',
                ),
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _model,
                      decoration: const InputDecoration(
                        labelText: 'Model adı (id)',
                        hintText: 'Məsələn: qwen2.5-7b-instruct',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: _fetching ? null : _fetchModels,
                    child: _fetching
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Siyahını çək'),
                  ),
                ],
              ),
              if (_models.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final m in _models.take(8))
                      ActionChip(
                        label: Text(m, style: const TextStyle(fontSize: 11.5)),
                        onPressed: () => setState(() => _model.text = m),
                      ),
                  ],
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  'Xəta: $_error',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Bağla'),
        ),
        FilledButton.icon(
          onPressed: _saveAndConnect,
          icon: const Icon(Icons.link_rounded, size: 18),
          label: const Text('Saxla və qoşul'),
        ),
      ],
    );
  }
}

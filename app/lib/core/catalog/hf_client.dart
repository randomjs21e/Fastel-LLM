import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'catalog.dart';

class CatalogException implements Exception {
  CatalogException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => 'CatalogException($statusCode): $message';
}

/// Minimal Hugging Face Hub client.
///
/// Uses `dart:io` directly so the app stays plugin-free and works on Android,
/// Windows, Linux and macOS with the same code path.
class HfClient {
  HfClient({this.token});

  /// Optional user token, required for gated repositories (Gemma, Llama).
  final String? token;

  static const _host = 'huggingface.co';
  static const _timeout = Duration(seconds: 25);

  Future<List<CatalogModel>> search(
    String query, {
    int limit = 24,
    bool showExperimental = false,
  }) async {
    final uri = Uri.https(_host, '/api/models', {
      'filter': 'gguf',
      'search': query,
      'sort': 'downloads',
      'direction': '-1',
      'limit': '$limit',
      'full': 'false',
    });

    final ids = await _getJson(uri);
    if (ids is! List) throw CatalogException('unexpected search response');

    final repoIds = ids
        .whereType<Map<String, Object?>>()
        .map((m) => m['id'])
        .whereType<String>()
        .toList(growable: false);

    if (repoIds.isEmpty) return const [];

    // Fetch details with bounded concurrency: the Hub rate-limits bursts.
    final out = <CatalogModel>[];
    const batch = 4;
    for (var i = 0; i < repoIds.length; i += batch) {
      final slice = repoIds.skip(i).take(batch);
      final results = await Future.wait(slice.map(_detailOrNull));
      for (final model in results) {
        if (model == null) continue;
        if (!showExperimental && model.isExperimental) continue;
        if (model.variants.isEmpty) continue;
        out.add(model);
      }
    }
    return out;
  }

  /// One repository, with every GGUF variant and its exact byte size.
  Future<CatalogModel?> repo(String repoId) => _detailOrNull(repoId);

  Future<CatalogModel?> _detailOrNull(String repoId) async {
    try {
      return await _detail(repoId);
    } catch (_) {
      return null;
    }
  }

  Future<CatalogModel> _detail(String repoId) async {
    final uri = Uri.https(_host, '/api/models/$repoId', {'blobs': 'true'});
    final json = await _getJson(uri);
    if (json is! Map<String, Object?>) {
      throw CatalogException('unexpected model response');
    }

    final gguf = (json['gguf'] as Map?)?.cast<String, Object?>();
    final arch = (gguf?['architecture'] as String?)?.toLowerCase() ?? '';
    final params = (gguf?['total'] as num?)?.toInt() ?? 0;
    final contextTrain = (gguf?['context_length'] as num?)?.toInt() ?? 0;

    final card = (json['cardData'] as Map?)?.cast<String, Object?>();
    final license = (card?['license'] as String?) ?? _licenseFromTags(json['tags']);
    final languages = _languagesFromTags(json['tags']);

    final siblings =
        (json['siblings'] as List?)?.whereType<Map<String, Object?>>() ?? const [];

    // Group split files: `model-00001-of-00004.gguf` belongs to `model.gguf`.
    final grouped = <String, List<Map<String, Object?>>>{};
    for (final s in siblings) {
      final name = s['rfilename'] as String? ?? '';
      if (!name.toLowerCase().endsWith('.gguf')) continue;
      final lower = name.toLowerCase();
      if (lower.contains('mmproj') || lower.contains('vision')) continue;
      final base = _splitBase(name);
      grouped.putIfAbsent(base, () => <Map<String, Object?>>[]).add(s);
    }

    final variants = <ModelVariant>[];
    for (final entry in grouped.entries) {
      // Multi-part checkpoints are intentionally hidden for now: the downloader
      // writes a single file, and a half-downloaded shard set cannot be loaded.
      if (entry.value.length > 1) continue;

      final sibling = entry.value.first;
      final bytes = _sizeOf(sibling);
      if (bytes <= 0) continue;
      variants.add(ModelVariant(
        fileName: entry.key,
        quant: Fit.parseQuant(entry.key),
        bytes: bytes,
        downloadUrl:
            'https://$_host/$repoId/resolve/main/${sibling['rfilename']}',
      ));
    }
    variants.sort((a, b) => a.bytes.compareTo(b.bytes));

    final isMoe = arch.isNotEmpty && Fit.isMoeArch(arch);
    final experimental =
        arch.isNotEmpty && !Fit.supportedArch.contains(arch);

    return CatalogModel(
      repoId: repoId,
      displayName: repoId.split('/').last,
      author: repoId.contains('/') ? repoId.split('/').first : '',
      downloads: (json['downloads'] as num?)?.toInt() ?? 0,
      likes: (json['likes'] as num?)?.toInt() ?? 0,
      license: license,
      languages: languages,
      architecture: arch.isEmpty ? 'unknown' : arch,
      parameters: params,
      contextTrain: contextTrain,
      variants: variants,
      isMoe: isMoe,
      isRecommended: repoId == kDefaultModelRepo,
      isExperimental: experimental,
    );
  }

  static int _sizeOf(Map<String, Object?> sibling) {
    final direct = (sibling['size'] as num?)?.toInt() ?? 0;
    if (direct > 0) return direct;
    final lfs = (sibling['lfs'] as Map?)?.cast<String, Object?>();
    return (lfs?['size'] as num?)?.toInt() ?? 0;
  }

  static String _splitBase(String name) {
    final m = RegExp(r'^(.*)-(\d{5})-of-(\d{5})\.gguf$', caseSensitive: false)
        .firstMatch(name);
    if (m == null) return name;
    final stem = m.group(1)!;
    final parts = int.tryParse(m.group(3)!) ?? 0;
    if (parts <= 1) return name;
    return '$stem-00001-of-${m.group(3)}.gguf';
  }

  static String _licenseFromTags(Object? tags) {
    if (tags is! List) return 'unknown';
    for (final t in tags) {
      if (t is String && t.startsWith('license:')) {
        return t.substring('license:'.length);
      }
    }
    return 'unknown';
  }

  static List<String> _languagesFromTags(Object? tags) {
    if (tags is! List) return const [];
    const skip = {
      'gguf',
      'text-generation',
      'base_model',
      'conversational',
      'region:us',
      'endpoints_compatible',
      'transformers',
      'llama',
      'unsloth',
    };
    final out = <String>[];
    for (final t in tags) {
      if (t is! String) continue;
      if (t.contains(':')) continue;
      if (skip.contains(t)) continue;
      if (t.length > 3) continue;
      out.add(t);
    }
    return out;
  }

  Future<Object?> _getJson(Uri uri) async {
    final client = HttpClient()..connectionTimeout = _timeout;
    try {
      final request = await client.getUrl(uri).timeout(_timeout);
      request.headers.set(HttpHeaders.userAgentHeader, 'Fastel/0.1 (+local-llm)');
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final auth = token;
      if (auth != null && auth.isNotEmpty) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $auth');
      }
      final response = await request.close().timeout(_timeout);
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) {
        throw CatalogException(
          'HTTP ${response.statusCode}',
          statusCode: response.statusCode,
        );
      }
      return jsonDecode(body);
    } on SocketException catch (e) {
      throw CatalogException('network unavailable: ${e.message}');
    } on TimeoutException {
      throw CatalogException('request timed out');
    } finally {
      client.close(force: true);
    }
  }
}

/// The model Fastel ships with once the fine-tune is published. Until then the
/// catalogue still pins it first so the product story stays visible.
const String kDefaultModelRepo = 'fastel/fastellm-2.3-gguf';

/// The 1B variant that fits 4 GB phones comfortably.
const String kLiteModelRepo = 'fastel/fastellm-2.3-lite-gguf';

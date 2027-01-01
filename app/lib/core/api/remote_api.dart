import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// A saved OpenAI-compatible endpoint (local llama.cpp/LM Studio server or a
/// remote server on the network / internet). Saved in AppSettings.
class RemoteEndpoint {
  const RemoteEndpoint({
    required this.id,
    required this.label,
    required this.baseUrl,
    this.apiKey = '',
    this.model = '',
  });

  final String id;
  final String label;

  /// Base URL including `/v1`, e.g. `http://127.0.0.1:1234/v1`.
  final String baseUrl;
  final String apiKey;

  /// Model id sent in the request body (e.g. `qwen2.5-7b-instruct`).
  final String model;

  RemoteEndpoint copyWith({
    String? id,
    String? label,
    String? baseUrl,
    String? apiKey,
    String? model,
  }) => RemoteEndpoint(
    id: id ?? this.id,
    label: label ?? this.label,
    baseUrl: baseUrl ?? this.baseUrl,
    apiKey: apiKey ?? this.apiKey,
    model: model ?? this.model,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'label': label,
    'baseUrl': baseUrl,
    'apiKey': apiKey,
    'model': model,
  };

  factory RemoteEndpoint.fromJson(Map<String, Object?> json) => RemoteEndpoint(
    id: (json['id'] ?? '').toString(),
    label: (json['label'] ?? '').toString(),
    baseUrl: (json['baseUrl'] ?? '').toString(),
    apiKey: (json['apiKey'] ?? '').toString(),
    model: (json['model'] ?? '').toString(),
  );

  String get displayLabel => label.trim().isNotEmpty ? label.trim() : baseUrl;
}

/// Conversation `modelFileName` marker for an API-backed chat, e.g.
/// `api:fastel-server|qwen3-30b-a3b`. The `|model` suffix is optional so old
/// conversations saved as bare `api:<id>` still open.
String remoteConversationFileName(RemoteEndpoint endpoint) {
  final id = endpoint.id.trim();
  final model = endpoint.model.trim();
  return model.isEmpty ? 'api:$id' : 'api:$id|$model';
}

/// Parses [remoteConversationFileName] output; returns `null` for local
/// GGUF conversations.
({String id, String model})? parseRemoteConversationFileName(String fileName) {
  if (!fileName.startsWith('api:')) return null;
  final body = fileName.substring(4);
  final bar = body.indexOf('|');
  if (bar < 0) return (id: body, model: '');
  return (id: body.substring(0, bar), model: body.substring(bar + 1));
}

/// Minimal OpenAI-compatible HTTP client (`/v1/models`, `/v1/chat/completions`
/// with SSE streaming). Works with llama.cpp server, LM Studio, vLLM, Ollama's
/// OpenAI endpoint or any compatible remote server. Never talks to Ollama on
/// its own — only to URLs the user explicitly enters.
class RemoteApi {
  static String normalizeBase(String input) {
    var s = input.trim();
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    if (s.isNotEmpty && !s.endsWith('/v1') && !s.contains('/v1/')) {
      s = '$s/v1';
    }
    return s;
  }

  static Future<List<String>> listModels(String baseUrl, String apiKey) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final uri = Uri.parse('${normalizeBase(baseUrl)}/models');
      final req = await client.getUrl(uri);
      if (apiKey.trim().isNotEmpty) {
        req.headers.set('Authorization', 'Bearer ${apiKey.trim()}');
      }
      final resp = await req.close();
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode >= 400) {
        throw HttpException(
          'HTTP ${resp.statusCode}: ${body.length > 200 ? body.substring(0, 200) : body}',
        );
      }
      final json = jsonDecode(body);
      final data = (json is Map ? json['data'] : null) as List? ?? const [];
      return [
        for (final e in data)
          if (e is Map && (e['id'] ?? '').toString().trim().isNotEmpty)
            e['id'].toString(),
      ];
    } finally {
      client.close(force: true);
    }
  }

  /// Streams assistant text deltas from an OpenAI-compatible chat endpoint.
  static Stream<String> streamChat({
    required String baseUrl,
    String apiKey = '',
    required String model,
    required List<Map<String, String>> messages,
    double temperature = 0.7,
    int maxTokens = 0,
  }) async* {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final uri = Uri.parse('${normalizeBase(baseUrl)}/chat/completions');
      final req = await client.postUrl(uri);
      req.headers.set('Content-Type', 'application/json');
      if (apiKey.trim().isNotEmpty) {
        req.headers.set('Authorization', 'Bearer ${apiKey.trim()}');
      }
      req.add(
        utf8.encode(
          jsonEncode({
            'model': model,
            'messages': messages,
            'temperature': temperature,
            if (maxTokens > 0) 'max_tokens': maxTokens,
            'stream': true,
          }),
        ),
      );
      final resp = await req.close();
      if (resp.statusCode >= 400) {
        final body = await resp.transform(utf8.decoder).join();
        throw HttpException(
          'HTTP ${resp.statusCode}: ${body.length > 300 ? body.substring(0, 300) : body}',
        );
      }
      final mime = resp.headers.contentType?.mimeType ?? '';
      if (mime.contains('event-stream')) {
        await for (final line in resp
            .transform(utf8.decoder)
            .transform(const LineSplitter())) {
          final l = line.trim();
          if (!l.startsWith('data:')) continue;
          final data = l.substring(5).trim();
          if (data == '[DONE]') break;
          if (data.isEmpty) continue;
          try {
            final j = jsonDecode(data);
            if (j is! Map) continue;
            final choices = j['choices'] as List? ?? const [];
            if (choices.isEmpty || choices.first is! Map) continue;
            final ch = choices.first as Map;
            final delta = ch['delta'];
            final message = ch['message'];
            final content =
                (delta is Map ? delta['content'] : null) ??
                (message is Map ? message['content'] : null) ??
                ch['text'];
            if (content is String && content.isNotEmpty) yield content;
          } catch (_) {
            // Ignore keep-alives / malformed chunks.
          }
        }
      } else {
        // Some servers ignore `stream: true` and return plain JSON.
        final body = await resp.transform(utf8.decoder).join();
        final j = jsonDecode(body);
        final choices = (j is Map ? j['choices'] : null) as List? ?? const [];
        if (choices.isNotEmpty && choices.first is Map) {
          final ch = choices.first as Map;
          final message = ch['message'];
          final content =
              (message is Map ? message['content'] : null) ?? ch['text'];
          if (content is String && content.isNotEmpty) yield content;
        }
      }
    } finally {
      client.close(force: true);
    }
  }
}

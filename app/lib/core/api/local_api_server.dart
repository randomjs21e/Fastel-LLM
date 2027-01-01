import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fastel_core/fastel_core.dart';

import '../chat/chat_controller.dart';
import '../settings/app_settings.dart';

/// Local OpenAI-compatible HTTP API served by the app on 127.0.0.1:11435.
///
/// Deliberately uses port 11435 (NEVER Ollama's 11434) and loopback only, so it
/// never conflicts with or touches an existing Ollama installation. External
/// tools (curl, Python, LM Studio, other apps) can call our loaded Fastel model
/// exactly like an OpenAI/Ollama API:
///   GET  /health
///   GET  /v1/models
///   POST /v1/chat/completions   (stream: true for SSE, false for JSON)
class LocalApiServer {
  LocalApiServer(this.chat);

  static const int defaultPort = 11435;

  final ChatController chat;
  HttpServer? _server;
  String _host = '127.0.0.1';

  bool get isRunning => _server != null;
  int? get port => _server?.port;
  String get host => _host;
  String get baseUrl => 'http://127.0.0.1:${_server?.port ?? defaultPort}/v1';
  String get healthUrl => 'http://127.0.0.1:${_server?.port ?? defaultPort}/health';

  Future<String> start({int port = defaultPort, String host = '127.0.0.1'}) async {
    final existing = _server;
    if (existing != null && _host == host) return 'http://127.0.0.1:${existing.port}/v1';
    if (existing != null) await stop();
    try {
      final addr = host == '0.0.0.0'
          ? InternetAddress.anyIPv4
          : InternetAddress.loopbackIPv4;
      final srv = await HttpServer.bind(addr, port);
      _server = srv;
      _host = host;
      srv.listen(_handle, onError: (_) {});
      return 'http://127.0.0.1:${srv.port}/v1';
    } on SocketException catch (e) {
      throw StateError(
        'Port $port açıla bilmədi (${e.message}). Başqa proqram bu portu tutubsa, portu dəyişin.',
      );
    }
  }

  Future<void> stop() async {
    final s = _server;
    _server = null;
    try {
      await s?.close(force: true);
    } catch (_) {}
  }

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    res.headers.set('Access-Control-Allow-Origin', '*');
    res.headers.set('Access-Control-Allow-Headers', 'Content-Type, Authorization');
    res.headers.set('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
    if (req.method == 'OPTIONS') {
      res.statusCode = 204;
      await res.close();
      return;
    }
    try {
      final path = req.uri.path;
      if (req.method == 'GET' && (path == '/health' || path == '/')) {
        res.headers.contentType = ContentType.json;
        res.write(
          jsonEncode({
            'status': 'ok',
            'engine': 'FastelCore',
            'loaded': chat.isLoaded,
            'model': _modelId(),
            'api': 'OpenAI-compatible',
          }),
        );
        await res.close();
        return;
      }
      if (req.method == 'GET' &&
          (path == '/v1/models' || path == '/models' || path == '/api/tags')) {
        final modelId = _modelId();
        final created = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        res.headers.contentType = ContentType.json;
        if (path == '/api/tags') {
          // Ollama-compatible model list (Open WebUI's "Ollama" connection).
          res.write(
            jsonEncode({
              'models': [
                {
                  'name': modelId,
                  'model': modelId,
                  'modified_at': DateTime.now().toUtc().toIso8601String(),
                  'size': chat.model?.bytes ?? 0,
                  'digest': 'fastel-local',
                  'details': {
                    'family': 'fastel',
                    'parameter_size': 'local',
                    'quantization_level': 'Q4_K_M',
                  },
                },
              ],
            }),
          );
        } else {
          res.write(
            jsonEncode({
              'object': 'list',
              'data': [
                {
                  'id': modelId,
                  'object': 'model',
                  'created': created,
                  'owned_by': 'fastel',
                },
              ],
            }),
          );
        }
        await res.close();
        return;
      }
      if (req.method == 'GET' && path == '/api/version') {
        res.headers.contentType = ContentType.json;
        res.write(jsonEncode({'version': '0.5.0-fastel'}));
        await res.close();
        return;
      }
      if (req.method == 'POST' && path == '/api/show') {
        res.headers.contentType = ContentType.json;
        res.write(
          jsonEncode({
            'modelfile': '',
            'parameters': '',
            'template': '',
            'details': {
              'family': 'fastel',
              'parameter_size': 'local',
              'quantization_level': 'Q4_K_M',
            },
          }),
        );
        await res.close();
        return;
      }
      if (req.method == 'POST' && path == '/api/chat') {
        await _ollamaChat(req, res);
        return;
      }
      if (req.method == 'POST' &&
          (path == '/v1/completions' || path == '/completions')) {
        await _completions(req, res);
        return;
      }
      if (req.method == 'POST' &&
          (path == '/v1/chat/completions' || path == '/chat/completions')) {
        await _chatCompletions(req, res);
        return;
      }
      res.statusCode = 404;
      res.headers.contentType = ContentType.json;
      res.write(
        jsonEncode({
          'error': {'message': 'Not found: $path', 'type': 'invalid_request_error'},
        }),
      );
      await res.close();
    } catch (e) {
      try {
        res.statusCode = HttpStatus.internalServerError;
        res.headers.contentType = ContentType.json;
        res.write(
          jsonEncode({
            'error': {'message': e.toString(), 'type': 'server_error'},
          }),
        );
        await res.close();
      } catch (_) {}
    }
  }

  String _modelId() {
    final local = chat.model?.fileName;
    if (local != null && local.isNotEmpty) return local;
    final remote = chat.remoteEndpoint?.model;
    if (remote != null && remote.isNotEmpty) return remote;
    return 'fastel-model';
  }

  /// Parses OpenAI-style `messages` (content may be string or list of parts).
  List<ChatMessage> _parseMessages(Object? raw) {
    final msgs = <ChatMessage>[];
    if (raw is! List) return msgs;
    for (final m in raw) {
      if (m is! Map) continue;
      final role = (m['role'] ?? 'user').toString();
      final content = m['content'];
      String text;
      if (content is String) {
        text = content;
      } else if (content is List) {
        text = content
            .map((p) => p is Map ? (p['text'] ?? '').toString() : '')
            .join();
      } else {
        text = '';
      }
      if (text.isEmpty) continue;
      msgs.add(ChatMessage(role, text));
    }
    return msgs;
  }

  /// Apps like Open WebUI often send no system prompt; inject our Fastel
  /// persona + app knowledge only when the caller didn't provide a system role
  /// (caller-provided system messages are always respected as-is).
  List<ChatMessage> _withDefaultSystem(List<ChatMessage> msgs) {
    if (msgs.any((m) => m.role == 'system')) return msgs;
    return [
      ChatMessage(
        'system',
        '${AppSettings.defaultPersonaPrompt}\n\n${AppSettings.fastelKnowledgePrompt}',
      ),
      ...msgs,
    ];
  }

  Map<String, Object?> _errorBody(String message, {String type = 'invalid_request_error'}) =>
      {'error': {'message': message, 'type': type}};

  /// Ollama-native `/api/chat` (NDJSON streaming) for apps like Open WebUI
  /// that connect using the Ollama protocol.
  Future<void> _ollamaChat(HttpRequest req, HttpResponse res) async {
    final raw = await utf8.decoder.bind(req).join();
    dynamic body;
    try {
      body = jsonDecode(raw);
    } catch (_) {
      body = null;
    }
    if (body is! Map) {
      res.statusCode = 400;
      res.headers.contentType = ContentType.json;
      res.write(jsonEncode(_errorBody('Body JSON olmalıdır')));
      await res.close();
      return;
    }
    final msgs = _withDefaultSystem(_parseMessages(body['messages']));
    if (msgs.isEmpty) {
      res.statusCode = 400;
      res.headers.contentType = ContentType.json;
      res.write(jsonEncode(_errorBody('messages boş ola bilməz')));
      await res.close();
      return;
    }
    final options = body['options'];
    final temperature = options is Map ? (options['temperature'] as num?)?.toDouble() : (body['temperature'] as num?)?.toDouble();
    final maxTokens = options is Map
        ? ((options['num_predict'] ?? options['num_ctx']) as num?)?.toInt()
        : (body['max_tokens'] as num?)?.toInt();
    final stream = body['stream'] != false;
    final modelId = (body['model'] as String?)?.trim().isNotEmpty == true
        ? body['model'].toString().trim()
        : _modelId();
    final created = DateTime.now().toUtc().toIso8601String();
    final pieces = chat.apiStream(msgs, temperature: temperature, maxTokens: maxTokens);

    if (stream) {
      res.statusCode = 200;
      res.headers.set('Content-Type', 'application/x-ndjson; charset=utf-8');
      res.bufferOutput = false;
      try {
        await for (final piece in pieces) {
          res.write(
            '${jsonEncode({
              'model': modelId,
              'created_at': created,
              'message': {'role': 'assistant', 'content': piece},
              'done': false,
            })}\n',
          );
          await res.flush();
        }
        res.write(
          '${jsonEncode({
            'model': modelId,
            'created_at': DateTime.now().toUtc().toIso8601String(),
            'message': {'role': 'assistant', 'content': ''},
            'done': true,
            'done_reason': 'stop',
          })}\n',
        );
      } catch (e) {
        res.write(
          '${jsonEncode({'error': e.toString()})}\n',
        );
      }
      await res.close();
    } else {
      final sb = StringBuffer();
      try {
        await for (final piece in pieces) {
          sb.write(piece);
        }
      } catch (e) {
        res.statusCode = 503;
        res.headers.contentType = ContentType.json;
        res.write(jsonEncode(_errorBody(e.toString(), type: 'server_error')));
        await res.close();
        return;
      }
      res.statusCode = 200;
      res.headers.contentType = ContentType.json;
      res.write(
        jsonEncode({
          'model': modelId,
          'created_at': created,
          'message': {'role': 'assistant', 'content': sb.toString()},
          'done': true,
          'done_reason': 'stop',
        }),
      );
      await res.close();
    }
  }

  /// Legacy OpenAI `/v1/completions` (prompt-in, text-out) for older clients.
  Future<void> _completions(HttpRequest req, HttpResponse res) async {
    final raw = await utf8.decoder.bind(req).join();
    dynamic body;
    try {
      body = jsonDecode(raw);
    } catch (_) {
      body = null;
    }
    if (body is! Map || body['prompt'] == null) {
      res.statusCode = 400;
      res.headers.contentType = ContentType.json;
      res.write(jsonEncode(_errorBody('prompt sahəsi tələb olunur')));
      await res.close();
      return;
    }
    final prompt = body['prompt'].toString();
    final msgs = _withDefaultSystem([ChatMessage('user', prompt)]);
    final temperature = (body['temperature'] as num?)?.toDouble();
    final maxTokens = (body['max_tokens'] as num?)?.toInt();
    final id = 'cmpl-${DateTime.now().microsecondsSinceEpoch}';
    final created = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final modelId = (body['model'] as String?)?.trim().isNotEmpty == true
        ? body['model'].toString().trim()
        : _modelId();
    final stream = body['stream'] == true;
    final pieces = chat.apiStream(msgs, temperature: temperature, maxTokens: maxTokens);
    if (stream) {
      res.statusCode = 200;
      res.headers.set('Content-Type', 'text/event-stream; charset=utf-8');
      res.bufferOutput = false;
      try {
        await for (final piece in pieces) {
          res.write(
            'data: ${jsonEncode({
              'id': id,
              'object': 'text_completion',
              'created': created,
              'model': modelId,
              'choices': [
                {'text': piece, 'index': 0, 'finish_reason': null},
              ],
            })}\n\n',
          );
          await res.flush();
        }
        res.write('data: [DONE]\n\n');
      } catch (e) {
        res.write('data: ${jsonEncode(_errorBody(e.toString(), type: 'server_error'))}\n\n');
      }
      await res.close();
    } else {
      final sb = StringBuffer();
      try {
        await for (final piece in pieces) {
          sb.write(piece);
        }
      } catch (e) {
        res.statusCode = 503;
        res.headers.contentType = ContentType.json;
        res.write(jsonEncode(_errorBody(e.toString(), type: 'server_error')));
        await res.close();
        return;
      }
      res.statusCode = 200;
      res.headers.contentType = ContentType.json;
      res.write(
        jsonEncode({
          'id': id,
          'object': 'text_completion',
          'created': created,
          'model': modelId,
          'choices': [
            {'text': sb.toString(), 'index': 0, 'finish_reason': 'stop'},
          ],
        }),
      );
      await res.close();
    }
  }

  Future<void> _chatCompletions(HttpRequest req, HttpResponse res) async {
    final raw = await utf8.decoder.bind(req).join();
    dynamic body;
    try {
      body = jsonDecode(raw);
    } catch (_) {
      body = null;
    }
    if (body is! Map) {
      res.statusCode = 400;
      res.headers.contentType = ContentType.json;
      res.write(
        jsonEncode({
          'error': {'message': 'Body JSON obyekti olmalıdır', 'type': 'invalid_request_error'},
        }),
      );
      await res.close();
      return;
    }

    final msgs = _withDefaultSystem(_parseMessages(body['messages']));
    if (msgs.isEmpty) {
      res.statusCode = 400;
      res.headers.contentType = ContentType.json;
      res.write(
        jsonEncode({
          'error': {'message': 'messages boş ola bilməz', 'type': 'invalid_request_error'},
        }),
      );
      await res.close();
      return;
    }

    final stream = body['stream'] == true;
    final temperature = (body['temperature'] as num?)?.toDouble();
    final maxTokens =
        (body['max_tokens'] as num?)?.toInt() ??
        (body['max_completion_tokens'] as num?)?.toInt();
    final modelId = (body['model'] as String?)?.trim().isNotEmpty == true
        ? body['model'].toString().trim()
        : _modelId();
    final id = 'chatcmpl-${DateTime.now().microsecondsSinceEpoch}';
    final created = DateTime.now().millisecondsSinceEpoch ~/ 1000;

    final pieces = chat.apiStream(
      msgs,
      temperature: temperature,
      maxTokens: maxTokens,
    );

    if (stream) {
      res.statusCode = 200;
      res.headers.set('Content-Type', 'text/event-stream; charset=utf-8');
      res.headers.set('Cache-Control', 'no-cache');
      res.bufferOutput = false;
      try {
        await for (final piece in pieces) {
          final chunk = {
            'id': id,
            'object': 'chat.completion.chunk',
            'created': created,
            'model': modelId,
            'choices': [
              {
                'index': 0,
                'delta': {'content': piece},
                'finish_reason': null,
              },
            ],
          };
          res.write('data: ${jsonEncode(chunk)}\n\n');
          await res.flush();
        }
        res.write(
          'data: ${jsonEncode({
            'id': id,
            'object': 'chat.completion.chunk',
            'created': created,
            'model': modelId,
            'choices': [
              {'index': 0, 'delta': <String, Object?>{}, 'finish_reason': 'stop'},
            ],
          })}\n\n',
        );
        res.write('data: [DONE]\n\n');
      } catch (e) {
        final err = jsonEncode({
          'error': {'message': e.toString(), 'type': 'server_error'},
        });
        res.write('data: $err\n\n');
      }
      await res.close();
    } else {
      final sb = StringBuffer();
      var piecesCount = 0;
      try {
        await for (final piece in pieces) {
          sb.write(piece);
          piecesCount++;
        }
      } catch (e) {
        res.statusCode = e.toString().contains('No local model') || e.toString().contains('busy')
            ? HttpStatus.serviceUnavailable
            : HttpStatus.internalServerError;
        res.headers.contentType = ContentType.json;
        res.write(
          jsonEncode({
            'error': {'message': e.toString(), 'type': 'server_error'},
          }),
        );
        await res.close();
        return;
      }
      res.statusCode = 200;
      res.headers.contentType = ContentType.json;
      res.write(
        jsonEncode({
          'id': id,
          'object': 'chat.completion',
          'created': created,
          'model': modelId,
          'choices': [
            {
              'index': 0,
              'message': {'role': 'assistant', 'content': sb.toString()},
              'finish_reason': 'stop',
            },
          ],
          'usage': {
            'prompt_tokens': msgs.length,
            'completion_tokens': piecesCount,
            'total_tokens': msgs.length + piecesCount,
          },
        }),
      );
      await res.close();
    }
  }
}

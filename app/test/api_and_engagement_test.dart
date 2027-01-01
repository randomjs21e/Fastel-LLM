// HTTP-level tests for the built-in local OpenAI-compatible API server and
// the remote API client (loopback only, no model required).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fastel_llm/core/api/local_api_server.dart';
import 'package:fastel_llm/core/api/remote_api.dart';
import 'package:fastel_llm/core/catalog/model_store.dart';
import 'package:fastel_llm/core/chat/chat_controller.dart';
import 'package:fastel_llm/core/conversations.dart';
import 'package:fastel_llm/core/platform/app_paths.dart';

Future<(int, String)> _http(String method, String url, {String? body}) async {
  final client = HttpClient();
  try {
    final req = await client.openUrl(method, Uri.parse(url));
    if (body != null) {
      req.headers.set('Content-Type', 'application/json');
      req.add(utf8.encode(body));
    }
    final resp = await req.close();
    final text = await resp.transform(utf8.decoder).join();
    return (resp.statusCode, text);
  } finally {
    client.close(force: true);
  }
}

void main() {
  test('local API server serves health/models and 503 without a model', () async {
    final tmp = Directory.systemTemp.createTempSync('fastel_api_test');
    AppPaths.debugSetDataDir(tmp);
    final chat = ChatController(
      store: ModelStore(),
      conversations: ConversationStore(),
    );
    final server = LocalApiServer(chat);
    final base = await server.start(port: 0);
    expect(server.isRunning, isTrue);
    try {
      final port = server.port!;
      final (hCode, hBody) = await _http('GET', 'http://127.0.0.1:$port/health');
      expect(hCode, 200);
      expect(jsonDecode(hBody)['status'], 'ok');

      final (mCode, mBody) = await _http('GET', '$base/models');
      expect(mCode, 200);
      final models = (jsonDecode(mBody)['data'] as List);
      expect(models, isNotEmpty);
      expect((models.first as Map)['id'], isNotEmpty);

      // Ollama-native compatibility endpoints (Open WebUI "Ollama" mode).
      final (tCode, tBody) = await _http('GET', 'http://127.0.0.1:$port/api/tags');
      expect(tCode, 200);
      expect((jsonDecode(tBody)['models'] as List), isNotEmpty);
      final (vCode, vBody) = await _http('GET', 'http://127.0.0.1:$port/api/version');
      expect(vCode, 200);
      expect(vBody, contains('fastel'));
      final (ocCode, _) = await _http(
        'POST',
        'http://127.0.0.1:$port/api/chat',
        body: jsonEncode({
          'stream': false,
          'messages': [
            {'role': 'user', 'content': 'Salam'},
          ],
        }),
      );
      expect(ocCode, 503);
      final (compCode, _) = await _http(
        'POST',
        '$base/completions',
        body: jsonEncode({'prompt': 'Salam'}),
      );
      expect(compCode, 503);

      // RemoteApi.listModels parses the same endpoint (client <-> server loop).
      final ids = await RemoteApi.listModels('http://127.0.0.1:$port/v1', '');
      expect(ids, isNotEmpty);

      // Without a loaded model chat completion returns a JSON error (503).
      final (cCode, cBody) = await _http(
        'POST',
        '$base/chat/completions',
        body: jsonEncode({
          'messages': [
            {'role': 'user', 'content': 'Salam'},
          ],
        }),
      );
      expect(cCode, 503);
      expect(cBody, contains('error'));
    } finally {
      await server.stop();
      chat.dispose();
      tmp.deleteSync(recursive: true);
    }
  });

  test('ModelStore.downloadFromUrl downloads a GGUF from a link into models dir', () async {
    final tmp = Directory.systemTemp.createTempSync('fastel_dl_test');
    AppPaths.debugSetDataDir(tmp);
    final payload = List<int>.generate(8192, (i) => i % 251);
    final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    srv.listen((req) async {
      req.response.headers.set('Content-Type', 'application/octet-stream');
      req.response.contentLength = payload.length;
      req.response.add(payload);
      await req.response.close();
    });
    try {
      final store = ModelStore();
      var progressCalls = 0;
      final model = await store.downloadFromUrl(
        'http://127.0.0.1:${srv.port}/My-Test-Model-Q4_K_M.gguf',
        displayName: 'Mənim Test Modelim',
        onProgress: (_, _) => progressCalls++,
      );
      expect(model.fileName, 'My-Test-Model-Q4_K_M.gguf');
      expect(model.displayName, 'Mənim Test Modelim');
      expect(model.bytes, payload.length);
      expect(model.file.existsSync(), isTrue);
      expect(model.file.readAsBytesSync().length, payload.length);
      expect(store.models.any((m) => m.fileName == model.fileName), isTrue);
      expect(progressCalls, greaterThan(0));
    } finally {
      await srv.close(force: true);
      tmp.deleteSync(recursive: true);
    }
  });

  test('RemoteApi.streamChat parses SSE deltas from a compatible server', () async {
    final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    srv.listen((req) async {
      req.response.headers.set('Content-Type', 'text/event-stream; charset=utf-8');
      req.response.write(
        'data: ${jsonEncode({
          'choices': [
            {'delta': {'content': 'Salam'}},
          ],
        })}\n\n',
      );
      req.response.write(
        'data: ${jsonEncode({
          'choices': [
            {'delta': {'content': ' dünya'}},
          ],
        })}\n\n',
      );
      req.response.write('data: [DONE]\n\n');
      await req.response.close();
    });
    try {
      final pieces = await RemoteApi.streamChat(
        baseUrl: 'http://127.0.0.1:${srv.port}/v1',
        model: 'test-model',
        messages: [
          {'role': 'user', 'content': 'salam'},
        ],
      ).toList();
      expect(pieces.join(), 'Salam dünya');
    } finally {
      await srv.close(force: true);
    }
  });

  test('RemoteApi speaks the Fastel Server format (alias ids + usage SSE chunks)', () async {
    final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    srv.listen((req) async {
      if (req.uri.path == '/v1/models') {
        req.response.headers.set('Content-Type', 'application/json');
        req.response.write(
          jsonEncode({
            'object': 'list',
            'data': [
              {
                'id': 'qwen3-30b-a3b',
                'object': 'model',
                'created': 0,
                'owned_by': 'fastel',
              },
            ],
          }),
        );
        await req.response.close();
        return;
      }
      // Chat SSE: normal delta, usage-only chunk (choices empty), final delta.
      req.response.headers.set(
        'Content-Type',
        'text/event-stream; charset=utf-8',
      );
      req.response.write(
        'data: ${jsonEncode({
          'id': 'chatcmpl-1',
          'object': 'chat.completion.chunk',
          'model': 'qwen3-30b-a3b',
          'choices': [
            {
              'index': 0,
              'delta': {'content': 'Salam'},
            },
          ],
        })}\n\n',
      );
      req.response.write(
        'data: ${jsonEncode({
          'id': 'chatcmpl-1',
          'object': 'chat.completion.chunk',
          'model': 'qwen3-30b-a3b',
          'choices': <Object>[],
          'usage': {
            'prompt_tokens': 5,
            'completion_tokens': 2,
            'total_tokens': 7,
          },
        })}\n\n',
      );
      req.response.write(
        'data: ${jsonEncode({
          'id': 'chatcmpl-1',
          'object': 'chat.completion.chunk',
          'model': 'qwen3-30b-a3b',
          'choices': [
            {
              'index': 0,
              'delta': {'content': ' dünya'},
            },
          ],
        })}\n\n',
      );
      req.response.write('data: [DONE]\n\n');
      await req.response.close();
    });
    try {
      final ids = await RemoteApi.listModels(
        'http://127.0.0.1:${srv.port}/v1',
        'fastel',
      );
      expect(ids, ['qwen3-30b-a3b']);
      final pieces = await RemoteApi.streamChat(
        baseUrl: 'http://127.0.0.1:${srv.port}/v1',
        apiKey: 'fastel',
        model: 'qwen3-30b-a3b',
        messages: [
          {'role': 'user', 'content': 'salam'},
        ],
      ).toList();
      expect(pieces.join(), 'Salam dünya');
    } finally {
      await srv.close(force: true);
    }
  });
}

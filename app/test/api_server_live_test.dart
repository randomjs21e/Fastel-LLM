// End-to-end live test of the local OpenAI-compatible API server + remote
// client against a real local model. Skipped unless FASTEL_LIVE=1.
// Run from app/ (AC power, model file in D:\Fastel\models, fastel_core.dll in PATH):
//   set FASTEL_LIVE=1
//   flutter test test/api_server_live_test.dart
// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fastel_core/fastel_core.dart';
import 'package:fastel_llm/core/api/local_api_server.dart';
import 'package:fastel_llm/core/api/remote_api.dart';
import 'package:fastel_llm/core/app_state.dart';
import 'package:fastel_llm/core/benchmarks.dart';
import 'package:fastel_llm/core/catalog/catalog.dart';
import 'package:fastel_llm/core/catalog/downloads.dart';
import 'package:fastel_llm/core/catalog/model_store.dart';
import 'package:fastel_llm/core/chat/chat_controller.dart';
import 'package:fastel_llm/core/conversations.dart';
import 'package:fastel_llm/core/platform/app_paths.dart';
import 'package:fastel_llm/core/settings/app_settings.dart';
import 'package:fastel_llm/core/tools/mcp_client.dart';
import 'package:fastel_llm/core/tools/tools_store.dart';

Future<(int, String)> _post(String url, String body) async {
  final client = HttpClient();
  try {
    final req = await client.postUrl(Uri.parse(url));
    req.headers.set('Content-Type', 'application/json');
    req.add(utf8.encode(body));
    final resp = await req.close();
    return (resp.statusCode, await resp.transform(utf8.decoder).join());
  } finally {
    client.close(force: true);
  }
}

Future<(int, String)> _get(String url) async {
  final client = HttpClient();
  try {
    final req = await client.getUrl(Uri.parse(url));
    final resp = await req.close();
    return (resp.statusCode, await resp.transform(utf8.decoder).join());
  } finally {
    client.close(force: true);
  }
}

void main() {
  test(
    'LIVE: local API server + remote ChatController against real model',
    () async {
      final gguf = Platform.environment['FASTEL_LIVE_MODEL'] ??
          'D:\\Fastel\\models\\${ModelStore.gemma4E2bFile}';
      final tmp = Directory.systemTemp.createTempSync('fastel_api_live_');
      AppPaths.debugSetDataDir(tmp);
      final f = File(gguf);
      final fileName = f.uri.pathSegments.last;
      final model = InstalledModel(
        fileName: fileName,
        displayName: ModelStore.canonicalName(fileName, fileName),
        repoId: '',
        quant: Fit.parseQuant(fileName),
        bytes: f.lengthSync(),
        addedAt: DateTime.now(),
        dirPath: f.parent.path,
      );
      final store = ModelStore();
      await store.add(model);
      final chat = ChatController(
        store: store,
        conversations: ConversationStore(),
      )..configure(
          config: const EngineConfig(contextLength: 4096, specNgram: 0),
          sampling: const SamplingParams(temperature: 0.0, maxTokens: 80),
          systemPrompt: AppSettings.defaultPersonaPrompt,
          thinkingEnabled: false,
        );
      print('Loading model...');
      await chat.load(model);
      expect(chat.isLoaded, isTrue, reason: chat.error ?? 'load failed');

      final server = LocalApiServer(chat);
      final base = await server.start(port: 11435);
      print('API server: $base');
      try {
        final (hc, hb) = await _get('http://127.0.0.1:${server.port}/health');
        expect(hc, 200);
        expect(hb, contains('FastelCore'));

        final (mc, mb) = await _get('$base/models');
        expect(mc, 200);
        expect(mb, contains(fileName));

        final (nc, nb) = await _post(
          '$base/chat/completions',
          jsonEncode({
            'messages': [
              {'role': 'user', 'content': 'Sən kimsən?'},
            ],
            'temperature': 0.0,
            'max_tokens': 80,
          }),
        );
        expect(nc, 200);
        final nonStream =
            (((jsonDecode(nb)['choices'] as List).first as Map)['message']
                as Map)['content'] as String;
        print('POST non-stream -> "${nonStream.trim()}"');
        expect(nonStream, contains('Fastel'));

        final (sc, sb) = await _post(
          '$base/chat/completions',
          jsonEncode({
            'messages': [
              {'role': 'user', 'content': 'Sən kimsən?'},
            ],
            'stream': true,
            'temperature': 0.0,
            'max_tokens': 80,
          }),
        );
        expect(sc, 200);
        final streamText = StringBuffer();
        for (final line in sb.split('\n')) {
          final l = line.trim();
          if (!l.startsWith('data:')) continue;
          final data = l.substring(5).trim();
          if (data == '[DONE]') break;
          try {
            final j = jsonDecode(data);
            final c =
                (((j['choices'] as List).first as Map)['delta'] as Map)['content'];
            if (c != null) streamText.write(c);
          } catch (_) {}
        }
        print('POST stream -> "${streamText.toString().trim()}"');
        expect(streamText.toString(), contains('Fastel'));
        expect(sb, contains('[DONE]'));

        // RemoteApi client against our own server (loopback).
        final ids = await RemoteApi.listModels(
          'http://127.0.0.1:${server.port}/v1',
          '',
        );
        expect(ids, isNotEmpty);
        final clientText = (await RemoteApi.streamChat(
          baseUrl: 'http://127.0.0.1:${server.port}/v1',
          model: ids.first,
          messages: [
            {'role': 'user', 'content': 'Sən kimsən?'},
          ],
          temperature: 0.0,
        ).toList())
            .join();
        print('RemoteApi.streamChat -> "${clientText.trim()}"');
        expect(clientText, contains('Fastel'));

        // Full AppState + ChatController remote path (what the Models UI calls).
        final chat2 = ChatController(
          store: ModelStore(),
          conversations: ConversationStore(),
        );
        final state = AppState(
          settings: AppSettings.defaults(),
          device: await FastelEngine.deviceInfo(),
          store: ModelStore(),
          downloads: DownloadManager(store: store),
          chat: chat2,
          benchmarks: BenchmarkStore(),
          tools: ToolsStore(),
          mcp: McpManager(),
        );
        final ep = RemoteEndpoint(
          id: 'self-api',
          label: 'Self API test',
          baseUrl: base,
          model: model.fileName,
        );
        await state.saveApiEndpoint(ep);
        await state.connectRemoteEndpoint(ep);
        expect(chat2.isRemote, isTrue);
        await chat2.send('Sən kimsən?');
        var waited = 0;
        while (chat2.isGenerating && waited < 30000) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          waited += 100;
        }
        final reply = chat2.turns.isNotEmpty ? chat2.turns.last.text.trim() : '';
        print('UI-STYLE REMOTE CHAT -> "$reply"');
        expect(reply, contains('Fastel'));
        state.dispose();
        chat2.dispose();
        print('API_SERVER_LIVE_PASS');
      } finally {
        await server.stop();
        await chat.unload();
        chat.dispose();
        try {
          tmp.deleteSync(recursive: true);
        } catch (_) {}
      }
    },
    skip: Platform.environment['FASTEL_LIVE'] != '1',
    timeout: const Timeout(Duration(minutes: 4)),
  );
}

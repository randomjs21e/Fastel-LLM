import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fastel_llm/core/tools/mcp_client.dart';

void main() {
  test(
    'McpSession HTTP performs handshake, lists and calls tools',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final calls = <String>[];
      final sub = server.listen((req) async {
        final body = await utf8.decoder.bind(req).join();
        if (req.method == 'POST') {
          final msg = jsonDecode(body) as Map<String, dynamic>;
          final method = msg['method'] as String?;
          calls.add(method ?? '');
          if (msg.containsKey('id')) {
            Map<String, dynamic> result = {};
            if (method == 'initialize') {
              result = {
                'protocolVersion': '2025-06-18',
                'capabilities': {'tools': {}}
              };
            } else if (method == 'tools/list') {
              result = {
                'tools': [
                  {
                    'name': 'ping',
                    'description': 'Ping test',
                    'inputSchema': {'type': 'object'}
                  }
                ]
              };
            } else if (method == 'tools/call') {
              result = {
                'content': [
                  {
                    'type': 'text',
                    'text': 'pong:${msg['params']['arguments']['x']}'
                  }
                ]
              };
            }
            req.response.statusCode = 200;
            req.response.headers.contentType = ContentType.json;
            req.response.write(jsonEncode({'jsonrpc': '2.0', 'id': msg['id'], 'result': result}));
            await req.response.close();
            return;
          }
        }
        req.response.statusCode = 202;
        await req.response.close();
      });

      try {
        final session = McpSession(McpServerConfig(
          id: 'test',
          name: 'Local Test',
          transport: 'http',
          url: 'http://127.0.0.1:${server.port}/mcp',
        ));
        await session.start();
        final tools = await session.listTools();
        expect(tools.length, 1);
        expect(tools.first['name'], 'ping');
        final out = await session.callTool('ping', {'x': 42});
        expect(out, 'pong:42');
        expect(calls, contains('initialize'));
        expect(calls, contains('tools/list'));
        expect(calls, contains('tools/call'));
        await session.dispose();
      } finally {
        await sub.cancel();
        await server.close(force: true);
      }
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );
}

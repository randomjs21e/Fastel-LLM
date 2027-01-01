import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fastel_llm/core/agent_tools.dart';
import 'package:fastel_llm/core/conversations.dart';
import 'package:fastel_llm/core/tools/math_eval.dart';
import 'package:fastel_llm/core/tools/mcp_client.dart';
import 'package:fastel_llm/core/tools/tools_store.dart';

void main() {
  test('evaluateMath handles precedence, functions and errors', () {
    expect(evaluateMath('2 + 3 * 4'), 14);
    expect(evaluateMath('(2 + 3) * 4'), 20);
    expect(evaluateMath('2 ^ 3 ^ 2'), 512);
    expect(evaluateMath('sqrt(16) + abs(-3)'), 7);
    expect(evaluateMath('17 % 5'), 2);
    expect(formatMathResult(evaluateMath('1.5 + 1.5')), '3');
    expect(() => evaluateMath('1 / 0'), throwsA(isA<MathEvalException>()));
    expect(() => evaluateMath('sqrt(-1)'), throwsA(isA<MathEvalException>()));
    expect(() => evaluateMath('(2 + 3'), throwsA(isA<MathEvalException>()));
  });

  test('convertUnit handles groups and temperature offsets', () {
    expect(convertUnit(1, 'km', 'm'), 1000);
    expect(convertUnit(0, 'c', 'f'), 32);
    expect(convertUnit(100, 'c', 'f'), 212);
    expect(convertUnit(1, 'gb', 'mb'), 1024);
    expect(convertUnit(1, 'km', 'kg'), isNull);
    expect(convertUnit(1, 'unknown', 'm'), isNull);
  });

  test('ToolsStore persists tasks and notes to JSON', () async {
    final base = Directory(r'D:\temp');
    final dir = await Directory(
      '${base.existsSync() ? base.path : Directory.systemTemp.path}/fastel_tools_test_${DateTime.now().microsecondsSinceEpoch}',
    ).create(recursive: true);
    try {
      final s = ToolsStore(storageDir: dir);
      final t = await s.addTask('Süd al', due: 'sabah');
      await s.addNote('Bakı səfəri', 'Bilet və pasport');
      expect(s.activeTaskCount, 1);
      expect(await s.toggleTask(t.id), true);
      expect(s.tasks.single.done, true);

      final s2 = ToolsStore(storageDir: dir);
      await s2.load();
      expect(s2.tasks.length, 1);
      expect(s2.tasks.first.title, 'Süd al');
      expect(s2.searchNotes('pasport').length, 1);
      expect(await s2.deleteNote('Bakı səfəri'), true);
      expect(s2.notes, isEmpty);
    } finally {
      if (await dir.exists()) await dir.delete(recursive: true);
    }
  });

  test('AgentTools.extractToolCall parses Qwen tags, fences and JSON', () {
    final a = AgentTools.extractToolCall('<tool_call>{"name": "calculator", "arguments": {"expression": "2+2"}}</tool_call>');
    expect(a, isNotNull);
    expect(a!['tool'], 'calculator');
    expect((a['args'] as Map)['expression'], '2+2');

    final b = AgentTools.extractToolCall('```json\n{"tool": "task_add", "args": {"title": "Sınaq"}}\n```');
    expect(b!['tool'], 'task_add');

    final c = AgentTools.extractToolCall('{"tool":"note_add","args":"{\\"title\\":\\"A\\",\\"content\\":\\"B\\"}"}');
    expect((c!['args'] as Map)['title'], 'A');

    // Some checkpoints emit the tool name as the single top-level key.
    final d = AgentTools.extractToolCall(
      '{"write_file":{"path":"salam_fastel.txt","content":"Azərbaycan süni intellekt"}}',
    );
    expect(d, isNotNull);
    expect(d!['tool'], 'write_file');
    expect((d['args'] as Map)['path'], 'salam_fastel.txt');
    expect((d['args'] as Map)['content'], 'Azərbaycan süni intellekt');

    expect(AgentTools.extractToolCall('{"answer": 42}'), isNull);
    expect(AgentTools.extractToolCall('Salam, necəsən?'), isNull);

    final cleaned = AgentTools.stripToolBlocks('İcra etdim:\n<tool_call>{"name":"x","arguments":{}}</tool_call>');
    expect(cleaned.contains('tool_call'), isFalse);
  });

  test('AgentTools execute math/notes/tasks and sandbox containment', () async {
    final base = Directory(r'D:\temp');
    final tmp = await Directory(
      '${base.existsSync() ? base.path : Directory.systemTemp.path}/fastel_agent_test_${DateTime.now().microsecondsSinceEpoch}',
    ).create(recursive: true);
    final store = ToolsStore(storageDir: tmp);
    AgentTools.toolsStore = store;
    AgentTools.debugSandboxDir = '${tmp.path}${Platform.pathSeparator}sandbox';
    try {
      final calc = await AgentTools.execute('calculator', {'expression': '(12*4)+8'});
      expect(calc.ok, isTrue);
      expect(calc.output.contains('56'), isTrue);

      final conv = await AgentTools.execute('unit_convert', {'value': 1, 'from': 'm', 'to': 'cm'});
      expect(conv.ok, isTrue);

      final nAdd = await AgentTools.execute('note_add', {'title': 'Agent qeydi', 'content': 'Salam'});
      expect(nAdd.ok, isTrue);
      final nList = await AgentTools.execute('note_list', {'query': 'Salam'});
      expect(nList.output.contains('Agent qeydi'), isTrue);

      final tAdd = await AgentTools.execute('task_add', {'title': 'Çay iç'});
      expect(tAdd.ok, isTrue);
      final tList = await AgentTools.execute('task_list', {});
      expect(tList.output.contains('Çay iç'), isTrue);

      final okWrite = await AgentTools.execute('write_file', {'path': 'salam.txt', 'content': 'Salam dünya'});
      expect(okWrite.ok, isTrue, reason: okWrite.output);
      final okRead = await AgentTools.execute('read_file', {'path': 'salam.txt'});
      expect(okRead.ok, isTrue);
      expect(okRead.output.contains('Salam dünya'), isTrue);

      final badWrite = await AgentTools.execute('write_file', {'path': '../escape.txt', 'content': 'x'});
      expect(badWrite.ok, isFalse);
    } finally {
      AgentTools.debugSandboxDir = null;
      AgentTools.toolsStore = null;
      if (await tmp.exists()) await tmp.delete(recursive: true);
    }
  });

  test('Conversation serializes pinned flag and tool trace', () {
    final c = Conversation(
      id: '1',
      title: 'Test',
      modelName: 'M',
      modelFileName: 'm.gguf',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026, 1, 2),
      pinned: true,
      turns: const [
        StoredTurn(role: 'user', text: 'Hava necədir?'),
        StoredTurn(
          role: 'assistant',
          text: 'Yağışlıdır.',
          toolTrace: [ToolTraceRecord(tool: 'weather', argsJson: '{"city":"Bakı"}', ok: true, output: 'Yağış', durationMs: 120)],
        ),
      ],
    );
    final back = Conversation.fromJson(jsonDecode(jsonEncode(c.toJson())) as Map<String, Object?>);
    expect(back.pinned, isTrue);
    expect(back.turns[1].toolTrace.first.tool, 'weather');
    expect(back.toMarkdown(), contains('## İstifadəçi'));
  });

  test('McpServerConfig roundtrips JSON', () {
    final cfg = McpServerConfig(
      id: 'x1',
      name: 'Test MCP',
      transport: 'http',
      url: 'http://127.0.0.1:8000/mcp',
    );
    final back = McpServerConfig.fromJson(cfg.toJson());
    expect(back.url, cfg.url);
    expect(back.transport, 'http');
  });
}

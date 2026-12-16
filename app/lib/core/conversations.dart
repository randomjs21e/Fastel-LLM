import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'platform/app_paths.dart';

/// One persisted message in a conversation.
class StoredTurn {
  const StoredTurn({required this.role, required this.text});
  final String role;
  final String text;

  Map<String, Object?> toJson() => {'role': role, 'text': text};

  factory StoredTurn.fromJson(Map<String, Object?> json) => StoredTurn(
        role: json['role'] as String? ?? 'user',
        text: json['text'] as String? ?? '',
      );
}

/// A saved chat shown in the sidebar history.
class Conversation {
  const Conversation({
    required this.id,
    required this.title,
    required this.modelName,
    required this.modelFileName,
    required this.createdAt,
    required this.updatedAt,
    required this.turns,
  });

  final String id;
  final String title;
  final String modelName;
  final String modelFileName;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<StoredTurn> turns;

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'modelName': modelName,
        'modelFileName': modelFileName,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'turns': turns.map((t) => t.toJson()).toList(growable: false),
      };

  factory Conversation.fromJson(Map<String, Object?> json) {
    final rawTurns = json['turns'];
    final turns = <StoredTurn>[];
    if (rawTurns is List) {
      for (final item in rawTurns.whereType<Map<Object?, Object?>>()) {
        turns.add(StoredTurn.fromJson(item.cast<String, Object?>()));
      }
    }
    final now = DateTime.now();
    return Conversation(
      id: json['id'] as String? ?? now.microsecondsSinceEpoch.toString(),
      title: json['title'] as String? ?? 'Söhbət',
      modelName: json['modelName'] as String? ?? 'Model',
      modelFileName: json['modelFileName'] as String? ?? '',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? now,
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? now,
      turns: turns,
    );
  }
}

/// Persists chat history in `%APPDATA%/Fastel/chats/conversations.json`.
class ConversationStore extends ChangeNotifier {
  final List<Conversation> _items = [];

  List<Conversation> get conversations {
    final sorted = List<Conversation>.from(_items)
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return List.unmodifiable(sorted);
  }

  Conversation? byId(String id) {
    for (final c in _items) {
      if (c.id == id) return c;
    }
    return null;
  }

  File get _file =>
      File('${AppPaths.chatsDir.path}${Platform.pathSeparator}conversations.json');

  Future<void> load() async {
    _items.clear();
    try {
      if (await _file.exists()) {
        final raw = jsonDecode(await _file.readAsString());
        if (raw is List) {
          for (final item in raw.whereType<Map<Object?, Object?>>()) {
            _items.add(Conversation.fromJson(item.cast<String, Object?>()));
          }
        }
      }
    } catch (_) {
      // A corrupt history file must never block startup.
    }
    notifyListeners();
  }

  Future<void> upsert(Conversation conversation) async {
    final i = _items.indexWhere((c) => c.id == conversation.id);
    if (i >= 0) {
      _items[i] = conversation;
    } else {
      _items.add(conversation);
    }
    // Keep the most recent 100 conversations.
    if (_items.length > 100) {
      _items.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      _items.removeRange(100, _items.length);
    }
    notifyListeners();
    await _save();
  }

  Future<void> remove(String id) async {
    _items.removeWhere((c) => c.id == id);
    notifyListeners();
    await _save();
  }

  Future<void> _save() async {
    try {
      await AppPaths.chatsDir.create(recursive: true);
      await _file.writeAsString(jsonEncode(
        _items.map((c) => c.toJson()).toList(growable: false),
      ));
    } on FileSystemException {
      // Best effort; chat still works in memory.
    }
  }
}

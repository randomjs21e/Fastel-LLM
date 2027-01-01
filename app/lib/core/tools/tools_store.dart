import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../platform/app_paths.dart';

class AgentTaskItem {
  AgentTaskItem({
    required this.id,
    required this.title,
    this.due = '',
    this.done = false,
    required this.createdAt,
  });

  final String id;
  String title;
  String due;
  bool done;
  final DateTime createdAt;

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'due': due,
        'done': done,
        'createdAt': createdAt.toIso8601String(),
      };

  factory AgentTaskItem.fromJson(Map<String, Object?> json) => AgentTaskItem(
        id: json['id'] as String? ?? DateTime.now().microsecondsSinceEpoch.toString(),
        title: json['title'] as String? ?? '',
        due: json['due'] as String? ?? '',
        done: json['done'] as bool? ?? false,
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
      );
}

class AgentNoteItem {
  AgentNoteItem({
    required this.id,
    required this.title,
    required this.body,
    required this.updatedAt,
  });

  final String id;
  String title;
  String body;
  DateTime updatedAt;

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'body': body,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory AgentNoteItem.fromJson(Map<String, Object?> json) => AgentNoteItem(
        id: json['id'] as String? ?? DateTime.now().microsecondsSinceEpoch.toString(),
        title: json['title'] as String? ?? '',
        body: json['body'] as String? ?? '',
        updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? DateTime.now(),
      );
}

/// Shared store for user Tasks and Notes, visible both in the Tools UI tab and
/// to the agent through note_*/task_* tools. Persisted as JSON in app data dir.
class ToolsStore extends ChangeNotifier {
  ToolsStore({Directory? storageDir}) : _overrideDir = storageDir;

  final Directory? _overrideDir;
  final List<AgentTaskItem> _tasks = [];
  final List<AgentNoteItem> _notes = [];

  List<AgentTaskItem> get tasks {
    final list = List<AgentTaskItem>.from(_tasks)
      ..sort((a, b) {
        if (a.done != b.done) return a.done ? 1 : -1;
        return b.createdAt.compareTo(a.createdAt);
      });
    return List.unmodifiable(list);
  }

  List<AgentNoteItem> get notes {
    final list = List<AgentNoteItem>.from(_notes)
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return List.unmodifiable(list);
  }

  int get activeTaskCount => _tasks.where((t) => !t.done).length;

  Directory get _dir {
    if (_overrideDir != null) return _overrideDir;
    try {
      return AppPaths.dataDir;
    } catch (_) {
      return Directory.systemTemp;
    }
  }

  File get _tasksFile => File('${_dir.path}${Platform.pathSeparator}tools_tasks.json');
  File get _notesFile => File('${_dir.path}${Platform.pathSeparator}tools_notes.json');

  Future<void> load() async {
    try {
      await _dir.create(recursive: true);
      if (await _tasksFile.exists()) {
        final raw = jsonDecode(await _tasksFile.readAsString());
        if (raw is List) {
          _tasks.addAll(raw
              .whereType<Map<Object?, Object?>>()
              .map((m) => AgentTaskItem.fromJson(m.cast<String, Object?>())));
        }
      }
      if (await _notesFile.exists()) {
        final raw = jsonDecode(await _notesFile.readAsString());
        if (raw is List) {
          _notes.addAll(raw
              .whereType<Map<Object?, Object?>>()
              .map((m) => AgentNoteItem.fromJson(m.cast<String, Object?>())));
        }
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<AgentTaskItem> addTask(String title, {String due = ''}) async {
    final item = AgentTaskItem(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      title: title.trim(),
      due: due.trim(),
      createdAt: DateTime.now(),
    );
    _tasks.add(item);
    notifyListeners();
    await _saveTasks();
    return item;
  }

  Future<bool> toggleTask(String idOrQuery) async {
    final q = idOrQuery.toLowerCase().trim();
    final idx = _tasks.indexWhere((t) => t.id == idOrQuery);
    final target = idx >= 0
        ? _tasks[idx]
        : _firstWhereOrNull(_tasks, (t) => t.title.toLowerCase().contains(q));
    if (target == null) return false;
    target.done = !target.done;
    notifyListeners();
    await _saveTasks();
    return true;
  }

  Future<bool> deleteTask(String idOrQuery) async {
    final q = idOrQuery.toLowerCase().trim();
    final before = _tasks.length;
    _tasks.removeWhere((t) => t.id == idOrQuery || t.title.toLowerCase().contains(q));
    final changed = _tasks.length != before;
    if (changed) {
      notifyListeners();
      await _saveTasks();
    }
    return changed;
  }

  Future<void> clearDoneTasks() async {
    _tasks.removeWhere((t) => t.done);
    notifyListeners();
    await _saveTasks();
  }

  Future<AgentNoteItem> addNote(String title, String body) async {
    final now = DateTime.now();
    final item = AgentNoteItem(
      id: now.microsecondsSinceEpoch.toString(),
      title: title.trim().isEmpty ? 'Qeyd' : title.trim(),
      body: body.trim(),
      updatedAt: now,
    );
    _notes.add(item);
    notifyListeners();
    await _saveNotes();
    return item;
  }

  Future<bool> updateNote(String id, {String? title, String? body}) async {
    final idx = _notes.indexWhere((n) => n.id == id);
    if (idx < 0) return false;
    final n = _notes[idx];
    if (title != null) n.title = title.trim().isEmpty ? n.title : title.trim();
    if (body != null) n.body = body;
    n.updatedAt = DateTime.now();
    notifyListeners();
    await _saveNotes();
    return true;
  }

  Future<bool> deleteNote(String idOrTitle) async {
    final q = idOrTitle.toLowerCase().trim();
    final before = _notes.length;
    _notes.removeWhere((n) => n.id == idOrTitle || n.title.toLowerCase() == q);
    final changed = _notes.length != before;
    if (changed) {
      notifyListeners();
      await _saveNotes();
    }
    return changed;
  }

  List<AgentNoteItem> searchNotes(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return notes;
    return notes
        .where((n) => n.title.toLowerCase().contains(q) || n.body.toLowerCase().contains(q))
        .toList(growable: false);
  }

  static T? _firstWhereOrNull<T>(Iterable<T> items, bool Function(T) test) {
    for (final item in items) {
      if (test(item)) return item;
    }
    return null;
  }

  Future<void> _saveTasks() async {
    try {
      await _dir.create(recursive: true);
      await _tasksFile.writeAsString(jsonEncode(_tasks.map((t) => t.toJson()).toList()));
    } catch (_) {}
  }

  Future<void> _saveNotes() async {
    try {
      await _dir.create(recursive: true);
      await _notesFile.writeAsString(jsonEncode(_notes.map((n) => n.toJson()).toList()));
    } catch (_) {}
  }
}

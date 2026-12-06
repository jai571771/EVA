import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import 'package:eva/models/eva_task.dart';

abstract class TaskRepository {
  static Future<TaskRepository> create({required String accountId}) async {
    if (Platform.isAndroid || Platform.isIOS) {
      try {
        final repository = SqliteTaskRepository(accountId: accountId);
        await repository._initialize();
        return repository;
      } catch (_) {
        return MemoryTaskRepository(accountId: accountId);
      }
    }
    return MemoryTaskRepository(accountId: accountId);
  }

  String get accountId;

  Future<List<EvaTask>> loadTasks();

  Future<void> seedTasks(List<EvaTask> tasks);

  Future<void> saveTask(EvaTask task);

  Future<void> deleteTask(EvaTask task);

  Future<int> pendingSyncCount();
}

class MemoryTaskRepository implements TaskRepository {
  MemoryTaskRepository({required this.accountId});

  @override
  final String accountId;

  final List<EvaTask> _tasks = [];
  int _pendingChanges = 0;

  @override
  Future<List<EvaTask>> loadTasks() async => List.unmodifiable(_tasks);

  @override
  Future<void> seedTasks(List<EvaTask> tasks) async {
    _tasks
      ..clear()
      ..addAll(tasks);
  }

  @override
  Future<void> saveTask(EvaTask task) async {
    final index = _tasks.indexWhere((item) => item.id == task.id);
    if (index == -1) {
      _tasks.add(task);
    } else {
      _tasks[index] = task;
    }
    _pendingChanges++;
  }

  @override
  Future<void> deleteTask(EvaTask task) async {
    _tasks.removeWhere((item) => item.id == task.id);
    _pendingChanges++;
  }

  @override
  Future<int> pendingSyncCount() async => _pendingChanges;
}

class SqliteTaskRepository implements TaskRepository {
  SqliteTaskRepository({required this.accountId});

  @override
  final String accountId;

  late final Future<Database> _database;

  Future<void> _initialize() async {
    _database = _openDatabase();
    await _database;
  }

  Future<Database> _openDatabase() async {
    final databasesPath = await getDatabasesPath();
    final databasePath = path.join(databasesPath, 'eva.db');
    return openDatabase(
      databasePath,
      version: 1,
      onCreate: (database, _) async {
        await database.execute('''
          CREATE TABLE tasks (
            id TEXT NOT NULL,
            account_id TEXT NOT NULL,
            title TEXT NOT NULL,
            notes TEXT NOT NULL,
            due_at INTEGER NOT NULL,
            priority INTEGER NOT NULL,
            reminder_at INTEGER,
            completed INTEGER NOT NULL DEFAULT 0,
            deleted INTEGER NOT NULL DEFAULT 0,
            updated_at INTEGER NOT NULL,
            PRIMARY KEY (account_id, id)
          )
        ''');
        await database.execute('''
          CREATE TABLE sync_queue (
            operation_id TEXT PRIMARY KEY,
            account_id TEXT NOT NULL,
            task_id TEXT NOT NULL,
            operation TEXT NOT NULL,
            created_at INTEGER NOT NULL
          )
        ''');
        await database.execute(
          'CREATE INDEX tasks_account_index ON tasks(account_id, deleted)',
        );
        await database.execute(
          'CREATE INDEX sync_account_index ON sync_queue(account_id, created_at)',
        );
      },
    );
  }

  @override
  Future<List<EvaTask>> loadTasks() async {
    final database = await _database;
    final rows = await database.query(
      'tasks',
      where: 'account_id = ? AND deleted = 0',
      whereArgs: [accountId],
      orderBy: 'due_at ASC',
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  @override
  Future<void> seedTasks(List<EvaTask> tasks) async {
    final database = await _database;
    final batch = database.batch();
    for (final task in tasks) {
      batch.insert(
        'tasks',
        _toRow(task),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  @override
  Future<void> saveTask(EvaTask task) async {
    final database = await _database;
    await database.transaction((transaction) async {
      await transaction.insert(
        'tasks',
        _toRow(task),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await _queueOperation(transaction, task.id, 'upsert');
    });
  }

  @override
  Future<void> deleteTask(EvaTask task) async {
    final database = await _database;
    await database.transaction((transaction) async {
      await transaction.update(
        'tasks',
        {'deleted': 1, 'updated_at': DateTime.now().millisecondsSinceEpoch},
        where: 'account_id = ? AND id = ?',
        whereArgs: [accountId, task.id],
      );
      await _queueOperation(transaction, task.id, 'delete');
    });
  }

  @override
  Future<int> pendingSyncCount() async {
    final database = await _database;
    final result = await database.rawQuery(
      'SELECT COUNT(*) AS count FROM sync_queue WHERE account_id = ?',
      [accountId],
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<void> _queueOperation(
    DatabaseExecutor database,
    String taskId,
    String operation,
  ) async {
    await database.insert('sync_queue', {
      'operation_id': '${DateTime.now().microsecondsSinceEpoch}-$taskId',
      'account_id': accountId,
      'task_id': taskId,
      'operation': operation,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Map<String, Object?> _toRow(EvaTask task) {
    return {
      'id': task.id,
      'account_id': accountId,
      'title': task.title,
      'notes': task.notes,
      'due_at': task.dueDate.millisecondsSinceEpoch,
      'priority': task.priority.index,
      'reminder_at': task.reminder?.millisecondsSinceEpoch,
      'completed': task.completed ? 1 : 0,
      'deleted': 0,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    };
  }

  EvaTask _fromRow(Map<String, Object?> row) {
    return EvaTask(
      id: row['id']! as String,
      title: row['title']! as String,
      notes: row['notes']! as String,
      dueDate: DateTime.fromMillisecondsSinceEpoch(row['due_at']! as int),
      priority: TaskPriority.values[row['priority']! as int],
      reminder: row['reminder_at'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(row['reminder_at']! as int),
      completed: row['completed'] == 1,
    );
  }
}

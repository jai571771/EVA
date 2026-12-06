import 'package:flutter_test/flutter_test.dart';

import 'package:eva/data/task_repository.dart';
import 'package:eva/models/eva_task.dart';

void main() {
  EvaTask task(String id, String title) {
    return EvaTask(id: id, title: title, dueDate: DateTime(2026, 12, 7));
  }

  test('memory repository queues task changes', () async {
    final repository = MemoryTaskRepository(accountId: 'account-a');
    final firstTask = task('one', 'First task');

    await repository.saveTask(firstTask);
    expect(await repository.loadTasks(), [firstTask]);
    expect(await repository.pendingSyncCount(), 1);

    final updatedTask = firstTask.copyWith(completed: true);
    await repository.saveTask(updatedTask);
    expect((await repository.loadTasks()).single.completed, isTrue);
    expect(await repository.pendingSyncCount(), 2);

    await repository.deleteTask(updatedTask);
    expect(await repository.loadTasks(), isEmpty);
    expect(await repository.pendingSyncCount(), 3);
  });

  test('repositories are scoped to their account', () async {
    final firstAccount = MemoryTaskRepository(accountId: 'account-a');
    final secondAccount = MemoryTaskRepository(accountId: 'account-b');

    await firstAccount.saveTask(task('shared-id', 'Private task'));

    expect(await firstAccount.loadTasks(), hasLength(1));
    expect(await secondAccount.loadTasks(), isEmpty);
  });
}

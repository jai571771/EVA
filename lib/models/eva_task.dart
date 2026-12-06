enum TaskPriority { high, medium, low }

class EvaTask {
  EvaTask({
    required this.id,
    required this.title,
    required this.dueDate,
    this.notes = '',
    this.priority = TaskPriority.medium,
    this.reminder,
    this.completed = false,
  });

  final String id;
  final String title;
  final String notes;
  final DateTime dueDate;
  final TaskPriority priority;
  final DateTime? reminder;
  final bool completed;

  EvaTask copyWith({bool? completed}) {
    return EvaTask(
      id: id,
      title: title,
      notes: notes,
      dueDate: dueDate,
      priority: priority,
      reminder: reminder,
      completed: completed ?? this.completed,
    );
  }
}

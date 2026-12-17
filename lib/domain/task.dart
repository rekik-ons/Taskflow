import '../core/utils.dart';

enum Priority {
  low('Low'),
  medium('Medium'),
  high('High'),
  urgent('Urgent');

  const Priority(this.label);
  final String label;
}

enum RecurrenceType { none, daily, weekly, monthly, yearly, custom }

/// How a task repeats. For [RecurrenceType.custom], [interval] is "every N days".
class Recurrence {
  const Recurrence({this.type = RecurrenceType.none, this.interval = 1});

  static const none = Recurrence();

  final RecurrenceType type;
  final int interval;

  bool get isRecurring => type != RecurrenceType.none;

  String get label => switch (type) {
        RecurrenceType.none => 'Does not repeat',
        RecurrenceType.daily => 'Daily',
        RecurrenceType.weekly => 'Weekly',
        RecurrenceType.monthly => 'Monthly',
        RecurrenceType.yearly => 'Yearly',
        RecurrenceType.custom => interval == 1 ? 'Every day' : 'Every $interval days',
      };

  DateTime next(DateTime from) => switch (type) {
        RecurrenceType.none => from,
        RecurrenceType.daily => addDays(from, 1),
        RecurrenceType.weekly => addDays(from, 7),
        RecurrenceType.monthly => addMonths(from, 1),
        RecurrenceType.yearly => addMonths(from, 12),
        RecurrenceType.custom => addDays(from, interval < 1 ? 1 : interval),
      };

  Map<String, dynamic> toJson() => {'type': type.name, 'interval': interval};

  factory Recurrence.fromJson(Map<String, dynamic> j) => Recurrence(
        type: RecurrenceType.values.byName(j['type'] as String),
        interval: j['interval'] as int? ?? 1,
      );
}

class Subtask {
  const Subtask({required this.id, required this.title, this.done = false});

  final String id;
  final String title;
  final bool done;

  Subtask copyWith({String? title, bool? done}) =>
      Subtask(id: id, title: title ?? this.title, done: done ?? this.done);

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'done': done};

  factory Subtask.fromJson(Map<String, dynamic> j) => Subtask(
        id: j['id'] as String,
        title: j['title'] as String,
        done: j['done'] as bool? ?? false,
      );
}

/// Minutes before the due time at which a reminder fires.
const reminderOptions = [0, 5, 15, 30, 60, 1440];

String reminderLabel(int minutes) => switch (minutes) {
      0 => 'At due time',
      60 => '1 hour before',
      1440 => '1 day before',
      _ => '$minutes min before',
    };

/// Tasks with a due date but no time are treated as due at 09:00 for reminders.
const defaultDueMinutes = 9 * 60;

class TaskAttachment {
  const TaskAttachment(this.name, this.data);
  final String name;
  final String data; // Base64, stored with the task for atomic offline saves.

  Map<String, dynamic> toJson() => {'name': name, 'data': data};
}

class Task {
  const Task({
    required this.id,
    required this.title,
    required this.categoryId,
    required this.createdAt,
    this.description = '',
    this.notes = '',
    this.attachments = const [],
    this.startDate,
    this.priority = Priority.medium,
    this.dueDate,
    this.timeMinutes,
    this.durationMinutes = 0,
    this.recurrence = Recurrence.none,
    this.reminders = const [],
    this.subtasks = const [],
    this.completed = false,
    this.completedAt,
  });

  final String id;
  final String title;
  final String description;
  final String notes;
  final List<TaskAttachment> attachments;
  final DateTime? startDate;

  bool availableOn(DateTime date) =>
      startDate == null || !dateOnly(startDate!).isAfter(dateOnly(date));

  bool matches(String query) {
    final words = query.toLowerCase().trim().split(RegExp(r'\s+'));
    final content = [title, description, notes, priority.label,
      ...subtasks.map((s) => s.title), ...attachments.map((f) => f.name)]
        .join(' ').toLowerCase();
    return words.every(content.contains);
  }

  DateTime? get _nextStart {
    if (startDate == null || dueDate == null) return startDate;
    final next = recurrence.next(dueDate!);
    DateTime utc(DateTime d) => DateTime.utc(d.year, d.month, d.day);
    return addDays(startDate!, utc(next).difference(utc(dueDate!)).inDays);
  }
  final String categoryId;
  final Priority priority;
  final DateTime? dueDate;

  /// Start time as minutes since midnight (null = all day).
  final int? timeMinutes;

  /// Estimated duration in minutes (0 = not set).
  final int durationMinutes;
  final Recurrence recurrence;

  /// Minutes before the due time, see [reminderOptions].
  final List<int> reminders;
  final List<Subtask> subtasks;
  final bool completed;
  final DateTime? completedAt;
  final DateTime createdAt;

  bool get isOverdue =>
      !completed && dueDate != null && dueDate!.isBefore(dateOnly(DateTime.now()));
  bool get isDueToday => dueDate != null && isSameDay(dueDate!, DateTime.now());

  int get subtasksDone => subtasks.where((s) => s.done).length;

  /// 0..1, or null when the task has no subtasks.
  double? get subtaskProgress => subtasks.isEmpty ? null : subtasksDone / subtasks.length;

  DateTime? get dueDateTime {
    final d = dueDate;
    if (d == null) return null;
    return DateTime(d.year, d.month, d.day, 0, timeMinutes ?? defaultDueMinutes);
  }

  /// True when both tasks are pending, on the same day, have a start time and
  /// their time ranges overlap (a task without duration counts as 30 minutes).
  bool conflictsWith(Task o) {
    if (id == o.id || completed || o.completed) return false;
    if (dueDate == null || o.dueDate == null) return false;
    if (timeMinutes == null || o.timeMinutes == null) return false;
    if (!isSameDay(dueDate!, o.dueDate!)) return false;
    final aStart = timeMinutes!;
    final aEnd = aStart + (durationMinutes > 0 ? durationMinutes : 30);
    final bStart = o.timeMinutes!;
    final bEnd = bStart + (o.durationMinutes > 0 ? o.durationMinutes : 30);
    return aStart < bEnd && bStart < aEnd;
  }

  /// Next copy of a recurring task: later due date, subtasks reset, not done.
  Task nextOccurrence() => Task(
        id: newId(),
        title: title,
        description: description,
        notes: notes,
        attachments: attachments,
        startDate: _nextStart,
        categoryId: categoryId,
        priority: priority,
        dueDate: dueDate == null ? null : recurrence.next(dueDate!),
        timeMinutes: timeMinutes,
        durationMinutes: durationMinutes,
        recurrence: recurrence,
        reminders: reminders,
        subtasks: [for (final s in subtasks) Subtask(id: newId(), title: s.title)],
        createdAt: DateTime.now(),
      );

  Task duplicated() => Task(
        id: newId(),
        title: '$title (copy)',
        description: description,
        notes: notes,
        attachments: attachments,
        startDate: startDate,
        categoryId: categoryId,
        priority: priority,
        dueDate: dueDate,
        timeMinutes: timeMinutes,
        durationMinutes: durationMinutes,
        recurrence: recurrence,
        reminders: reminders,
        subtasks: [for (final s in subtasks) Subtask(id: newId(), title: s.title)],
        createdAt: DateTime.now(),
      );

  Task copyWith({
    String? title,
    String? description,
    String? notes,
    List<TaskAttachment>? attachments,
    DateTime? startDate,
    bool clearStart = false,
    String? categoryId,
    Priority? priority,
    DateTime? dueDate,
    bool clearDueDate = false,
    int? timeMinutes,
    bool clearTime = false,
    int? durationMinutes,
    Recurrence? recurrence,
    List<int>? reminders,
    List<Subtask>? subtasks,
    bool? completed,
  }) =>
      Task(
        id: id,
        title: title ?? this.title,
        description: description ?? this.description,
        notes: notes ?? this.notes,
        attachments: attachments ?? this.attachments,
        startDate: clearStart ? null : startDate ?? this.startDate,
        categoryId: categoryId ?? this.categoryId,
        priority: priority ?? this.priority,
        dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
        timeMinutes: (clearDueDate || clearTime) ? null : (timeMinutes ?? this.timeMinutes),
        durationMinutes: durationMinutes ?? this.durationMinutes,
        recurrence: recurrence ?? this.recurrence,
        reminders: reminders ?? this.reminders,
        subtasks: subtasks ?? this.subtasks,
        completed: completed ?? this.completed,
        completedAt: completed == null
            ? completedAt
            : (completed ? DateTime.now() : null),
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'notes': notes,
        'attachments': attachments.map((a) => a.toJson()).toList(),
        'startDate': startDate?.toIso8601String(),
        'categoryId': categoryId,
        'priority': priority.name,
        'dueDate': dueDate?.toIso8601String(),
        'timeMinutes': timeMinutes,
        'durationMinutes': durationMinutes,
        'recurrence': recurrence.toJson(),
        'reminders': reminders,
        'subtasks': [for (final s in subtasks) s.toJson()],
        'completed': completed,
        'completedAt': completedAt?.toIso8601String(),
        'createdAt': createdAt.toIso8601String(),
      };

  /// Tolerant reader: tasks saved by Phase 1 (without the new fields) still load.
  factory Task.fromJson(Map<String, dynamic> j) => Task(
        id: j['id'] as String,
        title: j['title'] as String,
        notes: j['notes'] as String? ?? '',
        startDate: DateTime.tryParse(j['startDate'] as String? ?? ''),
        attachments: [
          for (final a in (j['attachments'] as List? ?? const []))
            if (a is Map && a['name'] is String && a['data'] is String)
              TaskAttachment(a['name'] as String, a['data'] as String),
        ],
        description: j['description'] as String? ?? '',
        categoryId: j['categoryId'] as String,
        priority: Priority.values.byName(j['priority'] as String),
        dueDate: j['dueDate'] == null ? null : DateTime.parse(j['dueDate'] as String),
        timeMinutes: j['timeMinutes'] as int?,
        durationMinutes: j['durationMinutes'] as int? ?? 0,
        recurrence: j['recurrence'] == null
            ? Recurrence.none
            : Recurrence.fromJson(Map<String, dynamic>.from(j['recurrence'] as Map)),
        reminders: [for (final r in (j['reminders'] as List? ?? const [])) r as int],
        subtasks: [
          for (final s in (j['subtasks'] as List? ?? const []))
            Subtask.fromJson(Map<String, dynamic>.from(s as Map)),
        ],
        completed: j['completed'] as bool,
        completedAt:
            j['completedAt'] == null ? null : DateTime.parse(j['completedAt'] as String),
        createdAt: DateTime.parse(j['createdAt'] as String),
      );
}

/// Ids of tasks that overlap with at least one other task in [tasks].
Set<String> conflictingIds(Iterable<Task> tasks) {
  final list = tasks.toList();
  final ids = <String>{};
  for (var i = 0; i < list.length; i++) {
    for (var j = i + 1; j < list.length; j++) {
      if (list[i].conflictsWith(list[j])) {
        ids..add(list[i].id)..add(list[j].id);
      }
    }
  }
  return ids;
}

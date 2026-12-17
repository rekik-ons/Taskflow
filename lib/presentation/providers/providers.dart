import '../../domain/profile.dart';
import '../../notifications/preferences.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils.dart';
import '../../data/repositories.dart';
import '../../domain/category.dart';
import '../../domain/task.dart';

// Repositories are provided in main.dart once the Hive boxes are open.
final taskRepositoryProvider = Provider<TaskRepository>((_) => throw UnimplementedError());
final categoryRepositoryProvider = Provider<CategoryRepository>((_) => throw UnimplementedError());
final settingsRepositoryProvider = Provider<SettingsRepository>((_) => throw UnimplementedError());

class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ref.read(settingsRepositoryProvider).themeMode();

  void set(ThemeMode mode) {
    state = mode;
    ref.read(settingsRepositoryProvider).setThemeMode(mode);
  }
}

class TasksNotifier extends Notifier<List<Task>> {
  @override
  List<Task> build() => ref.read(taskRepositoryProvider).all();

  TaskRepository get _repo => ref.read(taskRepositoryProvider);

  Future<void> upsert(Task t) async {
    await _repo.save(t);
    state = [...state.where((x) => x.id != t.id), t];
  }

  /// Completes / reopens a task. Completing a recurring task creates its next
  /// occurrence; the new due date is returned so the UI can tell the user.
  Future<DateTime?> toggle(String id) async {
    final t = state.firstWhere((x) => x.id == id);
    final completing = !t.completed;
    await upsert(t.copyWith(completed: completing));
    if (completing && t.recurrence.isRecurring && t.dueDate != null) {
      final next = t.nextOccurrence();
      await upsert(next);
      return next.dueDate;
    }
    return null;
  }

  Future<void> toggleSubtask(String taskId, String subtaskId) async {
    final t = state.firstWhere((x) => x.id == taskId);
    await upsert(t.copyWith(subtasks: [
      for (final s in t.subtasks) s.id == subtaskId ? s.copyWith(done: !s.done) : s,
    ]));
  }

  Future<void> remove(String id) async {
    await _repo.delete(id);
    state = state.where((t) => t.id != id).toList();
  }

  Future<void> duplicate(Task t) => upsert(t.duplicated());

  Future<void> reassign(String fromCategory, String toCategory) async {
    for (final t in state.where((t) => t.categoryId == fromCategory).toList()) {
      await upsert(t.copyWith(categoryId: toCategory));
    }
  }
}

class CategoriesNotifier extends Notifier<List<Category>> {
  @override
  List<Category> build() => ref.read(categoryRepositoryProvider).all();

  CategoryRepository get _repo => ref.read(categoryRepositoryProvider);

  Future<void> add(String name, int color, String icon) async {
    final c = Category(
      id: newId(),
      name: name,
      colorValue: color,
      iconKey: icon,
      order: state.isEmpty ? 0 : state.last.order + 1,
    );
    await _repo.save(c);
    state = [...state, c];
  }

  Future<void> save(Category c) async {
    await _repo.save(c);
    state = [for (final x in state) x.id == c.id ? c : x];
  }

  Future<void> remove(String id) async {
    if (id == 'other') return;
    await ref.read(tasksProvider.notifier).reassign(id, 'other');
    await _repo.delete(id);
    state = state.where((c) => c.id != id).toList();
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);
final tasksProvider = NotifierProvider<TasksNotifier, List<Task>>(TasksNotifier.new);
final categoriesProvider = NotifierProvider<CategoriesNotifier, List<Category>>(CategoriesNotifier.new);

// ---- Search, filters, sorting ------------------------------------------

enum TaskScope {
  all('All'),
  pending('Pending'),
  today('Today'),
  upcoming('Upcoming'),
  overdue('Overdue'),
  important('Important'),
  completed('Completed');

  const TaskScope(this.label);
  final String label;
}

enum SortMode {
  smart('Smart'),
  manual('Manual'),
  deadline('Deadline'),
  created('Newest'),
  priority('Priority');

  const SortMode(this.label);
  final String label;
}

class TaskFilters {
  const TaskFilters({
    this.query = '',
    this.dueFrom,
    this.dueTo,
    this.categoryId,
    this.priority,
    this.scope = TaskScope.all,
    this.sort = SortMode.smart,
  });

  final String query;
  final DateTime? dueFrom, dueTo;
  final String? categoryId;
  final Priority? priority;
  final TaskScope scope;
  final SortMode sort;

  bool get isActive =>
      dueFrom != null || query.isNotEmpty || categoryId != null || priority != null || scope != TaskScope.all;

  TaskFilters copyWith({
    String? query,
    DateTime? dueFrom,
    DateTime? dueTo,
    bool clearDates = false,
    String? categoryId,
    bool clearCategory = false,
    Priority? priority,
    bool clearPriority = false,
    TaskScope? scope,
    SortMode? sort,
  }) =>
      TaskFilters(
        query: query ?? this.query,
        dueFrom: clearDates ? null : dueFrom ?? this.dueFrom,
        dueTo: clearDates ? null : dueTo ?? this.dueTo,
        categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
        priority: clearPriority ? null : (priority ?? this.priority),
        scope: scope ?? this.scope,
        sort: sort ?? this.sort,
      );
}

class FiltersNotifier extends Notifier<TaskFilters> {
  @override
  TaskFilters build() => const TaskFilters();

  void setDates(DateTime from, DateTime to) =>
      state = state.copyWith(dueFrom: dateOnly(from), dueTo: dateOnly(to));
  void clearDates() => state = state.copyWith(clearDates: true);

  void setQuery(String q) => state = state.copyWith(query: q);

  void toggleCategory(String id) => state = state.categoryId == id
      ? state.copyWith(clearCategory: true)
      : state.copyWith(categoryId: id);

  void togglePriority(Priority p) => state =
      state.priority == p ? state.copyWith(clearPriority: true) : state.copyWith(priority: p);

  void setScope(TaskScope s) => state = state.copyWith(scope: s);
  void setSort(SortMode s) => state = state.copyWith(sort: s);

  /// Clears every filter but keeps the chosen sort order.
  void clear() => state = TaskFilters(sort: state.sort);
}

final filtersProvider = NotifierProvider<FiltersNotifier, TaskFilters>(FiltersNotifier.new);

/// Open tasks first, then by priority, then by due date.
int compareTasks(Task a, Task b) {
  if (a.completed != b.completed) return a.completed ? 1 : -1;
  final p = b.priority.index.compareTo(a.priority.index);
  if (p != 0) return p;
  final d = _compareDue(a, b);
  if (d != 0) return d;
  return b.createdAt.compareTo(a.createdAt);
}

int _compareDue(Task a, Task b) {
  if (a.dueDate != null && b.dueDate != null) {
    final d = a.dueDate!.compareTo(b.dueDate!);
    if (d != 0) return d;
    return (a.timeMinutes ?? 0).compareTo(b.timeMinutes ?? 0);
  }
  if (a.dueDate != null) return -1;
  if (b.dueDate != null) return 1;
  return 0;
}

int compareBySort(SortMode mode, Task a, Task b) {
  if (a.completed != b.completed) return a.completed ? 1 : -1;
  switch (mode) {
    case SortMode.manual:
      return a.id.compareTo(b.id);
    case SortMode.smart:
      return compareTasks(a, b);
    case SortMode.deadline:
      final d = _compareDue(a, b);
      return d != 0 ? d : b.priority.index.compareTo(a.priority.index);
    case SortMode.created:
      return b.createdAt.compareTo(a.createdAt);
    case SortMode.priority:
      final p = b.priority.index.compareTo(a.priority.index);
      return p != 0 ? p : _compareDue(a, b);
  }
}

bool inScope(TaskScope scope, Task t) {
  final today = dateOnly(DateTime.now());
  return switch (scope) {
    TaskScope.all => true,
    TaskScope.pending => !t.completed,
    TaskScope.today => t.isDueToday,
    TaskScope.upcoming =>
      !t.completed && t.dueDate != null && dateOnly(t.dueDate!).isAfter(today),
    TaskScope.overdue => t.isOverdue,
    TaskScope.important => !t.completed && t.priority.index >= Priority.high.index,
    TaskScope.completed => t.completed,
  };
}

List<Task> orderedTasks(List<Task> tasks, List<String> ids) {
  final byId = {for (final t in tasks) t.id: t};
  final result = <Task>[];
  for (final id in ids) {
    final task = byId.remove(id);
    if (task != null) result.add(task);
  }
  return result..addAll(byId.values.toList()..sort(compareTasks));
}

class ManualOrder extends Notifier<List<String>> {
  @override
  List<String> build() => ref.read(settingsRepositoryProvider).taskOrder();

  Future<void> move(List<Task> visible, int from, int to) async {
    final all = orderedTasks(ref.read(tasksProvider), state);
    final ids = visible.map((t) => t.id).toList();
    final slots = ids.toSet();
    if (all.where((t) => slots.contains(t.id)).length != ids.length) return;
    final moved = ids.removeAt(from);
    ids.insert(to > from ? to - 1 : to, moved);
    var i = 0;
    final previous = state;
    final next = [for (final t in all) slots.contains(t.id) ? ids[i++] : t.id];
    state = next;
    try {
      await ref.read(settingsRepositoryProvider).saveOrder(next);
    } catch (_) {
      if (identical(state, next)) state = previous;
      rethrow;
    }
  }
}

final manualOrderProvider = NotifierProvider<ManualOrder,List<String>>(ManualOrder.new);

final filteredTasksProvider = Provider<List<Task>>((ref) {
  final f = ref.watch(filtersProvider);
  final q = f.query.trim().toLowerCase();
  final list = ref.watch(tasksProvider).where((t) {
    return inScope(f.scope, t) &&
        (q.isEmpty || t.matches(q)) &&
        (f.dueFrom == null || (t.dueDate != null &&
          !dateOnly(t.dueDate!).isBefore(f.dueFrom!) &&
          !dateOnly(t.dueDate!).isAfter(f.dueTo ?? f.dueFrom!))) &&
        (f.categoryId == null || t.categoryId == f.categoryId) &&
        (f.priority == null || t.priority == f.priority);
  }).toList();
  if (f.sort == SortMode.manual) {
    return orderedTasks(list, ref.watch(manualOrderProvider));
  }
  list.sort((a, b) => f.scope == TaskScope.completed
      ? (b.completedAt ?? b.createdAt).compareTo(a.completedAt ?? a.createdAt)
      : compareBySort(f.sort, a, b));
  return list;
});

// ---- Dashboard ----------------------------------------------------------

class Stats {
  const Stats(this.total, this.done, this.overdue, this.todayTotal, this.todayDone);
  final int total, done, overdue, todayTotal, todayDone;
  int get pending => total - done;
  double get progress => todayTotal == 0 ? 0 : todayDone / todayTotal;
}

final statsProvider = Provider<Stats>((ref) {
  final tasks = ref.watch(tasksProvider);
  final today = tasks.where((t) => t.isDueToday).toList();
  return Stats(
    tasks.length,
    tasks.where((t) => t.completed).length,
    tasks.where((t) => t.isOverdue).length,
    today.length,
    today.where((t) => t.completed).length,
  );
});

/// Pending tasks due today or overdue, most important first.
final myDayProvider = Provider<List<Task>>((ref) {
  return (ref.watch(tasksProvider).where((t) => !t.completed && (t.isDueToday || t.isOverdue)).toList()
        ..sort(compareTasks))
      .take(5)
      .toList();
});

/// Pending tasks due after today, soonest first.
final upcomingDeadlinesProvider = Provider<List<Task>>((ref) {
  final today = dateOnly(DateTime.now());
  return (ref
          .watch(tasksProvider)
          .where((t) => !t.completed && t.dueDate != null && dateOnly(t.dueDate!).isAfter(today))
          .toList()
        ..sort((a, b) => _compareDue(a, b)))
      .take(4)
      .toList();
});

final importantTasksProvider = Provider<List<Task>>((ref) {
  return (ref
          .watch(tasksProvider)
          .where((t) => !t.completed && t.priority.index >= Priority.high.index)
          .toList()
        ..sort(compareTasks))
      .take(3)
      .toList();
});

final recentTasksProvider = Provider<List<Task>>((ref) {
  return (ref.watch(tasksProvider).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt)))
      .take(3)
      .toList();
});

class DayCount {
  const DayCount(this.day, this.count);
  final DateTime day;
  final int count;
}

/// Tasks completed on each of the last 7 days (oldest first, today last).
final weeklyChartProvider = Provider<List<DayCount>>((ref) {
  final tasks = ref.watch(tasksProvider);
  final today = dateOnly(DateTime.now());
  return [
    for (var i = 6; i >= 0; i--)
      DayCount(
        addDays(today, -i),
        tasks.where((t) => t.completedAt != null && isSameDay(t.completedAt!, addDays(today, -i))).length,
      ),
  ];
});

// ---- Calendar -----------------------------------------------------------

enum CalendarView { month, week, day }

class CalendarState {
  const CalendarState(this.selected, this.view);
  final DateTime selected;
  final CalendarView view;
}

class CalendarNotifier extends Notifier<CalendarState> {
  @override
  CalendarState build() => CalendarState(dateOnly(DateTime.now()), CalendarView.month);

  void select(DateTime d) => state = CalendarState(dateOnly(d), state.view);
  void setView(CalendarView v) => state = CalendarState(state.selected, v);
  void today() => select(DateTime.now());

  /// Moves one month / week / day forward (+1) or back (-1) depending on the view.
  void shift(int direction) {
    final s = state.selected;
    select(switch (state.view) {
      CalendarView.month => addMonths(s, direction),
      CalendarView.week => addDays(s, 7 * direction),
      CalendarView.day => addDays(s, direction),
    });
  }
}

final calendarProvider = NotifierProvider<CalendarNotifier, CalendarState>(CalendarNotifier.new);

/// Tasks grouped by due day, each day ordered by start time then priority.
final tasksByDayProvider = Provider<Map<DateTime, List<Task>>>((ref) {
  final map = <DateTime, List<Task>>{};
  for (final t in ref.watch(tasksProvider)) {
    if (t.startDate != null && (t.dueDate == null || !isSameDay(t.startDate!, t.dueDate!))) {
      map.putIfAbsent(dateOnly(t.startDate!), () => []).add(t);
    }
    if (t.dueDate == null) continue;
    map.putIfAbsent(dateOnly(t.dueDate!), () => []).add(t);
  }
  for (final list in map.values) {
    list.sort((a, b) {
      if (a.timeMinutes != null && b.timeMinutes != null) {
        final c = a.timeMinutes!.compareTo(b.timeMinutes!);
        if (c != 0) return c;
      } else if (a.timeMinutes != null) {
        return 1; // untimed tasks first
      } else if (b.timeMinutes != null) {
        return -1;
      }
      return compareTasks(a, b);
    });
  }
  return map;
});

// ---- Reminders ----------------------------------------------------------
//
class AlertSettings extends Notifier<AlertPrefs> {
  @override
  AlertPrefs build() => AlertPrefs.read(ref.read(settingsRepositoryProvider).alertPrefs);

  Future<void> updatePrefs(AlertPrefs value) async {
    final before = state;
    state = value;
    try {
      await ref.read(settingsRepositoryProvider).writeAlerts(value.encode());
    } catch (_) {
      if (identical(state, value)) state = before;
      rethrow;
    }
  }
}

final alertPrefsProvider = NotifierProvider<AlertSettings, AlertPrefs>(AlertSettings.new);

class NowNotifier extends Notifier<DateTime> {
  @override
  DateTime build() => DateTime.now();
  void tick() => state = DateTime.now();
}

final nowProvider = NotifierProvider<NowNotifier, DateTime>(NowNotifier.new);

class ReminderAlert {
  const ReminderAlert(this.task, this.offsetMinutes, this.fireAt);
  final Task task;
  final int offsetMinutes;
  final DateTime fireAt;

  /// Changes when the due date/time changes, so edited tasks re-arm.
  String get key =>
      '${task.id}|$offsetMinutes|${task.dueDate?.toIso8601String()}|${task.timeMinutes}';
}

class DismissedNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => ref.read(settingsRepositoryProvider).dismissedReminders();

  void dismiss(Iterable<String> keys) {
    final merged = {...state, ...keys}.toList();
    final kept = merged.length > 300 ? merged.sublist(merged.length - 300) : merged;
    state = kept.toSet();
    ref.read(settingsRepositoryProvider).setDismissedReminders(state);
  }
}

final dismissedRemindersProvider =
    NotifierProvider<DismissedNotifier, Set<String>>(DismissedNotifier.new);

List<ReminderAlert> allAlerts(List<Task> tasks, AlertPrefs prefs) => [
    if (prefs.tasks)
      for (final t in tasks)
        if (!t.completed && t.dueDateTime != null)
          for (final m in {...t.reminders, if (prefs.upcoming) 60})
            ReminderAlert(t, m, t.dueDateTime!.subtract(Duration(minutes: m))),
    ];

/// Reminders whose time has come (last 3 days) and that were not dismissed.
final dueRemindersProvider = Provider<List<ReminderAlert>>((ref) {
  final now = ref.watch(nowProvider);
  final dismissed = ref.watch(dismissedRemindersProvider);
  final oldest = now.subtract(const Duration(days: 3));
  return allAlerts(ref.watch(tasksProvider),ref.watch(alertPrefsProvider))
      .where((a) => !a.fireAt.isAfter(now) && !a.fireAt.isBefore(oldest) && !dismissed.contains(a.key))
      .toList()
    ..sort((a, b) => b.fireAt.compareTo(a.fireAt));
});

/// Reminders that will fire in the future, soonest first.
final scheduledRemindersProvider = Provider<List<ReminderAlert>>((ref) {
  final now = ref.watch(nowProvider);
  return allAlerts(ref.watch(tasksProvider), ref.watch(alertPrefsProvider))
      .where((a) => a.fireAt.isAfter(now)).toList()
    ..sort((a,b) => a.fireAt.compareTo(b.fireAt));
});

Notice asNotice(ReminderAlert a) => Notice(a.key, a.task.title,
    'Taskly · ${reminderLabel(a.offsetMinutes)}', a.fireAt);

final queueProvider = Provider<List<Notice>>((ref) {
  final prefs = ref.watch(alertPrefsProvider);
  if (!prefs.system) return [];
  final now = ref.watch(nowProvider);
  return [
    ...ref.watch(scheduledRemindersProvider).map(asNotice),
    ...planningQueue(prefs,now),
  ]..sort((a,b) => a.at.compareTo(b.at));
});

class ProfileNotifier extends Notifier<Profile> {
  @override
  Profile build() => Profile.read(ref.read(settingsRepositoryProvider).profile);
  Future<void> save(Profile next) async {
    await ref.read(settingsRepositoryProvider).saveProfile(next.encode());
    state = next;
  }
}
final profileProvider = NotifierProvider<ProfileNotifier,Profile>(ProfileNotifier.new);

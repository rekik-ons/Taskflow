import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils.dart';
import '../../domain/category.dart';
import '../../domain/task.dart';
import '../providers/providers.dart';
import '../widgets/common.dart';
import '../widgets/task_card.dart';
import 'task_editor_screen.dart';

String _headerLabel(CalendarState s) {
  switch (s.view) {
    case CalendarView.month:
      return monthYear(s.selected);
    case CalendarView.week:
      final start = startOfWeek(s.selected);
      return '${formatLong(start)} – ${formatLong(addDays(start, 6))}';
    case CalendarView.day:
      return '${formatLong(s.selected)} ${s.selected.year}';
  }
}

class CalendarScreen extends ConsumerWidget {
  const CalendarScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cal = ref.watch(calendarProvider);
    final n = ref.read(calendarProvider.notifier);
    final tt = Theme.of(context).textTheme;
    final label = _headerLabel(cal);

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 120),
        children: [
          Row(children: [
            Expanded(child: Text('Calendar', style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w700))),
            IconButton.filledTonal(
              tooltip: 'Go to today',
              onPressed: n.today,
              icon: const Icon(Icons.today_rounded),
            ),
          ]),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<CalendarView>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: CalendarView.month, label: Text('Month')),
                ButtonSegment(value: CalendarView.week, label: Text('Week')),
                ButtonSegment(value: CalendarView.day, label: Text('Day')),
              ],
              selected: {cal.view},
              onSelectionChanged: (s) => n.setView(s.first),
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [
            IconButton(
              tooltip: 'Previous',
              icon: const Icon(Icons.chevron_left_rounded),
              onPressed: () => n.shift(-1),
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: Text(
                  label,
                  key: ValueKey(label),
                  textAlign: TextAlign.center,
                  style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Next',
              icon: const Icon(Icons.chevron_right_rounded),
              onPressed: () => n.shift(1),
            ),
          ]),
          const SizedBox(height: 8),
          if (cal.view == CalendarView.month) ...[
            const _MonthGrid(),
            const SizedBox(height: 18),
            _DaySection(date: cal.selected),
          ] else if (cal.view == CalendarView.week) ...[
            for (var i = 0; i < 7; i++)
              _DaySection(date: addDays(startOfWeek(cal.selected), i), selectable: true),
          ] else
            _DaySection(date: cal.selected, timeline: true),
        ],
      ),
    );
  }
}

class _MonthGrid extends ConsumerWidget {
  const _MonthGrid();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sel = ref.watch(calendarProvider).selected;
    final byDay = ref.watch(tasksByDayProvider);
    final cats = ref.watch(categoriesProvider);
    final n = ref.read(calendarProvider.notifier);
    final cs = Theme.of(context).colorScheme;

    final lead = DateTime(sel.year, sel.month, 1).weekday - 1;
    final daysInMonth = DateTime(sel.year, sel.month + 1, 0).day;
    final rows = ((lead + daysInMonth) / 7).ceil();

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v < -250) n.shift(1);
        if (v > 250) n.shift(-1);
      },
      child: SoftCard(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
        child: Column(children: [
          Row(children: [
            for (var i = 1; i <= 7; i++)
              Expanded(
                child: Center(
                  child: Text(weekdayShort(i),
                      style: Theme.of(context)
                          .textTheme
                          .labelSmall
                          ?.copyWith(color: cs.outline, fontWeight: FontWeight.w700)),
                ),
              ),
          ]),
          const SizedBox(height: 6),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Column(
              key: ValueKey('${sel.year}-${sel.month}'),
              children: [
                for (var r = 0; r < rows; r++)
                  Row(children: [
                    for (var c = 0; c < 7; c++)
                      Expanded(child: _cell(r * 7 + c - lead + 1, daysInMonth, sel, byDay, cats, n)),
                  ]),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Widget _cell(int day, int daysInMonth, DateTime sel, Map<DateTime, List<Task>> byDay,
      List<Category> cats, CalendarNotifier n) {
    if (day < 1 || day > daysInMonth) return const SizedBox(height: 56);
    final date = DateTime(sel.year, sel.month, day);
    final tasks = byDay[date] ?? const <Task>[];
    final colors = <int>[];
    for (final t in tasks) {
      final c = cats.byId(t.categoryId).colorValue;
      if (!colors.contains(c)) colors.add(c);
    }
    return _DayCell(
      date: date,
      selected: isSameDay(date, sel),
      isToday: isSameDay(date, DateTime.now()),
      dots: colors.take(3).toList(),
      hasUrgent: tasks.any((t) => !t.completed && t.priority == Priority.urgent),
      onTap: () => n.select(date),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.selected,
    required this.isToday,
    required this.dots,
    required this.hasUrgent,
    required this.onTap,
  });

  final DateTime date;
  final bool selected, isToday, hasUrgent;
  final List<int> dots;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkResponse(
      onTap: onTap,
      radius: 28,
      child: SizedBox(
        height: 56,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected ? cs.primary : Colors.transparent,
              border: isToday && !selected ? Border.all(color: cs.primary, width: 1.5) : null,
            ),
            child: Text(
              '${date.day}',
              style: TextStyle(
                fontWeight: selected || isToday ? FontWeight.w800 : FontWeight.w500,
                color: selected ? cs.onPrimary : cs.onSurface,
              ),
            ),
          ),
          const SizedBox(height: 3),
          SizedBox(
            height: 6,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (final c in dots)
                Container(
                  width: 6,
                  height: 6,
                  margin: const EdgeInsets.symmetric(horizontal: 1.5),
                  decoration: BoxDecoration(shape: BoxShape.circle, color: Color(c)),
                ),
              if (hasUrgent)
                Container(
                  width: 6,
                  height: 6,
                  margin: const EdgeInsets.only(left: 2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFFE5484D), width: 1.5),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// One day: heading with an "add" button, then its tasks (with conflict badges).
class _DaySection extends ConsumerWidget {
  const _DaySection({required this.date, this.selectable = false, this.timeline = false});
  final DateTime date;

  /// Tapping the heading selects the day (week view).
  final bool selectable;

  /// Shows a time column on the left (day view).
  final bool timeline;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(tasksByDayProvider)[dateOnly(date)] ?? const <Task>[];
    final selected = ref.watch(calendarProvider).selected;
    bool startsOnly(Task t) => t.dueDate == null || !isSameDay(t.dueDate!, date);
    final conflicts = conflictingIds(tasks.where((t) => !startsOnly(t)));
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final today = isSameDay(date, DateTime.now());
    final highlighted = selectable && isSameDay(date, selected);

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: selectable ? () => ref.read(calendarProvider.notifier).select(date) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Expanded(
                child: Row(children: [
                  Text(
                    today ? 'Today · ${formatLong(date)}' : formatLong(date),
                    style: tt.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: highlighted ? cs.primary : null,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    tasks.isEmpty ? '' : '${tasks.length} ${tasks.length == 1 ? 'task' : 'tasks'}',
                    style: tt.labelMedium?.copyWith(color: cs.outline),
                  ),
                ]),
              ),
              IconButton.filledTonal(
                tooltip: 'Add task on ${formatLong(date)}',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.add_rounded),
                onPressed: () => Navigator.push(context, slideRoute(TaskEditorScreen(initialDate: date))),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 6),
        if (tasks.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('Nothing planned', style: tt.bodyMedium?.copyWith(color: cs.outline)),
          )
        else
          for (final t in tasks)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: timeline
                  ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(
                        width: 52,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: Text(
                            startsOnly(t) ? 'Start' : t.timeMinutes == null ? 'All day' : formatTime(t.timeMinutes!),
                            style: tt.labelMedium?.copyWith(color: cs.outline, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      Expanded(child: TaskCard(task: t, conflict: conflicts.contains(t.id))),
                    ])
                  : TaskCard(task: t, conflict: conflicts.contains(t.id)),
            ),
      ]),
    );
  }
}

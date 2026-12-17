import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../domain/category.dart';
import '../../domain/task.dart';
import '../providers/providers.dart';
import '../screens/task_editor_screen.dart';
import 'common.dart';

void deleteWithUndo(BuildContext context, WidgetRef ref, Task task) {
  final notifier = ref.read(tasksProvider.notifier);
  notifier.remove(task.id);
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(
      content: Text('"${task.title}" deleted'),
      action: SnackBarAction(label: 'Undo', onPressed: () => notifier.upsert(task)),
    ));
}

class TaskCard extends ConsumerWidget {
  const TaskCard({super.key, required this.task, this.conflict = false});
  final Task task;

  /// Shows a scheduling-conflict badge (used by the calendar).
  final bool conflict;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final cat = ref.watch(categoriesProvider).byId(task.categoryId);
    final prioColor = AppColors.priority(task.priority);
    final progress = task.subtaskProgress;

    return SoftCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
      onTap: () => Navigator.push(context, slideRoute(TaskEditorScreen(task: task))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        IconButton(
          tooltip:task.completed ? 'Reopen ${task.title}' : 'Complete ${task.title}',
          onPressed: () async {
            final messenger = ScaffoldMessenger.of(context);
            final next = await ref.read(tasksProvider.notifier).toggle(task.id);
            if (next != null) {
              messenger
                ..clearSnackBars()
                ..showSnackBar(SnackBar(content: Text('Next occurrence: ${formatDate(next)}')));
            }
          },
          icon: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: task.completed ? prioColor : Colors.transparent,
              border: Border.all(color: prioColor, width: 2),
            ),
            child: AnimatedScale(
              scale: task.completed ? 1 : 0,
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutBack,
              child: const Icon(Icons.check_rounded, size: 16, color: Colors.white),
            ),
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 250),
              style: (tt.titleMedium ?? const TextStyle()).copyWith(
                fontWeight: FontWeight.w600,
                decoration: task.completed ? TextDecoration.lineThrough : null,
                color: task.completed ? cs.outline : cs.onSurface,
              ),
              child: Text(task.title, maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
            if (task.description.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(task.description,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: tt.bodySmall?.copyWith(color: cs.outline)),
              ),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 4, children: [
              Pill(cat.name, Color(cat.colorValue), icon: categoryIcons[cat.iconKey]),
              Pill(task.priority.label, prioColor),
              if (task.startDate != null)
                Pill('Starts ${formatDate(task.startDate!)}', cs.primary, icon: Icons.play_circle_outline),
              if (task.attachments.isNotEmpty)
                Pill('${task.attachments.length}', cs.outline, icon: Icons.attach_file_rounded),
              if (task.notes.isNotEmpty)
                Pill('Notes', cs.outline, icon: Icons.notes_rounded),
              if (task.dueDate != null)
                Pill(
                  task.timeMinutes == null
                      ? formatDate(task.dueDate!)
                      : '${formatDate(task.dueDate!)} · ${formatTime(task.timeMinutes!)}',
                  task.isOverdue ? cs.error : cs.outline,
                  icon: Icons.event_rounded,
                ),
              if (task.recurrence.isRecurring)
                Pill(task.recurrence.label, AppColors.violet, icon: Icons.repeat_rounded),
              if (task.reminders.isNotEmpty)
                Pill('${task.reminders.length}', cs.outline, icon: Icons.notifications_none_rounded),
              if (conflict) const Pill('Conflict', Color(0xFFF76808), icon: Icons.warning_amber_rounded),
              if (task.completed && task.completedAt != null)
                Pill('Done ${formatDate(task.completedAt!)}', const Color(0xFF30A46C),
                    icon: Icons.check_circle_outline_rounded),
            ]),
            if (progress != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(children: [
                  Expanded(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: progress),
                      duration: const Duration(milliseconds: 400),
                      curve: Curves.easeOut,
                      builder: (context, value, _) => ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: value,
                          minHeight: 5,
                          backgroundColor: cs.primary.withValues(alpha: 0.12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('${task.subtasksDone}/${task.subtasks.length}',
                      style: tt.labelSmall?.copyWith(color: cs.outline, fontWeight: FontWeight.w700)),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }
}

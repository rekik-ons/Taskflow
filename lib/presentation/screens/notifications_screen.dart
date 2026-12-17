import 'alert_settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../domain/task.dart';
import '../providers/providers.dart';
import '../widgets/common.dart';
import '../widgets/task_card.dart';
import 'task_editor_screen.dart';

String _when(DateTime d) {
  final time = formatTime(d.hour * 60 + d.minute);
  return isSameDay(d, DateTime.now()) ? 'Today, $time' : '${formatLong(d)}, $time';
}

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final due = ref.watch(dueRemindersProvider);
    final scheduled = ref.watch(scheduledRemindersProvider);
    final overdue = ref.watch(tasksProvider).where((t) => t.isOverdue).toList()..sort(compareTasks);
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;

    Widget heading(String text) => Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 10),
          child: Text(text, style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        );

    final empty = due.isEmpty && scheduled.isEmpty && overdue.isEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          IconButton(
            tooltip: 'Reminder settings',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => Navigator.push(context, slideRoute(const AlertSettingsScreen())),
          ),
          if (due.isNotEmpty)
            TextButton(
              onPressed: () =>
                  ref.read(dismissedRemindersProvider.notifier).dismiss(due.map((a) => a.key)),
              child: const Text('Clear all'),
            ),
        ],
      ),
      body: empty
          ? const EmptyState(
              icon: Icons.notifications_none_rounded,
              title: "You're all caught up",
              subtitle: 'Add reminders to your tasks and they will show up here.',
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
              children: [
                if (due.isNotEmpty) ...[
                  heading('Reminders'),
                  for (final a in due)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: SoftCard(
                        onTap: () =>
                            Navigator.push(context, slideRoute(TaskEditorScreen(task: a.task))),
                        child: Row(children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: AppColors.violet.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(Icons.notifications_active_rounded, color: AppColors.violet),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(a.task.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                              Text('${reminderLabel(a.offsetMinutes)} · ${_when(a.fireAt)}',
                                  style: tt.bodySmall?.copyWith(color: cs.outline)),
                            ]),
                          ),
                          IconButton(
                            tooltip: 'Dismiss',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () =>
                                ref.read(dismissedRemindersProvider.notifier).dismiss([a.key]),
                          ),
                        ]),
                      ),
                    ),
                ],
                if (overdue.isNotEmpty) ...[
                  heading('Overdue'),
                  for (final t in overdue)
                    Padding(padding: const EdgeInsets.only(bottom: 10), child: TaskCard(task: t)),
                ],
                if (scheduled.isNotEmpty) ...[
                  heading('Scheduled'),
                  for (final a in scheduled)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(children: [
                        Icon(Icons.schedule_rounded, size: 18, color: cs.outline),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(a.task.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                        Text(_when(a.fireAt), style: tt.bodySmall?.copyWith(color: cs.outline)),
                      ]),
                    ),
                ],
              ],
            ),
    );
  }
}

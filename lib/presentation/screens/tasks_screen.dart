import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils.dart';
import '../../domain/task.dart';
import '../providers/providers.dart';
import '../widgets/common.dart';
import '../widgets/task_card.dart';

class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key});

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  late final _search = TextEditingController(text: ref.read(filtersProvider).query);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = ref.watch(filtersProvider);
    final n = ref.read(filtersProvider.notifier);
    final tasks = ref.watch(filteredTasksProvider);
    final cats = ref.watch(categoriesProvider);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return SafeArea(
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
          child: Row(children: [
            Expanded(
              child: Text('Tasks', style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
            ),
            if (f.isActive)
              TextButton.icon(
                onPressed: () {
                  _search.clear();
                  n.clear();
                },
                icon: const Icon(Icons.filter_alt_off_rounded, size: 18),
                label: const Text('Clear'),
              ),
            PopupMenuButton<SortMode>(
              tooltip: 'Sort by',
              icon: const Icon(Icons.sort_rounded),
              onSelected: n.setSort,
              itemBuilder: (_) => [
                for (final s in SortMode.values)
                  CheckedPopupMenuItem(value: s, checked: f.sort == s, child: Text(s.label)),
              ],
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: TextField(
            controller: _search,
            onChanged: n.setQuery,
            decoration: InputDecoration(
              hintText: 'Search tasks, notes, files',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: PopupMenuButton<Priority>(
                tooltip: 'Filter by priority',
                icon: Icon(Icons.tune_rounded, color: f.priority != null ? cs.primary : null),
                onSelected: n.togglePriority,
                itemBuilder: (_) => [
                  for (final p in Priority.values)
                    CheckedPopupMenuItem(value: p, checked: f.priority == p, child: Text(p.label)),
                ],
              ),
            ),
          ),
        ),
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: InputChip(
                  avatar: const Icon(Icons.date_range_rounded, size: 17),
                  label: Text(f.dueFrom == null ? 'Due dates' :
                      '${formatDate(f.dueFrom!)} – ${formatDate(f.dueTo!)}'),
                  selected: f.dueFrom != null,
                  onDeleted: f.dueFrom == null ? null : n.clearDates,
                  onPressed: () async {
                    final now = DateTime.now();
                    final range = await showDateRangePicker(
                      context: context, firstDate: DateTime(now.year - 10),
                      lastDate: DateTime(now.year + 10, 12, 31),
                      initialDateRange: f.dueFrom == null ? null :
                          DateTimeRange(start: f.dueFrom!, end: f.dueTo!),
                    );
                    if (mounted && range != null) n.setDates(range.start, range.end);
                  },
                ),
              ),
              for (final s in TaskScope.values)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(s.label),
                    selected: f.scope == s,
                    onSelected: (_) => n.setScope(s),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            children: [
              for (final c in cats)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(c.name),
                    avatar: Icon(categoryIcons[c.iconKey], size: 16, color: Color(c.colorValue)),
                    selected: f.categoryId == c.id,
                    onSelected: (_) => n.toggleCategory(c.id),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 6, 22, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text('${tasks.length} ${tasks.length == 1 ? 'task' : 'tasks'} · sorted by ${f.sort.label.toLowerCase()}',
                style: tt.labelSmall?.copyWith(color: cs.outline)),
          ),
        ),
        Expanded(
          child: tasks.isEmpty
              ? EmptyState(
                  icon: f.isActive ? Icons.search_off_rounded : Icons.task_alt_rounded,
                  title: f.isActive ? 'No matching tasks' : 'No tasks yet',
                  subtitle: f.isActive
                      ? 'Try changing or clearing your filters.'
                      : 'Tap the + button to create your first task.',
                )
              : f.sort == SortMode.manual
              ? ReorderableListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 12, 120),
                  buildDefaultDragHandles: false,
                  itemCount: tasks.length,
                  onReorder: (from, to) async {
                    try {
                      await ref.read(manualOrderProvider.notifier).move(tasks, from, to);
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Could not save order.')));
                      }
                    }
                  },
                  itemBuilder: (context, i) => Padding(
                    key: ValueKey(tasks[i].id),
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(children: [
                      Expanded(child: TaskCard(task: tasks[i])),
                      ReorderableDragStartListener(
                        index: i,
                        child: const Tooltip(message: 'Drag to reorder',
                          child: SizedBox(width: 44, height: 56, child: Icon(Icons.drag_handle_rounded))),
                      ),
                    ]),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 120),
                  itemCount: tasks.length,
                  itemBuilder: (context, i) {
                    final t = tasks[i];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Dismissible(
                        key: ValueKey(t.id),
                        direction: DismissDirection.horizontal,
                        confirmDismiss: (direction) async {
                          if (direction == DismissDirection.startToEnd) {
                            await ref.read(tasksProvider.notifier).toggle(t.id);
                            return false;
                          }
                          return true;
                        },
                        background: Container(
                          alignment: Alignment.centerLeft,
                          padding: const EdgeInsets.only(left: 24),
                          decoration: BoxDecoration(color:cs.primaryContainer,
                              borderRadius:BorderRadius.circular(22)),
                          child: Icon(t.completed ? Icons.undo : Icons.done,color:cs.onPrimaryContainer),
                        ),
                        secondaryBackground: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 24),
                          decoration: BoxDecoration(
                            color: cs.errorContainer,
                            borderRadius: BorderRadius.circular(22),
                          ),
                          child: Icon(Icons.delete_outline_rounded, color: cs.onErrorContainer),
                        ),
                        onDismissed: (_) => deleteWithUndo(context, ref, t),
                        child: TaskCard(task: t),
                      ),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}

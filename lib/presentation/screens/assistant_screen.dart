import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/task.dart';
import '../../core/utils.dart';
import '../../domain/assistant.dart';
import '../providers/providers.dart';
import '../widgets/common.dart';
import 'task_editor_screen.dart';

final assistantProvider = Provider<AssistantService>((_) => LocalAssistant());

class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  final input = TextEditingController();
  int? budget = 120;
  String? error;
  bool busy = false;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> preview() async {
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final now = DateTime.now();
      final draft = await ref.read(assistantProvider).suggest(input.text, now);
      if (!mounted) return;
      var task = draft.task;
      if (draft.confirmDate) {
        final picked = await showDatePicker(
          context: context,
          helpText: 'Confirm the intended deadline',
          initialDate: task.dueDate ?? now,
          firstDate: DateTime(now.year-1),
          lastDate: DateTime(now.year+5),
        );
        if (picked == null || !mounted) return;
        task = task.copyWith(dueDate:picked);
      }
      final cats = ref.read(categoriesProvider);
      if (!cats.any((c) => c.id == task.categoryId)) {
        task = task.copyWith(categoryId:'other');
      }
      var reason = draft.reason;
      final day = task.dueDate;
      if (day != null && !day.isAfter(dateOnly(now))) {
        task = task.copyWith(priority:Priority.urgent);
        reason = 'Due today or earlier.';
      } else if (day != null && isSameDay(day,addDays(now,1)) && task.priority.index < Priority.high.index) {
        task = task.copyWith(priority:Priority.high);
        reason = 'Due tomorrow.';
      }
      await Navigator.push<void>(context, slideRoute<void>(TaskEditorScreen(
        task:task, suggestionReason:'Suggested: ${task.priority.label} · $reason\nReview all fields and steps before saving.',
      )));
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'Unable to prepare a draft. Try a shorter request.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tasks = ref.watch(tasksProvider);
    final now = ref.watch(nowProvider);
    final plan = dailyPlan(tasks,now,budget ?? 0);
    final used = plan.fold<int>(0,(sum,t) => sum+estimate(t));
    final style = Theme.of(context).textTheme;
    final color = Theme.of(context).colorScheme.primary;
    const gap = SizedBox(height:12);
    return SafeArea(child:ListView(
      padding:const EdgeInsets.fromLTRB(20,20,20,100),
      children:[
        Text('Smart Assistant',style:style.headlineMedium),
        Text('Offline · English rules · No generative AI',style:style.bodySmall),
        gap,
        SoftCard(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text('What needs doing?',style:style.titleMedium),
          gap,
          TextField(controller:input, enabled:!busy, minLines:2,maxLines:5,maxLength:500,
            decoration:InputDecoration(errorText:error,errorMaxLines:3,
              hintText:'Study five chapters for my exam next Friday')),
          FilledButton.icon(onPressed:busy ? null : preview,
            icon:const Icon(Icons.auto_awesome_outlined),label:const Text('Preview task')),
        ])),
        gap,
        SoftCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('Today’s plan',style:style.titleMedium),
          gap,
          TextFormField(initialValue:'120',keyboardType:TextInputType.number,
            decoration:InputDecoration(labelText:'Available minutes',errorText:budget == null ? 'Enter 1–1440 minutes' : null),
            onChanged:(v) {
              final n = int.tryParse(v);
              setState(() => budget = n != null && n > 0 && n <= 1440 ? n : null);
            }),
          gap,
          if (budget != null) ...[
            LinearProgressIndicator(value:used/budget!),
            gap,
            Text('$used of $budget min · 30 min if unspecified',style:style.bodySmall),
            if (plan.isEmpty) Text(tasks.any((t) => !t.completed) ? 'No available task fits today.' : 'No pending tasks.'),
            for (final t in plan) ListTile(
              contentPadding:EdgeInsets.zero,
              title:Text(t.title),
              subtitle:Text([t.priority.label,if(t.dueDate != null) formatDate(t.dueDate!)].join(' · ')),
              trailing:Text('${estimate(t)} min',style:TextStyle(color:color)),
              onTap:() => Navigator.push(context,slideRoute(TaskEditorScreen(task:t))),
            ),
          ],
        ])),
        gap,
        SoftCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('This week',style:style.titleMedium),
          gap,
          Text(weeklySummary(tasks,now)),
        ])),
      ],
    ));
  }
}

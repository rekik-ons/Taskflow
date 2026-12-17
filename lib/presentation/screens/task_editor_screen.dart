import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../domain/task.dart';
import '../providers/providers.dart';
import '../widgets/common.dart';
import '../widgets/task_card.dart';

const _durations = [0, 15, 30, 45, 60, 90, 120];
const _recurrenceLabels = {
  RecurrenceType.none: 'Never',
  RecurrenceType.daily: 'Daily',
  RecurrenceType.weekly: 'Weekly',
  RecurrenceType.monthly: 'Monthly',
  RecurrenceType.yearly: 'Yearly',
  RecurrenceType.custom: 'Custom',
};

class TaskEditorScreen extends ConsumerStatefulWidget {
  const TaskEditorScreen({super.key, this.task, this.initialDate, this.suggestionReason});
  final String? suggestionReason;
  final Task? task;

  /// Pre-selected due date when creating a task (e.g. from the calendar).
  final DateTime? initialDate;

  @override
  ConsumerState<TaskEditorScreen> createState() => _TaskEditorScreenState();
}

class _TaskEditorScreenState extends ConsumerState<TaskEditorScreen> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.task?.title);
  late final _desc = TextEditingController(text: widget.task?.description);
  late final _notes = TextEditingController(text: widget.task?.notes);
  late DateTime? _start = widget.task?.startDate;
  late final _files = <TaskAttachment>[...?widget.task?.attachments];
  bool _picking = false;

  Future<void> _attach() async {
    setState(() => _picking = true);
    try {
      final result = await FilePicker.platform.pickFiles(withData: true);
      if (!mounted || result == null) return;
      final file = result.files.single;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty || bytes.length > 1048576) {
        _warn('Choose a non-empty file up to 1 MiB.');
        return;
      }
      if (_files.any((a) => a.name == file.name)) {
        _warn('Remove the existing file with this name first.');
        return;
      }
      setState(() => _files.add(TaskAttachment(file.name, base64Encode(bytes))));
    } catch (_) {
      if (mounted) _warn('Cannot read this file. Try a local copy.');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _export(TaskAttachment file) async {
    try {
      await FilePicker.platform.saveFile(
        fileName: file.name.split(RegExp(r'[/\\]')).last,
        bytes: base64Decode(file.data),
      );
    } catch (_) {
      if (mounted) _warn('Unable to export this attachment.');
    }
  }

  Future<void> _customReminder() async {
    final form = GlobalKey<FormState>();
    var value = '';
    final minutes = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Custom reminder'),
        content: Form(key: form, child: TextFormField(
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Minutes before deadline', hintText: 'e.g. 90'),
          onChanged: (v) => value = v,
          validator: (v) {
            final m = int.tryParse(v ?? '');
            return m == null || m < 1 || m > 10080 ? 'Enter 1–10080 minutes' : null;
          },
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () {
            if (form.currentState!.validate()) Navigator.pop(ctx, int.parse(value));
          }, child: const Text('Add')),
        ],
      ),
    );
    if (mounted && minutes != null) setState(() => _reminders.add(minutes));
  }

  Future<void> _pickStart() async {
    final now = DateTime.now();
    final initial = _start ?? _due ?? now;
    final picked = await showDatePicker(
      context: context, helpText: 'Start date', initialDate: initial,
      firstDate: DateTime(initial.year < now.year - 5 ? initial.year : now.year - 5),
      lastDate: DateTime(initial.year > now.year ? initial.year + 5 : now.year + 5, 12, 31),
    );
    if (mounted && picked != null) setState(() => _start = dateOnly(picked));
  }

  final _subtaskCtrl = TextEditingController();
  late String _category = widget.task?.categoryId ?? 'personal';
  late Priority _priority = widget.task?.priority ?? Priority.medium;
  late DateTime? _due = widget.task?.dueDate ?? widget.initialDate;
  late int? _time = widget.task?.timeMinutes;
  late int _duration = widget.task?.durationMinutes ?? 0;
  late Recurrence _recurrence = widget.task?.recurrence ?? Recurrence.none;
  late Set<int> _reminders = {...?widget.task?.reminders};
  late List<Subtask> _subtasks = [...?widget.task?.subtasks];

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _notes.dispose();
    _subtaskCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final initial = _due ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(initial.year < now.year - 5 ? initial.year : now.year - 5),
      lastDate: DateTime(initial.year > now.year ? initial.year + 5 : now.year + 5, 12, 31),
    );
    if (mounted && picked != null) setState(() => _due = dateOnly(picked));
  }

  Future<void> _pickTime() async {
    final initial = _time ?? defaultDueMinutes;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial ~/ 60, minute: initial % 60),
    );
    if (picked == null) return;
    setState(() {
      _time = picked.hour * 60 + picked.minute;
      _due ??= dateOnly(DateTime.now());
    });
  }

  void _addSubtask() {
    final text = _subtaskCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() => _subtasks = [..._subtasks, Subtask(id: newId(), title: text)]);
    _subtaskCtrl.clear();
  }

  void _warn(String message) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(message)));

  bool _saving = false;

  Future<void> _save() async {
    if (_saving || _picking) return;
    if (_start != null && _due != null && _start!.isAfter(dateOnly(_due!))) {
      return _warn('Start date must be on or before the deadline.');
    }
    if (_title.text.trim().isEmpty || _subtasks.any((s) => s.title.trim().isEmpty)) {
      return _warn("Enter a title and remove or complete empty steps.");
    }
    if (!_form.currentState!.validate()) return;
    if (_due == null && _recurrence.isRecurring) {
      return _warn('Recurring tasks need a due date.');
    }
    if (_due == null && _reminders.isNotEmpty) {
      return _warn('Set a due date to use reminders.');
    }
    _addSubtask(); // keep a half-typed subtask instead of silently dropping it
    final reminders = _reminders.toList()..sort();
    final base = widget.task;
    final task = base == null
        ? Task(
            id: newId(),
            title: _title.text.trim(),
            description: _desc.text.trim(),
            notes: _notes.text.trim(),
            attachments: List.unmodifiable(_files),
            startDate: _start,
            categoryId: _category,
            priority: _priority,
            dueDate: _due,
            timeMinutes: _time,
            durationMinutes: _duration,
            recurrence: _recurrence,
            reminders: reminders,
            subtasks: _subtasks,
            createdAt: DateTime.now(),
          )
        : base.copyWith(
            clearStart: _start == null,
            title: _title.text.trim(),
            description: _desc.text.trim(),
            notes: _notes.text.trim(),
            attachments: List.unmodifiable(_files),
            startDate: _start,
            categoryId: _category,
            priority: _priority,
            dueDate: _due,
            clearDueDate: _due == null,
            timeMinutes: _time,
            clearTime: _time == null,
            durationMinutes: _duration,
            recurrence: _recurrence,
            reminders: reminders,
            subtasks: _subtasks,
          );
    setState(() => _saving = true);
    try {
      await ref.read(tasksProvider.notifier).upsert(task);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      _warn('Could not save locally. Please retry.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = widget.suggestionReason != null;
    final editing = widget.task != null && !preview;
    final cats = ref.watch(categoriesProvider);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final label = tt.titleSmall?.copyWith(fontWeight: FontWeight.w700);

    final draft = Task(
      id: widget.task?.id ?? '_new',
      title: '',
      categoryId: _category,
      createdAt: DateTime.now(),
      dueDate: _due,
      timeMinutes: _time,
      durationMinutes: _duration,
    );
    final clashes = (_due == null || _time == null)
        ? const <Task>[]
        : ref.watch(tasksProvider).where(draft.conflictsWith).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(preview ? 'Review suggestion' : editing ? 'Edit task' : 'New task'),
        actions: [
          if (editing) ...[
            IconButton(
              tooltip: 'Duplicate',
              icon: const Icon(Icons.copy_rounded),
              onPressed: () {
                ref.read(tasksProvider.notifier).duplicate(widget.task!);
                Navigator.pop(context);
              },
            ),
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () {
                deleteWithUndo(context, ref, widget.task!);
                Navigator.pop(context);
              },
            ),
          ],
        ],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            if (preview) Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(widget.suggestionReason!, style: tt.bodyMedium),
            ),
            TextFormField(
              controller: _title,
              autofocus: !editing && !preview,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Title'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Please enter a title' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _desc,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            const SizedBox(height: 22),
            TextFormField(
              controller: _notes, minLines: 2, maxLines: 6,
              decoration: const InputDecoration(labelText: 'Notes', hintText: 'Ideas, references or next steps'),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _picking || _files.length >= 3 ? null : _attach,
              icon: const Icon(Icons.attach_file_rounded),
              label: Text('Attach file (${_files.length}/3 · 1 MiB each)'),
            ),
            for (final file in _files)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.download_outlined),
                title: Text(file.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: const Text('Save a copy'),
                onTap: () => _export(file),
                trailing: IconButton(
                  tooltip: 'Remove attachment', icon: const Icon(Icons.close_rounded),
                  onPressed: () => setState(() => _files.remove(file)),
                ),
              ),
            const SizedBox(height: 16),
            Text('Category', style: label),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final c in cats)
                ChoiceChip(
                  label: Text(c.name),
                  avatar: Icon(categoryIcons[c.iconKey], size: 16, color: Color(c.colorValue)),
                  selected: _category == c.id,
                  onSelected: (_) => setState(() => _category = c.id),
                ),
            ]),
            const SizedBox(height: 22),
            Text('Priority', style: label),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              for (final p in Priority.values)
                ChoiceChip(
                  label: Text(p.label),
                  selected: _priority == p,
                  selectedColor: AppColors.priority(p).withValues(alpha: 0.2),
                  onSelected: (_) => setState(() => _priority = p),
                ),
            ]),
            const SizedBox(height: 22),
            Text('When', style: label),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              OutlinedButton.icon(
                onPressed: _pickStart,
                icon: const Icon(Icons.play_circle_outline),
                label: Text(_start == null ? 'Add start date' : 'Starts ${formatDate(_start!)}'),
              ),
              if (_start != null)
                IconButton(
                  tooltip: 'Remove start date',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => setState(() => _start = null),
                ),
              OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.event_rounded),
                label: Text(_due == null ? 'Add due date' : 'Due ${formatDate(_due!)}'),
              ),
              OutlinedButton.icon(
                onPressed: _pickTime,
                icon: const Icon(Icons.schedule_rounded),
                label: Text(_time == null ? 'Add time' : formatTime(_time!)),
              ),
              if (_time != null)
                IconButton(
                  tooltip: 'Remove time',
                  icon: const Icon(Icons.timer_off_outlined),
                  onPressed: () => setState(() => _time = null),
                ),
              if (_due != null)
                IconButton(
                  tooltip: 'Remove due date',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => setState(() {
                    _due = null;
                    _time = null;
                  }),
                ),
            ]),
            ...[
              const SizedBox(height: 14),
              Text('Estimated duration', style: label),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final d in {..._durations, _duration})
                  ChoiceChip(
                    label: Text(d == 0 ? 'Not set' : d < 60 ? '$d min' : '${d / 60} h'.replaceAll('.0', '')),
                    selected: _duration == d,
                    onSelected: (_) => setState(() => _duration = d),
                  ),
              ]),
            ],
            if (clashes.isNotEmpty) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF76808).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(Icons.warning_amber_rounded, color: Color(0xFFF76808)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Overlaps with: ${clashes.map((t) => '${t.title} (${formatTime(t.timeMinutes!)})').join(', ')}',
                      style: tt.bodySmall,
                    ),
                  ),
                ]),
              ),
            ],
            const SizedBox(height: 22),
            Text('Repeat', style: label),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in _recurrenceLabels.entries)
                ChoiceChip(
                  label: Text(e.value),
                  selected: _recurrence.type == e.key,
                  onSelected: (_) => setState(() => _recurrence = Recurrence(
                        type: e.key,
                        interval: e.key == RecurrenceType.custom ? (_recurrence.interval) : 1,
                      )),
                ),
            ]),
            if (_recurrence.type == RecurrenceType.custom)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(children: [
                  const Text('Every'),
                  IconButton(
                    tooltip: 'Fewer days',
                    icon: const Icon(Icons.remove_circle_outline_rounded),
                    onPressed: _recurrence.interval > 1
                        ? () => setState(() =>
                            _recurrence = Recurrence(type: RecurrenceType.custom, interval: _recurrence.interval - 1))
                        : null,
                  ),
                  Text('${_recurrence.interval}', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  IconButton(
                    tooltip: 'More days',
                    icon: const Icon(Icons.add_circle_outline_rounded),
                    onPressed: _recurrence.interval < 365
                        ? () => setState(() =>
                            _recurrence = Recurrence(type: RecurrenceType.custom, interval: _recurrence.interval + 1))
                        : null,
                  ),
                  Text(_recurrence.interval == 1 ? 'day' : 'days'),
                ]),
              ),
            const SizedBox(height: 22),
            Text('Reminders', style: label),
            const SizedBox(height: 4),
            Text(
              'Use the Home bell to enable system alerts. Without a time, the deadline is 09:00.',
              style: tt.bodySmall?.copyWith(color: cs.outline),
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              ActionChip(label: const Text('+ Custom'), onPressed: _customReminder),
              for (final m in ({...reminderOptions, ..._reminders}.toList()..sort()))
                FilterChip(
                  label: Text(reminderLabel(m)),
                  selected: _reminders.contains(m),
                  onSelected: (on) => setState(() => on ? _reminders.add(m) : _reminders.remove(m)),
                ),
            ]),
            const SizedBox(height: 22),
            Row(children: [
              Text('Subtasks', style: label),
              const Spacer(),
              if (_subtasks.isNotEmpty)
                Text('${_subtasks.where((s) => s.done).length}/${_subtasks.length}',
                    style: tt.labelMedium?.copyWith(color: cs.outline, fontWeight: FontWeight.w700)),
            ]),
            if (_subtasks.isNotEmpty) ...[
              const SizedBox(height: 8),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: _subtasks.where((s) => s.done).length / _subtasks.length),
                duration: const Duration(milliseconds: 300),
                builder: (context, v, _) => ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(value: v, minHeight: 6),
                ),
              ),
            ],
            for (final s in _subtasks)
              Row(key: ValueKey(s.id), children: [
                Checkbox(
                  value: s.done,
                  onChanged: (v) => setState(() => _subtasks = [
                        for (final x in _subtasks) x.id == s.id ? x.copyWith(done: v ?? false) : x,
                      ]),
                ),
                Expanded(
                  child: (preview || editing) ? TextFormField(
                    initialValue: s.title,
                    validator: (v) => (v ?? '').trim().isEmpty ? 'Enter a step or remove it' : null,
                    onChanged: (v) => _subtasks = [
                      for (final x in _subtasks) x.id == s.id ? x.copyWith(title:v.trim()) : x,
                    ],
                  ) : Text(s.title,
                      style: TextStyle(
                        decoration: s.done ? TextDecoration.lineThrough : null,
                        color: s.done ? cs.outline : null,
                      )),
                ),
                IconButton(
                  tooltip: 'Remove subtask',
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => setState(() => _subtasks = _subtasks.where((x) => x.id != s.id).toList()),
                ),
              ]),
            const SizedBox(height: 8),
            TextField(
              controller: _subtaskCtrl,
              textCapitalization: TextCapitalization.sentences,
              onSubmitted: (_) => _addSubtask(),
              decoration: InputDecoration(
                hintText: 'Add a subtask',
                suffixIcon: IconButton(
                  tooltip: 'Add subtask',
                  icon: const Icon(Icons.add_rounded),
                  onPressed: _addSubtask,
                ),
              ),
            ),
            const SizedBox(height: 32),
            FilledButton(
              onPressed: _saving || _picking ? null : _save,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              ),
              child: Text(preview ? 'Approve and create' : editing ? 'Save changes' : 'Create task'),
            ),
          ],
        ),
      ),
    );
  }
}

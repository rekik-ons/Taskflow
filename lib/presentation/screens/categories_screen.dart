import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/category.dart';
import '../providers/providers.dart';
import '../widgets/common.dart';

const _palette = [
  0xFF7C5CFC, 0xFF3E63DD, 0xFFD6409F, 0xFF30A46C, 0xFFF76808,
  0xFF12A594, 0xFFE5484D, 0xFFF5B031, 0xFF8B8D98, 0xFF0091FF,
];

Future<void> _openSheet(BuildContext context, {Category? category}) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CategorySheet(category: category),
    );

class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cats = ref.watch(categoriesProvider);
    final tasks = ref.watch(tasksProvider);
    final tt = Theme.of(context).textTheme;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 120),
        children: [
          Row(children: [
            Expanded(child: Text('Categories', style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w700))),
            IconButton.filledTonal(
              tooltip: 'New category',
              onPressed: () => _openSheet(context),
              icon: const Icon(Icons.add_rounded),
            ),
          ]),
          const SizedBox(height: 16),
          for (final c in cats)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SoftCard(
                onTap: () => _openSheet(context, category: c),
                child: Row(children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Color(c.colorValue).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(categoryIcons[c.iconKey] ?? Icons.label_outline, color: Color(c.colorValue)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(c.name, style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                      Text('${tasks.where((t) => t.categoryId == c.id).length} tasks',
                          style: tt.bodySmall?.copyWith(color: Theme.of(context).colorScheme.outline)),
                    ]),
                  ),
                  if (c.id != 'other')
                    IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: Text('Delete "${c.name}"?'),
                          content: const Text('Its tasks will be moved to "Other".'),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                            FilledButton(
                              onPressed: () {
                                ref.read(categoriesProvider.notifier).remove(c.id);
                                Navigator.pop(ctx);
                              },
                              child: const Text('Delete'),
                            ),
                          ],
                        ),
                      ),
                    ),
                ]),
              ),
            ),
        ],
      ),
    );
  }
}

class _CategorySheet extends ConsumerStatefulWidget {
  const _CategorySheet({this.category});
  final Category? category;

  @override
  ConsumerState<_CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends ConsumerState<_CategorySheet> {
  late final _name = TextEditingController(text: widget.category?.name);
  late int _color = widget.category?.colorValue ?? _palette.first;
  late String _icon = widget.category?.iconKey ?? 'star';

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final n = ref.read(categoriesProvider.notifier);
    final c = widget.category;
    c == null
        ? n.add(name, _color, _icon)
        : n.save(c.copyWith(name: name, colorValue: _color, iconKey: _icon));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.category == null ? 'New category' : 'Edit category',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            autofocus: widget.category == null,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Name'),
          ),
          const SizedBox(height: 16),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final c in _palette)
              GestureDetector(
                onTap: () => setState(() => _color = c),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: Color(c),
                    shape: BoxShape.circle,
                    border: Border.all(color: _color == c ? cs.onSurface : Colors.transparent, width: 3),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in categoryIcons.entries)
              ChoiceChip(
                showCheckmark: false,
                label: Icon(e.value, size: 20, color: _icon == e.key ? Color(_color) : null),
                selected: _icon == e.key,
                onSelected: (_) => setState(() => _icon = e.key),
              ),
          ]),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _save,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            child: const Text('Save'),
          ),
        ]),
      ),
    );
  }
}

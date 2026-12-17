class Category {
  const Category({
    required this.id,
    required this.name,
    required this.colorValue,
    required this.iconKey,
    this.order = 0,
  });

  final String id;
  final String name;
  final int colorValue;
  final String iconKey;
  final int order;

  Category copyWith({String? name, int? colorValue, String? iconKey}) => Category(
        id: id,
        name: name ?? this.name,
        colorValue: colorValue ?? this.colorValue,
        iconKey: iconKey ?? this.iconKey,
        order: order,
      );

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'color': colorValue, 'icon': iconKey, 'order': order};

  factory Category.fromJson(Map<String, dynamic> j) => Category(
        id: j['id'] as String,
        name: j['name'] as String,
        colorValue: j['color'] as int,
        iconKey: j['icon'] as String,
        order: j['order'] as int,
      );
}

const defaultCategories = [
  Category(id: 'work', name: 'Work', colorValue: 0xFF7C5CFC, iconKey: 'work', order: 0),
  Category(id: 'studies', name: 'Studies', colorValue: 0xFF3E63DD, iconKey: 'school', order: 1),
  Category(id: 'personal', name: 'Personal', colorValue: 0xFFD6409F, iconKey: 'person', order: 2),
  Category(id: 'health', name: 'Health', colorValue: 0xFF30A46C, iconKey: 'heart', order: 3),
  Category(id: 'shopping', name: 'Shopping', colorValue: 0xFFF76808, iconKey: 'cart', order: 4),
  Category(id: 'finance', name: 'Finance', colorValue: 0xFF12A594, iconKey: 'wallet', order: 5),
  Category(id: 'other', name: 'Other', colorValue: 0xFF8B8D98, iconKey: 'more', order: 6),
];

extension CategoryLookup on List<Category> {
  /// Falls back to "Other" if the category no longer exists.
  Category byId(String id) => firstWhere(
        (c) => c.id == id,
        orElse: () => firstWhere((c) => c.id == 'other', orElse: () => first),
      );
}

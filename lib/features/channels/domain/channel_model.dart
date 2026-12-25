class ChannelModel {
  final String id;
  final String name;
  final String? description;
  final String iconName;
  final int sortOrder;

  const ChannelModel({
    required this.id,
    required this.name,
    this.description,
    required this.iconName,
    required this.sortOrder,
  });

  factory ChannelModel.fromMap(Map<String, dynamic> map) {
    return ChannelModel(
      id: map['id'] as String,
      name: map['name'] as String,
      description: map['description'] as String?,
      iconName: (map['icon_name'] as String?) ?? 'tag',
      sortOrder: (map['sort_order'] as int?) ?? 0,
    );
  }
}

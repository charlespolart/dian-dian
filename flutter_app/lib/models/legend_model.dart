class LegendModel {
  final String id;
  final String pageId;
  final String color;
  final String label;
  final int position;
  final String createdAt;

  /// Its settings (chantier 5): in the scale of the tracker or apart (a
  /// « Malade » outside « from more to less »), the « nothing » colour of a
  /// template, and its place in the template (null: added by the person).
  final bool inScale;
  final bool nothing;
  final int? templateSlot;

  const LegendModel({
    required this.id,
    required this.pageId,
    required this.color,
    required this.label,
    required this.position,
    required this.createdAt,
    this.inScale = true,
    this.nothing = false,
    this.templateSlot,
  });

  factory LegendModel.fromJson(Map<String, dynamic> json) {
    return LegendModel(
      id: json['id'] as String,
      pageId: (json['pageId'] ?? json['page_id'] ?? '') as String,
      color: (json['color'] ?? '') as String,
      label: (json['label'] ?? '') as String,
      position: (json['position'] ?? 0) as int,
      createdAt: (json['createdAt'] ?? json['created_at'] ?? '') as String,
      inScale: (json['inScale'] ?? true) as bool,
      nothing: (json['nothing'] ?? false) as bool,
      templateSlot: json['templateSlot'] as int?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'page_id': pageId,
      'color': color,
      'label': label,
      'position': position,
      'created_at': createdAt,
      'inScale': inScale,
      'nothing': nothing,
      'templateSlot': templateSlot,
    };
  }

  LegendModel copyWith({
    String? id,
    String? pageId,
    String? color,
    String? label,
    int? position,
    String? createdAt,
    bool? inScale,
  }) {
    return LegendModel(
      id: id ?? this.id,
      pageId: pageId ?? this.pageId,
      color: color ?? this.color,
      label: label ?? this.label,
      position: position ?? this.position,
      createdAt: createdAt ?? this.createdAt,
      inScale: inScale ?? this.inScale,
      nothing: nothing,
      templateSlot: templateSlot,
    );
  }
}

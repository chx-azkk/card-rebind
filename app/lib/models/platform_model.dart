class PlatformModel {
  final String id;
  final String name;
  final String? category;
  final String? iconUrl;
  final bool isOfficial;
  final String? createdBy;
  final DateTime createdAt;

  PlatformModel({
    required this.id,
    required this.name,
    this.category,
    this.iconUrl,
    this.isOfficial = true,
    this.createdBy,
    required this.createdAt,
  });

  factory PlatformModel.fromJson(Map<String, dynamic> json) {
    return PlatformModel(
      id: json['id'] as String,
      name: json['name'] as String,
      category: json['category'] as String?,
      iconUrl: json['icon_url'] as String?,
      isOfficial: json['is_official'] as bool? ?? true,
      createdBy: json['created_by'] as String?,
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'category': category,
      'icon_url': iconUrl,
      'is_official': isOfficial,
      if (createdBy != null) 'created_by': createdBy,
      'created_at': createdAt.toIso8601String(),
    };
  }

  static const Map<String, int> categoryColors = {
    '电商': 0xFF4F6AFF,
    '社交': 0xFF00C9A7,
    '金融': 0xFFFFAA33,
    '出行': 0xFF7B61FF,
    '生活': 0xFFFF6B6B,
    '工具': 0xFF36CFC9,
    '游戏': 0xFF9254DE,
    '教育': 0xFF597EF7,
    '医疗': 0xFF73D13D,
    '娱乐': 0xFFEB2F96,
    '其他': 0xFF8C8C8C,
  };
}

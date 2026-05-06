class BindingModel {
  final String id;
  final String userId;
  final String platformId;
  final String phoneNumber;
  final String source; // auto, manual, import
  final double? confidence;
  final String status; // confirmed, pending
  final String? rawSmsText;
  final DateTime identifiedAt;
  final DateTime createdAt;

  // 关联的平台信息（非数据库字段，查询时 JOIN 填充）
  final String? platformName;
  final String? platformCategory;

  BindingModel({
    required this.id,
    required this.userId,
    required this.platformId,
    required this.phoneNumber,
    this.source = 'auto',
    this.confidence,
    this.status = 'confirmed',
    this.rawSmsText,
    required this.identifiedAt,
    required this.createdAt,
    this.platformName,
    this.platformCategory,
  });

  factory BindingModel.fromJson(Map<String, dynamic> json) {
    final platformRef = json['platforms'] as Map<String, dynamic>?;
    return BindingModel(
      id: json['id'] as String,
      userId: json['user_id'] as String? ?? 'local_device',
      platformId: json['platform_id'] as String,
      phoneNumber: json['phone_number'] as String,
      source: json['source'] as String? ?? 'auto',
      confidence: (json['confidence'] as num?)?.toDouble(),
      status: json['status'] as String? ?? 'confirmed',
      rawSmsText: json['raw_sms_text'] as String?,
      identifiedAt: DateTime.parse(
          json['identified_at'] as String? ?? json['created_at'] as String),
      createdAt: DateTime.parse(json['created_at'] as String),
      platformName:
          platformRef?['name'] as String? ?? json['platform_name'] as String?,
      platformCategory: platformRef?['category'] as String? ??
          json['platform_category'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'platform_id': platformId,
      'phone_number': phoneNumber,
      'source': source,
      if (confidence != null) 'confidence': confidence,
      'status': status,
      if (rawSmsText != null) 'raw_sms_text': rawSmsText,
      'identified_at': identifiedAt.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
      if (platformName != null) 'platform_name': platformName,
      if (platformCategory != null) 'platform_category': platformCategory,
    };
  }

  bool get needsConfirm => status == 'pending';

  String get sourceLabel {
    switch (source) {
      case 'auto':
        return '自动识别';
      case 'manual':
        return '手动添加';
      case 'import':
        return '导入';
      default:
        return source;
    }
  }
}

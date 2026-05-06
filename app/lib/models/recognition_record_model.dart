import 'sms_model.dart';

class RecognitionRecordModel {
  final String id;
  final SmsMessage sms;
  final IdentifyResult result;
  final String source;
  final String? engine;
  final DateTime identifiedAt;

  const RecognitionRecordModel({
    required this.id,
    required this.sms,
    required this.result,
    required this.source,
    required this.identifiedAt,
    this.engine,
  });

  factory RecognitionRecordModel.fromJson(Map<String, dynamic> json) {
    return RecognitionRecordModel(
      id: json['id'] as String,
      sms: SmsMessage(
        content: (json['raw_sms_text'] as String?) ?? '',
        sender: json['sms_sender'] as String?,
        receivedAt: json['identified_at'] != null
            ? DateTime.tryParse(json['identified_at'] as String)
            : null,
        hash: json['sms_hash'] as String?,
        subscriptionId: json['subscription_id'] as int?,
        simSlot: json['sim_slot'] as int?,
        phoneNumber: json['phone_number'] as String?,
      ),
      result: IdentifyResult(
        platformName: json['platform_name'] as String?,
        isBindAction: json['is_bind_action'] as bool? ?? false,
        confidence: (json['confidence'] as num?)?.toDouble(),
        reason: json['reason'] as String?,
        needsConfirm: json['needs_confirm'] as bool? ?? false,
      ),
      source: (json['source'] as String?) ?? 'foreground',
      engine: json['engine'] as String?,
      identifiedAt: json['identified_at'] != null
          ? DateTime.parse(json['identified_at'] as String)
          : DateTime.now(),
    );
  }
}

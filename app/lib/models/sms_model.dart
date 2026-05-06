class SmsMessage {
  final String? id;
  final String content;
  final String? sender;
  final DateTime? receivedAt;
  final String? hash;
  final int? subscriptionId;
  final int? simSlot;
  final String? phoneNumber;

  SmsMessage({
    this.id,
    required this.content,
    this.sender,
    this.receivedAt,
    this.hash,
    this.subscriptionId,
    this.simSlot,
    this.phoneNumber,
  });

  factory SmsMessage.fromJson(Map<String, dynamic> json) {
    return SmsMessage(
      id: json['id'] as String?,
      content: json['content'] as String,
      sender: json['sender'] as String?,
      receivedAt: json['received_at'] != null
          ? DateTime.parse(json['received_at'] as String)
          : null,
      hash: json['sms_hash'] as String?,
      subscriptionId: json['subscription_id'] as int?,
      simSlot: json['sim_slot'] as int?,
      phoneNumber: json['phone_number'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'content': content,
      if (sender != null) 'sender': sender,
      if (receivedAt != null) 'received_at': receivedAt!.toIso8601String(),
      if (hash != null) 'sms_hash': hash,
      if (subscriptionId != null) 'subscription_id': subscriptionId,
      if (simSlot != null) 'sim_slot': simSlot,
      if (phoneNumber != null) 'phone_number': phoneNumber,
    };
  }

  String get simLabel {
    if (simSlot != null && simSlot! >= 0) {
      if (simSlot == 0) return '主卡';
      if (simSlot == 1) return '副卡';
      return 'SIM${simSlot! + 1}';
    }
    if (subscriptionId != null && subscriptionId! >= 0) {
      return 'SIM ${subscriptionId!}';
    }
    return '未识别';
  }
}

class IdentifyResult {
  final String? platformName;
  final bool isBindAction;
  final double? confidence;
  final String? reason;
  final bool needsConfirm;

  IdentifyResult({
    this.platformName,
    this.isBindAction = false,
    this.confidence,
    this.reason,
    this.needsConfirm = false,
  });

  @override
  String toString() {
    return 'IdentifyResult(platform: $platformName, isBind: $isBindAction, confidence: $confidence, needsConfirm: $needsConfirm)';
  }
}

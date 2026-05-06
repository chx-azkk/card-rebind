import 'dart:io';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:crypto/crypto.dart';

import '../models/sms_model.dart';

/// 短信读取服务
class SmsReaderService {
  static const MethodChannel _channel =
      MethodChannel('com.cardrebind/sms_method');
  static Stream<SmsMessage>? _sharedSmsStream;

  /// 是否支持自动读取，仅 Android 可用
  static bool get supportsAutoRead => Platform.isAndroid;

  static Future<bool> hasCorePermissions() async {
    if (!Platform.isAndroid) return false;
    final smsStatus = await Permission.sms.status;
    final phoneStatus = await Permission.phone.status;
    return smsStatus.isGranted && phoneStatus.isGranted;
  }

  /// 读取历史短信，仅 Android 可用
  static Future<List<SmsMessage>> readSmsHistory({
    int limit = 100,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    if (!Platform.isAndroid) return [];

    try {
      final List<dynamic> result = await _channel.invokeMethod(
        'readSmsHistory',
        {
          if (startDate == null && endDate == null) 'limit': limit,
          if (startDate != null) 'start_date': startDate.millisecondsSinceEpoch,
          if (endDate != null) 'end_date': endDate.millisecondsSinceEpoch,
        },
      );
      return result
          .map(
            (sms) => SmsMessage(
              content: sms['body'] as String,
              sender: sms['address'] as String?,
              receivedAt: sms['date'] != null
                  ? DateTime.fromMillisecondsSinceEpoch(sms['date'] as int)
                  : null,
              hash: _buildSmsHash(
                sender: sms['address'] as String?,
                body: sms['body'] as String,
                dateMillis: (sms['date'] as num?)?.toInt(),
                subscriptionId: (sms['subscription_id'] as num?)?.toInt(),
              ),
              subscriptionId: (sms['subscription_id'] as num?)?.toInt(),
              simSlot: (sms['sim_slot'] as num?)?.toInt(),
              phoneNumber: (sms['phone_number'] as String?)?.trim(),
            ),
          )
          .toList();
    } on PlatformException {
      return [];
    }
  }

  /// 请求短信与卡信息权限，仅 Android 可用
  static Future<bool> requestSmsPermission() async {
    if (!Platform.isAndroid) return false;

    if (await hasCorePermissions()) {
      await _ensureAuxiliaryPermissions();
      return true;
    }

    final requested = await [Permission.sms, Permission.phone].request();
    final smsGranted = requested[Permission.sms]?.isGranted ?? false;
    final phoneGranted = requested[Permission.phone]?.isGranted ?? false;
    if (smsGranted && phoneGranted) {
      await _ensureAuxiliaryPermissions();
      return true;
    }

    if ((requested[Permission.sms]?.isPermanentlyDenied ?? false) ||
        (requested[Permission.phone]?.isPermanentlyDenied ?? false)) {
      await openAppSettings();
    }
    return false;
  }

  static Future<void> _ensureAuxiliaryPermissions() async {
    final notification = await Permission.notification.status;
    if (!notification.isGranted) {
      await Permission.notification.request();
    }
  }

  /// 开始监听新短信，仅 Android 可用
  static Stream<SmsMessage> startListening() {
    if (!Platform.isAndroid) {
      return const Stream.empty();
    }

    return _sharedSmsStream ??= const EventChannel('com.cardrebind/sms_event')
        .receiveBroadcastStream()
        .map((event) {
      final sms = event as Map;
      return SmsMessage(
        content: sms['body'] as String,
        sender: (sms['address'] ?? sms['sender']) as String?,
        receivedAt: sms['date'] != null
            ? DateTime.fromMillisecondsSinceEpoch(sms['date'] as int)
            : DateTime.now(),
        hash: _buildSmsHash(
          sender: (sms['address'] ?? sms['sender']) as String?,
          body: sms['body'] as String,
          dateMillis: (sms['date'] as num?)?.toInt(),
          subscriptionId: (sms['subscription_id'] as num?)?.toInt(),
        ),
        subscriptionId: (sms['subscription_id'] as num?)?.toInt(),
        simSlot: (sms['sim_slot'] as num?)?.toInt(),
        phoneNumber: (sms['phone_number'] as String?)?.trim(),
      );
    }).asBroadcastStream();
  }

  /// 手动解析短信文本
  static SmsMessage parseManualInput(String text) {
    return SmsMessage(
      content: text.trim(),
      receivedAt: DateTime.now(),
    );
  }

  static String _buildSmsHash({
    required String? sender,
    required String body,
    required int? dateMillis,
    required int? subscriptionId,
  }) {
    final raw = [
      sender ?? '',
      body,
      (dateMillis ?? 0).toString(),
      (subscriptionId ?? -1).toString(),
    ].join('|');
    return sha256.convert(utf8.encode(raw)).toString();
  }
}

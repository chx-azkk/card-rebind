import '../models/recognition_record_model.dart';
import '../models/sms_model.dart';
import 'local_store_service.dart';
import 'sensitive_data_service.dart';

class RecognitionRecordService {
  static Future<List<RecognitionRecordModel>> getRecords(
      {int limit = 200}) async {
    final items = await Future.wait(
      LocalStoreService.recognitionRecordsBox.values
          .whereType<Map>()
          .map<Future<RecognitionRecordModel>>(
            (json) async => RecognitionRecordModel.fromJson(
              await _decryptRecognitionRow(Map<String, dynamic>.from(json)),
            ),
          ),
    );

    items.sort((a, b) => b.identifiedAt.compareTo(a.identifiedAt));
    if (items.length <= limit) return items;
    return items.take(limit).toList();
  }

  static Future<RecognitionRecordModel?> addRecord({
    required SmsMessage sms,
    required IdentifyResult result,
    required String source,
    required String engine,
  }) async {
    final smsHash = sms.hash?.trim();
    if (smsHash != null && smsHash.isNotEmpty) {
      for (final raw
          in LocalStoreService.recognitionRecordsBox.values.whereType<Map>()) {
        final json = Map<String, dynamic>.from(raw);
        if ((json['sms_hash'] as String?)?.trim() == smsHash) {
          return RecognitionRecordModel.fromJson(
            await _decryptRecognitionRow(json),
          );
        }
      }
    }

    final id = LocalStoreService.newId();
    final timestamp = sms.receivedAt ?? DateTime.now();
    final payload = <String, dynamic>{
      'id': id,
      'platform_name': result.platformName,
      'phone_number': await SensitiveDataService.encryptNullable(
        (sms.phoneNumber ?? '').trim().isEmpty ? null : sms.phoneNumber!.trim(),
        context: 'recognition_records.phone_number',
      ),
      'phone_number_hash': await SensitiveDataService.blindIndexPhone(
        (sms.phoneNumber ?? '').trim().isEmpty ? null : sms.phoneNumber!.trim(),
      ),
      'source': source,
      'engine': engine,
      'confidence': result.confidence,
      'status': result.isBindAction
          ? (result.needsConfirm ? 'pending_confirmation' : 'identified')
          : 'ignored',
      'is_bind_action': result.isBindAction,
      'needs_confirm': result.needsConfirm,
      'reason': result.reason,
      'raw_sms_text': await SensitiveDataService.encryptNullable(
        sms.content,
        context: 'recognition_records.raw_sms_text',
      ),
      'sms_sender': await SensitiveDataService.encryptNullable(
        sms.sender,
        context: 'recognition_records.sms_sender',
      ),
      'sms_hash': smsHash,
      'sim_slot': sms.simSlot,
      'subscription_id': sms.subscriptionId,
      'identified_at': timestamp.toIso8601String(),
    };

    await LocalStoreService.recognitionRecordsBox.put(id, payload);
    return RecognitionRecordModel.fromJson(
      await _decryptRecognitionRow(payload),
    );
  }

  static Future<Map<String, dynamic>> _decryptRecognitionRow(
    Map<String, dynamic> row,
  ) async {
    row['phone_number'] = await SensitiveDataService.decryptNullable(
      row['phone_number'] as String?,
      context: 'recognition_records.phone_number',
    );
    row['raw_sms_text'] = await SensitiveDataService.decryptNullable(
      row['raw_sms_text'] as String?,
      context: 'recognition_records.raw_sms_text',
    );
    row['sms_sender'] = await SensitiveDataService.decryptNullable(
      row['sms_sender'] as String?,
      context: 'recognition_records.sms_sender',
    );
    return row;
  }
}

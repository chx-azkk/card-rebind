import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/binding_model.dart';
import '../models/sms_model.dart';
import '../models/platform_model.dart';
import 'engine/engine_factory.dart';
import 'local_store_service.dart';
import 'native_config_service.dart';
import 'platform_service.dart';
import 'sensitive_data_service.dart';
import 'user_preferences_service.dart';

class BindingService {
  static Future<List<BindingModel>> getBindings({String? phoneNumber}) async {
    final items = await Future.wait(
      LocalStoreService.bindingsBox.values
          .whereType<Map>()
          .map<Future<BindingModel>>(
            (json) => _toBindingModel(Map<String, dynamic>.from(json)),
          ),
    );

    items.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    if (phoneNumber == null) return items;
    final target = SensitiveDataService.normalizePhone(phoneNumber);
    return items
        .where(
          (item) =>
              SensitiveDataService.normalizePhone(item.phoneNumber) == target,
        )
        .toList();
  }

  static Future<Map<String, int>> getBindingStats() async {
    final bindings = await getBindings();
    final stats = <String, int>{};
    for (final binding in bindings) {
      final category = binding.platformCategory ?? '其他';
      stats[category] = (stats[category] ?? 0) + 1;
    }
    return stats;
  }

  static Future<BindingModel?> processSms(
    SmsMessage sms, {
    IdentifyResult? resultOverride,
  }) async {
    final smsHash = sms.hash?.trim();
    if (smsHash != null &&
        smsHash.isNotEmpty &&
        LocalStoreService.smsHashesBox.containsKey(smsHash)) {
      return null;
    }

    final result = resultOverride ?? await _identifySms(sms);
    if (!result.isBindAction || result.platformName == null) {
      return null;
    }

    final platform = await _findOrCreatePlatform(
      result.platformName!,
      result.needsConfirm,
    );
    final fallbackPhone = await UserPreferencesService.getDefaultPhoneNumber();
    final phone = (sms.phoneNumber ?? fallbackPhone ?? '').trim();
    final normalizedPhone = SensitiveDataService.normalizePhone(phone);
    if (normalizedPhone.isEmpty) {
      return null;
    }

    final phoneHash =
        await SensitiveDataService.blindIndexPhone(normalizedPhone) ?? '';
    final existingId = _findExistingBindingId(
      platformId: platform.id,
      phoneHash: phoneHash,
    );
    final now = DateTime.now();

    final payload = <String, dynamic>{
      'id': existingId ?? LocalStoreService.newId(),
      'user_id': 'local_device',
      'platform_id': platform.id,
      'platform_name': platform.name,
      'platform_category': platform.category,
      'phone_number': await SensitiveDataService.encryptNullable(
        normalizedPhone,
        context: 'bindings.phone_number',
      ),
      'phone_number_hash': phoneHash,
      'source': 'auto',
      'confidence': result.confidence,
      'status': result.needsConfirm ? 'pending' : 'confirmed',
      'raw_sms_text': await SensitiveDataService.encryptNullable(
        sms.content,
        context: 'bindings.raw_sms_text',
      ),
      'identified_at': (sms.receivedAt ?? now).toIso8601String(),
      'created_at': existingId == null
          ? now.toIso8601String()
          : _existingCreatedAt(existingId) ?? now.toIso8601String(),
    };

    await LocalStoreService.bindingsBox.put(payload['id'], payload);
    if (smsHash != null && smsHash.isNotEmpty) {
      await LocalStoreService.smsHashesBox.put(smsHash, {
        'binding_id': payload['id'],
        'processed_at': now.toIso8601String(),
      });
    }
    return _toBindingModel(payload);
  }

  static Future<BindingModel> addManualBinding({
    required String platformId,
    required String phoneNumber,
    String? rawSmsText,
  }) async {
    final items = await addManualBindings(
      platformIds: [platformId],
      phoneNumber: phoneNumber,
      rawSmsText: rawSmsText,
    );
    return items.first;
  }

  static Future<List<BindingModel>> addManualBindings({
    required List<String> platformIds,
    required String phoneNumber,
    String? rawSmsText,
  }) async {
    final normalizedPhone = SensitiveDataService.normalizePhone(phoneNumber);
    final phoneHash =
        await SensitiveDataService.blindIndexPhone(normalizedPhone) ?? '';
    if (normalizedPhone.isEmpty || phoneHash.isEmpty) {
      throw Exception('请输入有效手机号');
    }

    final uniquePlatformIds = <String>{...platformIds}.toList();
    final created = <BindingModel>[];
    for (final platformId in uniquePlatformIds) {
      final platform = await PlatformService.getPlatformById(platformId);
      if (platform == null) continue;

      final existingId = _findExistingBindingId(
        platformId: platformId,
        phoneHash: phoneHash,
      );
      if (existingId != null) {
        if (uniquePlatformIds.length == 1) {
          throw Exception('该手机号与平台的绑定记录已存在');
        }
        continue;
      }

      final now = DateTime.now();
      final payload = <String, dynamic>{
        'id': LocalStoreService.newId(),
        'user_id': 'local_device',
        'platform_id': platformId,
        'platform_name': platform.name,
        'platform_category': platform.category,
        'phone_number': await SensitiveDataService.encryptNullable(
          normalizedPhone,
          context: 'bindings.phone_number',
        ),
        'phone_number_hash': phoneHash,
        'source': 'manual',
        'confidence': 1.0,
        'status': 'confirmed',
        'identified_at': now.toIso8601String(),
        'created_at': now.toIso8601String(),
        if (rawSmsText != null && rawSmsText.trim().isNotEmpty)
          'raw_sms_text': await SensitiveDataService.encryptNullable(
            rawSmsText.trim(),
            context: 'bindings.raw_sms_text',
          ),
      };

      await LocalStoreService.bindingsBox.put(payload['id'], payload);
      created.add(await _toBindingModel(payload));
    }

    if (created.isEmpty) {
      throw Exception('没有新增记录，所选平台可能都已存在');
    }
    return created;
  }

  static Future<BindingModel?> getBindingById(String bindingId) async {
    final raw = LocalStoreService.bindingsBox.get(bindingId);
    if (raw is! Map) return null;
    return _toBindingModel(Map<String, dynamic>.from(raw));
  }

  static Future<void> deleteBinding(String bindingId) async {
    await LocalStoreService.bindingsBox.delete(bindingId);
  }

  static Future<void> confirmBinding(String bindingId) async {
    final raw = LocalStoreService.bindingsBox.get(bindingId);
    if (raw is! Map) return;
    final payload = Map<String, dynamic>.from(raw)..['status'] = 'confirmed';
    await LocalStoreService.bindingsBox.put(bindingId, payload);
  }

  static Future<List<String>> getPhoneNumbers() async {
    final bindings = await getBindings();
    final seen = <String>{};
    final phones = <String>[];
    for (final binding in bindings) {
      final phone = binding.phoneNumber.trim();
      if (phone.isEmpty || seen.contains(phone)) continue;
      seen.add(phone);
      phones.add(phone);
    }
    return phones;
  }

  static Future<int> replacePhoneNumber({
    required String fromPhone,
    required String toPhone,
  }) async {
    final fromValue = SensitiveDataService.normalizePhone(fromPhone);
    final toValue = SensitiveDataService.normalizePhone(toPhone);
    if (fromValue.isEmpty || toValue.isEmpty || fromValue == toValue) {
      return 0;
    }

    final bindings = await getBindings();
    final phoneHash = await SensitiveDataService.blindIndexPhone(toValue);
    if (phoneHash == null) return 0;

    var updated = 0;
    for (final binding
        in bindings.where((item) => item.phoneNumber == fromValue)) {
      final raw = LocalStoreService.bindingsBox.get(binding.id);
      if (raw is! Map) continue;
      final payload = Map<String, dynamic>.from(raw)
        ..['phone_number'] = await SensitiveDataService.encryptNullable(
          toValue,
          context: 'bindings.phone_number',
        )
        ..['phone_number_hash'] = phoneHash;
      await LocalStoreService.bindingsBox.put(binding.id, payload);
      updated++;
    }
    return updated;
  }

  static Future<int> importBindings(List<Map<String, dynamic>> items) async {
    var imported = 0;
    for (final item in items) {
      final platformName = (item['platform_name'] as String?)?.trim();
      final phoneNumber = (item['phone_number'] as String?)?.trim();
      if (platformName == null ||
          platformName.isEmpty ||
          phoneNumber == null ||
          phoneNumber.isEmpty) {
        continue;
      }

      final platform = await _findOrCreatePlatform(platformName, false);
      try {
        await addManualBinding(
          platformId: platform.id,
          phoneNumber: phoneNumber,
          rawSmsText: item['raw_sms_text'] as String?,
        );
        imported++;
      } catch (_) {
        // 单条跳过，继续导入
      }
    }
    return imported;
  }

  static Future<BindingModel> _toBindingModel(
    Map<String, dynamic> row,
  ) async {
    final platformRaw = LocalStoreService.platformsBox.get(row['platform_id']);
    if (platformRaw is Map) {
      final platformJson = Map<String, dynamic>.from(platformRaw);
      row['platforms'] = {
        'name': platformJson['name'],
        'category': platformJson['category'],
      };
      row['platform_name'] ??= platformJson['name'];
      row['platform_category'] ??= platformJson['category'];
    }

    row['phone_number'] = await SensitiveDataService.decryptNullable(
      row['phone_number'] as String?,
      context: 'bindings.phone_number',
    );
    row['raw_sms_text'] = await SensitiveDataService.decryptNullable(
      row['raw_sms_text'] as String?,
      context: 'bindings.raw_sms_text',
    );
    return BindingModel.fromJson(row);
  }

  static Future<IdentifyResult> _identifySms(SmsMessage sms) async {
    await NativeConfigService.getEngineModeValue();
    final engine = EngineFactory.create(EngineMode.regex);
    return engine.identify(sms);
  }

  static Future<PlatformModel> _findOrCreatePlatform(
    String name,
    bool isPending,
  ) async {
    final existing = await PlatformService.findByName(name);
    if (existing != null) return existing;
    return PlatformService.createPlatform(
      name: name,
      category: isPending ? null : '其他',
    );
  }

  static String? _findExistingBindingId({
    required String platformId,
    required String phoneHash,
  }) {
    for (final raw in LocalStoreService.bindingsBox.values.whereType<Map>()) {
      final json = Map<String, dynamic>.from(raw);
      if (json['platform_id'] == platformId &&
          json['phone_number_hash'] == phoneHash) {
        return json['id'] as String?;
      }
    }
    return null;
  }

  static String? _existingCreatedAt(String bindingId) {
    final raw = LocalStoreService.bindingsBox.get(bindingId);
    if (raw is! Map) return null;
    return raw['created_at'] as String?;
  }
}

final bindingsProvider =
    FutureProvider.family<List<BindingModel>, String?>((ref, phoneNumber) {
  return BindingService.getBindings(phoneNumber: phoneNumber);
});

final bindingStatsProvider = FutureProvider<Map<String, int>>((ref) {
  return BindingService.getBindingStats();
});

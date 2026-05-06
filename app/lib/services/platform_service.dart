import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/platform_model.dart';
import 'local_store_service.dart';

class PlatformService {
  static Future<List<PlatformModel>> getOfficialPlatforms() async {
    final all = await getAllPlatforms();
    return all.where((item) => item.isOfficial).toList();
  }

  static Future<List<PlatformModel>> getAllPlatforms() async {
    final items = LocalStoreService.platformsBox.values
        .whereType<Map>()
        .map((json) => PlatformModel.fromJson(Map<String, dynamic>.from(json)))
        .toList();

    items.sort((a, b) {
      final officialOrder = (b.isOfficial ? 1 : 0) - (a.isOfficial ? 1 : 0);
      if (officialOrder != 0) return officialOrder;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return items;
  }

  static Future<List<PlatformModel>> searchPlatforms(String query) async {
    final keyword = query.trim().toLowerCase();
    final all = await getAllPlatforms();
    if (keyword.isEmpty) return all;
    return all.where((item) {
      return item.name.toLowerCase().contains(keyword) ||
          (item.category ?? '').toLowerCase().contains(keyword);
    }).toList();
  }

  static Future<PlatformModel> createPlatform({
    required String name,
    String? category,
  }) async {
    final normalizedName = _normalizeName(name);
    if (normalizedName.isEmpty) {
      throw Exception('平台名称不能为空');
    }

    final existing = await _findByName(normalizedName);
    if (existing != null) return existing;

    final platform = PlatformModel(
      id: LocalStoreService.newId(),
      name: name.trim(),
      category: category ?? '其他',
      isOfficial: false,
      createdAt: DateTime.now(),
    );
    await LocalStoreService.platformsBox.put(platform.id, platform.toJson());
    return platform;
  }

  static Future<List<PlatformModel>> createPlatforms({
    required Iterable<String> names,
    String? category,
  }) async {
    final results = <PlatformModel>[];
    for (final raw in names) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      final platform = await createPlatform(name: trimmed, category: category);
      if (!results.any((item) => item.id == platform.id)) {
        results.add(platform);
      }
    }
    return results;
  }

  static Future<void> deletePlatform(String platformId) async {
    final raw = LocalStoreService.platformsBox.get(platformId);
    if (raw is! Map) return;

    final platform = PlatformModel.fromJson(Map<String, dynamic>.from(raw));
    if (platform.isOfficial) return;

    final hasBindings =
        LocalStoreService.bindingsBox.values.whereType<Map>().any(
              (row) => row['platform_id'] == platformId,
            );
    if (hasBindings) {
      throw Exception('该平台已有绑定记录，请先删除关联记录');
    }

    await LocalStoreService.platformsBox.delete(platformId);
  }

  static Future<PlatformModel?> getPlatformById(String platformId) async {
    final raw = LocalStoreService.platformsBox.get(platformId);
    if (raw is! Map) return null;
    return PlatformModel.fromJson(Map<String, dynamic>.from(raw));
  }

  static Future<PlatformModel?> findByName(String name) async {
    final normalizedName = _normalizeName(name);
    if (normalizedName.isEmpty) return null;
    return _findByName(normalizedName);
  }

  static List<String> get categories => [
        '电商',
        '社交',
        '金融',
        '出行',
        '生活',
        '工具',
        '游戏',
        '教育',
        '医疗',
        '娱乐',
        '其他',
      ];

  static Future<PlatformModel?> _findByName(String normalizedName) async {
    for (final raw in LocalStoreService.platformsBox.values.whereType<Map>()) {
      final json = Map<String, dynamic>.from(raw);
      final name = _normalizeName(json['name'] as String? ?? '');
      if (name == normalizedName) {
        return PlatformModel.fromJson(json);
      }
    }
    return null;
  }

  static String _normalizeName(String value) {
    return value.trim().toLowerCase();
  }
}

final platformsProvider = FutureProvider<List<PlatformModel>>((ref) {
  return PlatformService.getAllPlatforms();
});

final platformSearchProvider =
    FutureProvider.family<List<PlatformModel>, String>((ref, query) {
  if (query.isEmpty) return PlatformService.getAllPlatforms();
  return PlatformService.searchPlatforms(query);
});

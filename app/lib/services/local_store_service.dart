import 'package:hive_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';

class LocalStoreService {
  static const _platformsBoxName = 'platforms_box';
  static const _bindingsBoxName = 'bindings_box';
  static const _recognitionRecordsBoxName = 'recognition_records_box';
  static const _smsHashesBoxName = 'sms_hashes_box';
  static const _metaBoxName = 'meta_box';

  static const _seedFlagKey = 'default_platforms_seeded_v1';
  static const _uuid = Uuid();

  static Future<void> initialize() async {
    await Hive.initFlutter();
    await Future.wait([
      Hive.openBox(_platformsBoxName),
      Hive.openBox(_bindingsBoxName),
      Hive.openBox(_recognitionRecordsBoxName),
      Hive.openBox(_smsHashesBoxName),
      Hive.openBox(_metaBoxName),
    ]);
    await _seedOfficialPlatforms();
  }

  static Box<dynamic> get platformsBox => Hive.box(_platformsBoxName);
  static Box<dynamic> get bindingsBox => Hive.box(_bindingsBoxName);
  static Box<dynamic> get recognitionRecordsBox =>
      Hive.box(_recognitionRecordsBoxName);
  static Box<dynamic> get smsHashesBox => Hive.box(_smsHashesBoxName);
  static Box<dynamic> get metaBox => Hive.box(_metaBoxName);

  static String newId() => _uuid.v4();

  static Future<void> clearBusinessData() async {
    await Future.wait([
      platformsBox.clear(),
      bindingsBox.clear(),
      recognitionRecordsBox.clear(),
      smsHashesBox.clear(),
    ]);
    await metaBox.delete(_seedFlagKey);
    await _seedOfficialPlatforms();
  }

  static Future<void> _seedOfficialPlatforms() async {
    if (metaBox.get(_seedFlagKey) == true) return;

    final existingNames = platformsBox.values
        .whereType<Map>()
        .map((item) => (item['name'] as String?)?.trim().toLowerCase() ?? '')
        .toSet();

    for (final item in _defaultPlatforms) {
      final name = (item['name'] as String).trim().toLowerCase();
      if (existingNames.contains(name)) continue;
      final payload = <String, dynamic>{
        'id': newId(),
        'name': item['name'],
        'category': item['category'],
        'icon_url': null,
        'is_official': true,
        'created_by': null,
        'created_at': DateTime.now().toIso8601String(),
      };
      await platformsBox.put(payload['id'], payload);
      existingNames.add(name);
    }

    await metaBox.put(_seedFlagKey, true);
  }

  static const List<Map<String, String>> _defaultPlatforms = [
    {'name': '京东', 'category': '电商'},
    {'name': '淘宝', 'category': '电商'},
    {'name': '天猫', 'category': '电商'},
    {'name': '拼多多', 'category': '电商'},
    {'name': '抖音', 'category': '社交'},
    {'name': '微信', 'category': '社交'},
    {'name': '微博', 'category': '社交'},
    {'name': '小红书', 'category': '社交'},
    {'name': 'QQ', 'category': '社交'},
    {'name': '支付宝', 'category': '金融'},
    {'name': '招商银行', 'category': '金融'},
    {'name': '中国银行', 'category': '金融'},
    {'name': '建设银行', 'category': '金融'},
    {'name': '滴滴出行', 'category': '出行'},
    {'name': '高德地图', 'category': '出行'},
    {'name': '12306', 'category': '出行'},
    {'name': '携程', 'category': '出行'},
    {'name': '美团', 'category': '生活'},
    {'name': '美团外卖', 'category': '生活'},
    {'name': '饿了么', 'category': '生活'},
    {'name': '百度网盘', 'category': '工具'},
    {'name': 'GitHub', 'category': '工具'},
    {'name': '阿里云', 'category': '工具'},
    {'name': '华为', 'category': '工具'},
    {'name': '小米', 'category': '工具'},
    {'name': '网易云音乐', 'category': '娱乐'},
    {'name': '哔哩哔哩', 'category': '娱乐'},
    {'name': '快手', 'category': '娱乐'},
    {'name': '中国移动', 'category': '其他'},
    {'name': '中国联通', 'category': '其他'},
    {'name': '中国电信', 'category': '其他'},
  ];
}

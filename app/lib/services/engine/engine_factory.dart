import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/sms_model.dart';
import '../native_config_service.dart';
import 'regex_engine.dart';

/// 引擎模式枚举
enum EngineMode { regex }

/// 识别引擎抽象
abstract class IdentifyEngine {
  Future<IdentifyResult> identify(SmsMessage sms);
}

/// 正则引擎适配器（实现异步接口）
class RegexEngineAdapter extends IdentifyEngine {
  final RegexEngine _engine;

  RegexEngineAdapter(this._engine);

  @override
  Future<IdentifyResult> identify(SmsMessage sms) async {
    return _engine.identify(sms);
  }
}

/// 引擎工厂 - 当前仅保留本地正则识别
class EngineFactory {
  static IdentifyEngine create(EngineMode mode, {Map<String, dynamic>? config}) {
    return RegexEngineAdapter(
      RegexEngine(
        aliasMap: config?['aliases'] != null
            ? Map<String, String>.from(config!['aliases'] as Map)
            : null,
        keywords: config?['keywords'] != null
            ? List<String>.from(config!['keywords'] as List)
            : null,
      ),
    );
  }
}

/// Riverpod Provider - 识别引擎
final identifyEngineProvider = FutureProvider<IdentifyEngine>((ref) async {
  await NativeConfigService.getEngineModeValue();
  return EngineFactory.create(EngineMode.regex);
});

/// 快捷识别方法
Future<IdentifyResult> identifySms(WidgetRef ref, SmsMessage sms) async {
  final engine = await ref.read(identifyEngineProvider.future);
  return engine.identify(sms);
}

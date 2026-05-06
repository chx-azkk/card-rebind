import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class NativeConfigService {
  static const _channel = MethodChannel('com.cardrebind/sms_method');
  static const _keyEngineMode = 'cached_engine_mode';
  static const _keyAutoScan = 'auto_scan_enabled';
  static const _keyNotification = 'notification_enabled';

  static Future<bool> syncCurrentSettings({
    String engineMode = 'regex',
    bool autoScanEnabled = true,
    bool notificationEnabled = true,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    return syncSettings(
      engineMode: engineMode,
      autoScanEnabled: prefs.getBool(_keyAutoScan) ?? autoScanEnabled,
      notificationEnabled:
          prefs.getBool(_keyNotification) ?? notificationEnabled,
    );
  }

  static Future<bool> syncSettings({
    String engineMode = 'regex',
    bool autoScanEnabled = true,
    bool notificationEnabled = true,
  }) async {
    try {
      const localEngineMode = 'regex';
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyEngineMode, localEngineMode);
      await prefs.setBool(_keyAutoScan, autoScanEnabled);
      await prefs.setBool(_keyNotification, notificationEnabled);

      final result = await _channel.invokeMethod<bool>('syncConfig', {
        'engine_mode': localEngineMode,
        'auto_scan_enabled': autoScanEnabled,
        'notification_enabled': notificationEnabled,
      });
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<String> getEngineModeValue() async {
    return 'regex';
  }

  static Future<List<Map<String, dynamic>>> consumePendingSmsEvents() async {
    try {
      final result =
          await _channel.invokeMethod<List<dynamic>>('consumePendingSmsEvents');
      if (result == null) return const [];
      return result
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> clearPendingSmsEvents() async {
    try {
      await _channel.invokeMethod<void>('clearPendingSmsEvents');
    } catch (_) {}
  }

  static Future<bool> needsNotificationPermission() async {
    try {
      final result =
          await _channel.invokeMethod<bool>('requestNotificationPermission');
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openAutoStartSettings() async {
    try {
      final result = await _channel.invokeMethod<bool>('openAutoStartSettings');
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openNotificationListenerSettings() async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'openNotificationListenerSettings',
      );
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openBatteryOptimizationSettings() async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'openBatteryOptimizationSettings',
      );
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openBatteryStrategySettings() async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'openBatteryStrategySettings',
      );
      return result ?? false;
    } catch (_) {
      return false;
    }
  }
}

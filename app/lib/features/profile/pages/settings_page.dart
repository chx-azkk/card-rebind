import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/providers/theme_provider.dart';
import '../../../services/binding_service.dart';
import '../../../services/local_store_service.dart';
import '../../../services/native_config_service.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  bool _autoScan = true;
  bool _notification = true;
  bool _isLoading = true;

  // SharedPreferences 键名（与 NativeConfigService 共享）
  static const _keyAutoScan = 'auto_scan_enabled';
  static const _keyNotification = 'notification_enabled';

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  /// 从 SharedPreferences 加载设置状态
  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted) {
        setState(() {
          _autoScan = prefs.getBool(_keyAutoScan) ?? true;
          _notification = prefs.getBool(_keyNotification) ?? true;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// 保存自动扫描开关 + 同步到原生层
  Future<void> _onAutoScanChanged(bool value) async {
    setState(() => _autoScan = value);

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyAutoScan, value);

      // 同步到原生层（Worker 读取此配置决定是否处理短信）
      final engineMode = prefs.getString('cached_engine_mode') ?? 'regex';
      await NativeConfigService.syncSettings(
        engineMode: engineMode,
        autoScanEnabled: value,
        notificationEnabled: _notification,
      );
    } catch (e) {
      debugPrint('[Settings] 自动扫描开关同步失败: $e');
    }
  }

  /// 保存通知开关 + 同步到原生层
  Future<void> _onNotificationChanged(bool value) async {
    setState(() => _notification = value);

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyNotification, value);

      final engineMode = prefs.getString('cached_engine_mode') ?? 'regex';
      await NativeConfigService.syncSettings(
        engineMode: engineMode,
        autoScanEnabled: _autoScan,
        notificationEnabled: value,
      );
    } catch (e) {
      debugPrint('[Settings] 通知开关同步失败: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final themeModeValue = themeMode == ThemeMode.dark
        ? 'dark'
        : themeMode == ThemeMode.light
            ? 'light'
            : 'system';

    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // ===== 通用设置 =====
                _sectionHeader('通用'),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.brightness_6_outlined),
                        title: const Text('主题模式'),
                        subtitle: Text(_themeModeLabel(themeMode)),
                        trailing: DropdownButton<String>(
                          value: themeModeValue,
                          underline: const SizedBox.shrink(),
                          items: const [
                            DropdownMenuItem(
                                value: 'system', child: Text('跟随系统')),
                            DropdownMenuItem(value: 'light', child: Text('浅色')),
                            DropdownMenuItem(value: 'dark', child: Text('深色')),
                          ],
                          onChanged: (v) {
                            if (v == null) return;
                            final mode = v == 'dark'
                                ? ThemeMode.dark
                                : v == 'light'
                                    ? ThemeMode.light
                                    : ThemeMode.system;
                            ref
                                .read(themeModeProvider.notifier)
                                .setThemeMode(mode);
                          },
                        ),
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        secondary: const Icon(Icons.sms_outlined),
                        title: const Text('自动扫描短信'),
                        subtitle: Text(
                          _autoScan ? '收到短信时自动识别' : '已关闭，需手动扫描',
                          style: TextStyle(
                            color: _autoScan ? null : AppTheme.textHint,
                          ),
                        ),
                        value: _autoScan,
                        onChanged: _onAutoScanChanged,
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        secondary: const Icon(Icons.notifications_outlined),
                        title: const Text('通知提醒'),
                        subtitle: Text(
                          _notification ? '识别到新绑定时通知' : '已关闭',
                          style: TextStyle(
                            color: _notification ? null : AppTheme.textHint,
                          ),
                        ),
                        value: _notification,
                        onChanged: _onNotificationChanged,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // ===== 隐私设置 =====
                _sectionHeader('隐私'),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.lock_outline,
                            color: AppTheme.successColor),
                        title: const Text('数据加密'),
                        subtitle: const Text('敏感字段在本地加密后保存'),
                        trailing: const Icon(Icons.check_circle,
                            color: AppTheme.successColor, size: 18),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.security,
                            color: AppTheme.successColor),
                        title: const Text('本地缓存'),
                        subtitle: const Text('短信内容默认不上传到云端'),
                        trailing: const Icon(Icons.check_circle,
                            color: AppTheme.successColor, size: 18),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // ===== 数据管理 =====
                _sectionHeader('数据'),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.cleaning_services_outlined),
                        title: const Text('清除缓存'),
                        subtitle: const Text('清除本地缓存数据'),
                        trailing: const Icon(Icons.chevron_right,
                            color: AppTheme.textHint),
                        onTap: () async {
                          final prefs = await SharedPreferences.getInstance();
                          await prefs.clear();
                          await NativeConfigService.syncCurrentSettings();
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('缓存已清除')),
                          );
                        },
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.delete_forever_outlined,
                            color: AppTheme.dangerColor),
                        title: const Text('删除所有数据',
                            style: TextStyle(color: AppTheme.dangerColor)),
                        subtitle: const Text('清空本机绑定记录、识别记录与平台词库'),
                        trailing: const Icon(Icons.chevron_right,
                            color: AppTheme.dangerColor),
                        onTap: _confirmDeleteAll,
                      ),
                    ],
                  ),
                ),

                // ===== 后台监听状态提示 =====
                const SizedBox(height: 24),
                _sectionHeader('权限引导'),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.rocket_launch_outlined),
                        title: const Text('自启动权限'),
                        subtitle: const Text('跳转到系统自启动管理页，建议手动放行'),
                        trailing: const Icon(Icons.chevron_right,
                            color: AppTheme.textHint),
                        onTap: _openAutoStartSettings,
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading:
                            const Icon(Icons.notifications_active_outlined),
                        title: const Text('通知类短信权限'),
                        subtitle: const Text('小米等机型可在这里开启通知监听相关权限'),
                        trailing: const Icon(Icons.chevron_right,
                            color: AppTheme.textHint),
                        onTap: _openNotificationListenerSettings,
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading:
                            const Icon(Icons.battery_charging_full_outlined),
                        title: const Text('省电策略'),
                        subtitle: const Text('建议关闭电池优化或设为无限制后台运行'),
                        trailing: const Icon(Icons.chevron_right,
                            color: AppTheme.textHint),
                        onTap: _openBatteryStrategySettings,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                _buildStatusCard(),
              ],
            ),
    );
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: AppTheme.textSecondary,
            fontSize: 13),
      ),
    );
  }

  /// 显示后台短信监听运行状态卡片
  Widget _buildStatusCard() {
    return Card(
      color: _autoScan
          ? AppTheme.successColor.withValues(alpha: 0.08)
          : Colors.grey.withValues(alpha: 0.05),
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: Icon(
          _autoScan ? Icons.wifi_tethering : Icons.wifi_off,
          color: _autoScan ? AppTheme.successColor : AppTheme.textHint,
        ),
        title: Text(
          _autoScan ? '后台监听已启用' : '后台监听已关闭',
          style: TextStyle(
            fontWeight: FontWeight.w500,
            color: _autoScan ? AppTheme.successColor : AppTheme.textHint,
          ),
        ),
        subtitle: Text(
          _autoScan ? '即使 App 在后台也能自动识别绑定短信' : '开启"自动扫描短信"以启用后台监听',
          style: TextStyle(fontSize: 12, color: AppTheme.textHint),
        ),
      ),
    );
  }

  String _themeModeLabel(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.dark:
        return '深色';
      case ThemeMode.light:
        return '浅色';
      case ThemeMode.system:
        return '跟随系统';
    }
  }

  Future<void> _openAutoStartSettings() async {
    final opened = await NativeConfigService.openAutoStartSettings();
    if (!mounted || opened) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('未找到自启动设置页，请手动到系统设置中开启')),
    );
  }

  Future<void> _openNotificationListenerSettings() async {
    final opened = await NativeConfigService.openNotificationListenerSettings();
    if (!mounted || opened) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('未找到通知监听设置页，请手动到系统设置中开启')),
    );
  }

  Future<void> _openBatteryStrategySettings() async {
    final opened = await NativeConfigService.openBatteryStrategySettings();
    if (!mounted || opened) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('未找到省电策略设置页，请手动调整后台运行限制')),
    );
  }

  Future<void> _confirmDeleteAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('⚠️ 危险操作'),
        content: const Text('此操作将清空当前设备上的所有本地数据，且不可恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.dangerColor),
            child: const Text('确认删除'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await LocalStoreService.clearBusinessData();
      await NativeConfigService.clearPendingSmsEvents();
      ref.invalidate(bindingsProvider(null));
      ref.invalidate(bindingStatsProvider);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('所有数据已删除'),
            backgroundColor: AppTheme.dangerColor,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('删除失败: $e')),
        );
      }
    }
  }
}

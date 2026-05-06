import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_theme.dart';
import '../../../services/binding_service.dart';
import '../../../services/user_preferences_service.dart';

class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  bool _isExporting = false;
  bool _isImporting = false;

  @override
  Widget build(BuildContext context) {
    final bindingsAsync = ref.watch(bindingsProvider(null));

    return Scaffold(
      appBar: AppBar(title: const Text('本地数据')),
      body: bindingsAsync.when(
        data: (bindings) {
          final phones = bindings
              .map((binding) => binding.phoneNumber.trim())
              .where((phone) => phone.isNotEmpty)
              .toSet();
          final pendingCount =
              bindings.where((binding) => binding.needsConfirm).length;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              _buildAccountCard(
                phoneCount: phones.length,
                bindingCount: bindings.length,
                pendingCount: pendingCount,
              ),
              const SizedBox(height: 12),
              _buildQuickActions(),
              const SizedBox(height: 12),
              _buildMoreActions(),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败: $e')),
      ),
    );
  }

  Widget _buildAccountCard({
    required int phoneCount,
    required int bindingCount,
    required int pendingCount,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppTheme.primaryColor.withValues(alpha: 0.10),
            AppTheme.accentColor.withValues(alpha: 0.08),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppTheme.primaryColor.withValues(alpha: 0.15),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: Colors.white,
                child: const Icon(
                  Icons.security_rounded,
                  color: AppTheme.primaryColor,
                  size: 28,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '纯本地工具模式',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      '短信识别、平台词库与绑定记录仅保存在当前设备',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _MiniTag(
                  icon: Icons.phone_android_outlined,
                  label: '$phoneCount 个手机号'),
              _MiniTag(
                  icon: Icons.account_tree_outlined,
                  label: '$bindingCount 条绑定'),
              _MiniTag(
                  icon: Icons.pending_actions_outlined,
                  label: '$pendingCount 条待确认'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActions() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _SectionHeader(
              icon: Icons.flash_on_outlined,
              title: '常用操作',
              subtitle: '管理手机号和导入导出数据。',
            ),
            const SizedBox(height: 12),
            _ActionTile(
              icon: Icons.phone_android,
              title: '手机号管理',
              subtitle: '自动汇总账号内已有绑定手机号',
              onTap: _openPhoneManager,
            ),
            const Divider(height: 1),
            _ActionTile(
              icon: Icons.download,
              title: '数据导出',
              subtitle: _isExporting ? '正在准备备份' : '导出绑定记录',
              onTap: _isExporting ? null : _exportData,
            ),
            const Divider(height: 1),
            _ActionTile(
              icon: Icons.cloud_upload,
              title: '数据导入',
              subtitle: _isImporting ? '正在导入中' : '从备份恢复数据',
              onTap: _isImporting ? null : _importDataFromText,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMoreActions() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _SectionHeader(
              icon: Icons.settings_outlined,
              title: '更多',
              subtitle: '设置、帮助与应用信息。',
            ),
            const SizedBox(height: 12),
            _ActionTile(
              icon: Icons.settings,
              title: '设置',
              onTap: () => context.push('/settings'),
            ),
            const Divider(height: 1),
            _ActionTile(
              icon: Icons.help_outline,
              title: '帮助与反馈',
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('如需帮助，请联系管理员或提交 issue。')),
                );
              },
            ),
            const Divider(height: 1),
            _ActionTile(
              icon: Icons.info_outline,
              title: '关于',
              subtitle: 'v1.0.0',
              onTap: () {
                showAboutDialog(
                  context: context,
                  applicationName: 'CardRebind',
                  applicationVersion: '1.0.0',
                  applicationIcon: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.sim_card,
                        color: AppTheme.primaryColor, size: 28),
                  ),
                  children: const [Text('换绑不遗漏，绑定全知道')],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openPhoneManager() async {
    final phones = await BindingService.getPhoneNumbers();
    String? defaultPhone = await UserPreferencesService.getDefaultPhoneNumber();
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '手机号管理',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '手机号会根据账号内绑定记录自动汇总，可设置默认手机号，并批量替换历史绑定记录。',
                    style:
                        TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  if (phones.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Text(
                        '暂无可管理手机号，请先添加绑定记录。',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppTheme.textHint),
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 320),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: phones.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, index) {
                          final phone = phones[index];
                          final isDefault = phone == defaultPhone;
                          return ListTile(
                            leading: const Icon(Icons.phone_android,
                                color: AppTheme.primaryColor),
                            title: Text(phone),
                            subtitle: isDefault
                                ? const Text(
                                    '默认手机号',
                                    style: TextStyle(
                                      color: AppTheme.successColor,
                                      fontSize: 12,
                                    ),
                                  )
                                : null,
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: '设为默认',
                                  icon: Icon(
                                    isDefault
                                        ? Icons.check_circle
                                        : Icons.check_circle_outline,
                                    color: isDefault
                                        ? AppTheme.successColor
                                        : AppTheme.textHint,
                                  ),
                                  onPressed: () async {
                                    await UserPreferencesService
                                        .setDefaultPhoneNumber(phone);
                                    defaultPhone = phone;
                                    if (ctx.mounted) setSheetState(() {});
                                  },
                                ),
                                IconButton(
                                  tooltip: '批量替换',
                                  icon: const Icon(Icons.edit_note,
                                      color: AppTheme.primaryColor),
                                  onPressed: () async {
                                    final count =
                                        await _showReplacePhoneDialog(phone);
                                    if (count > 0 && ctx.mounted) {
                                      Navigator.pop(ctx);
                                    }
                                  },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<int> _showReplacePhoneDialog(String fromPhone) async {
    final controller = TextEditingController();
    final result = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('批量替换手机号'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('将手机号 "$fromPhone" 批量替换为：'),
            const SizedBox(height: 10),
            TextField(
              controller: controller,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(hintText: '输入新手机号'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 0),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () async {
              final count = await BindingService.replacePhoneNumber(
                fromPhone: fromPhone,
                toPhone: controller.text.trim(),
              );
              if (ctx.mounted) Navigator.pop(ctx, count);
            },
            child: const Text('确认替换'),
          ),
        ],
      ),
    );

    final count = result ?? 0;
    if (count > 0 && mounted) {
      ref.invalidate(bindingsProvider(null));
      ref.invalidate(bindingStatsProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已更新 $count 条记录')),
      );
    }
    return count;
  }

  Future<void> _exportData() async {
    setState(() => _isExporting = true);
    try {
      final bindings = await BindingService.getBindings();
      if (bindings.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('暂无可导出数据')),
          );
        }
        return;
      }

      final payload = bindings
          .map((b) => {
                'platform_name': b.platformName ?? '',
                'platform_category': b.platformCategory,
                'phone_number': b.phoneNumber,
                'status': b.status,
                'source': b.source,
                'confidence': b.confidence,
                'raw_sms_text': b.rawSmsText,
                'created_at': b.createdAt.toIso8601String(),
              })
          .toList();
      final data = const JsonEncoder.withIndent('  ').convert(payload);
      await Share.share(data, subject: 'CardRebind 绑定记录备份');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('导出失败: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _importDataFromText() async {
    final controller = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('导入绑定数据'),
        content: TextField(
          controller: controller,
          maxLines: 10,
          decoration: const InputDecoration(
            hintText: '粘贴 JSON 数据（导出内容）',
            alignLabelWithHint: true,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('导入'),
          ),
        ],
      ),
    );

    if (text == null || text.isEmpty) return;

    setState(() => _isImporting = true);
    try {
      final decoded = jsonDecode(text);
      if (decoded is! List) {
        throw const FormatException('JSON 顶层必须是数组');
      }

      final items = decoded
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final count = await BindingService.importBindings(items);
      if (mounted) {
        ref.invalidate(bindingsProvider(null));
        ref.invalidate(bindingStatsProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('导入完成，新增 $count 条记录')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('导入失败: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isImporting = false);
    }
  }
}

class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _SectionHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: AppTheme.primaryColor),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  const _ActionTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: AppTheme.primaryColor),
      title: Text(title),
      subtitle: subtitle != null
          ? Text(
              subtitle!,
              style:
                  const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            )
          : null,
      trailing: const Icon(Icons.chevron_right, color: AppTheme.textHint),
      onTap: onTap,
    );
  }
}

class _MiniTag extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MiniTag({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppTheme.primaryColor),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppTheme.primaryColor,
            ),
          ),
        ],
      ),
    );
  }
}

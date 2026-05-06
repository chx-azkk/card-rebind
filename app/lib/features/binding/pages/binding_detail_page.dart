import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/binding_model.dart';
import '../../../models/platform_model.dart';
import '../../../services/binding_service.dart';

class BindingDetailPage extends StatefulWidget {
  final String bindingId;

  const BindingDetailPage({super.key, required this.bindingId});

  @override
  State<BindingDetailPage> createState() => _BindingDetailPageState();
}

class _BindingDetailPageState extends State<BindingDetailPage> {
  BindingModel? _binding;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadBinding();
  }

  Future<void> _loadBinding() async {
    try {
      final binding = await BindingService.getBindingById(widget.bindingId);
      setState(() {
        _binding = binding;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _confirmBinding() async {
    await BindingService.confirmBinding(widget.bindingId);
    _loadBinding();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('已确认'),
          backgroundColor: AppTheme.successColor,
        ),
      );
    }
  }

  Future<void> _deleteBinding() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认删除'),
        content: const Text('确定要删除这条绑定记录吗？此操作不可撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.dangerColor),
            child: const Text('删除'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await BindingService.deleteBinding(widget.bindingId);
      if (mounted) {
        Navigator.pop(context);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_binding == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('详情')),
        body: const Center(child: Text('记录不存在')),
      );
    }

    final b = _binding!;
    final categoryColor =
        PlatformModel.categoryColors[b.platformCategory ?? '其他'] ?? 0xFF8C8C8C;

    return Scaffold(
      appBar: AppBar(
        title: const Text('绑定详情'),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: _deleteBinding,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 平台卡片
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: Color(categoryColor).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Center(
                        child: Text(
                          (b.platformName ?? '?').substring(0, 1),
                          style: TextStyle(
                            color: Color(categoryColor),
                            fontWeight: FontWeight.bold,
                            fontSize: 24,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(b.platformName ?? '未知平台',
                              style: const TextStyle(
                                  fontSize: 20, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                    if (b.needsConfirm)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppTheme.warningColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text('待确认',
                            style: TextStyle(
                                color: AppTheme.warningColor,
                                fontWeight: FontWeight.w600,
                                fontSize: 12)),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // 详细信息
            _buildInfoRow(Icons.phone_android, '手机号', b.phoneNumber),
            _buildInfoRow(Icons.source, '来源', b.sourceLabel),
            if (b.confidence != null)
              _buildInfoRow(
                  Icons.analytics, '置信度', '${(b.confidence! * 100).toInt()}%'),
            _buildInfoRow(
                Icons.access_time, '识别时间', _formatDateTime(b.identifiedAt)),
            _buildInfoRow(Icons.schedule, '记录时间', _formatDateTime(b.createdAt)),

            if (b.rawSmsText != null) ...[
              const SizedBox(height: 16),
              const Text('原始短信',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.background,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(b.rawSmsText!,
                    style: const TextStyle(
                        fontSize: 13, color: AppTheme.textSecondary)),
              ),
            ],

            const SizedBox(height: 24),

            // 操作按钮
            if (b.needsConfirm)
              ElevatedButton.icon(
                onPressed: _confirmBinding,
                icon: const Icon(Icons.check),
                label: const Text('确认绑定'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppTheme.textSecondary),
          const SizedBox(width: 8),
          Text(label,
              style:
                  const TextStyle(fontSize: 13, color: AppTheme.textSecondary)),
          const Spacer(),
          Text(value,
              style:
                  const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  String _formatDateTime(DateTime dt) {
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }
}

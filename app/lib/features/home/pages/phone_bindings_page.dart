import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../models/binding_model.dart';
import '../../../services/binding_service.dart';

class PhoneBindingsPage extends ConsumerStatefulWidget {
  final String phoneNumber;

  const PhoneBindingsPage({
    super.key,
    required this.phoneNumber,
  });

  @override
  ConsumerState<PhoneBindingsPage> createState() => _PhoneBindingsPageState();
}

class _PhoneBindingsPageState extends ConsumerState<PhoneBindingsPage> {
  final _searchController = TextEditingController();
  bool _isHandlingBack = false;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _refreshBindings();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _refreshBindings() {
    ref.invalidate(bindingsProvider(widget.phoneNumber));
    ref.invalidate(bindingsProvider(null));
    ref.invalidate(bindingStatsProvider);
  }

  Future<void> _openBindingDetail(String bindingId) async {
    await context.push(
      '/home/phone/${Uri.encodeComponent(widget.phoneNumber)}/binding/$bindingId',
    );
    if (!mounted) return;
    _refreshBindings();
  }

  void _handleBackToBoard() {
    if (_isHandlingBack || !mounted) return;
    _isHandlingBack = true;
    context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final bindingsAsync = ref.watch(bindingsProvider(widget.phoneNumber));

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleBackToBoard();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('绑定记录'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded),
            onPressed: _handleBackToBoard,
          ),
        ),
        body: RefreshIndicator(
          onRefresh: () async => _refreshBindings(),
          child: bindingsAsync.when(
            data: (bindings) {
              final pendingCount =
                  bindings.where((item) => item.status == 'pending').length;
              final filteredBindings = _filterBindings(bindings);

              return CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate.fixed([
                        _OverviewCard(
                          phoneNumber: widget.phoneNumber,
                          bindingCount: bindings.length,
                          pendingCount: pendingCount,
                        ),
                        const SizedBox(height: 12),
                        _SearchCard(controller: _searchController),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                '绑定记录',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Text(
                              '${filteredBindings.length} 条结果',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ]),
                    ),
                  ),
                  if (filteredBindings.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        child: _PhoneEmptyState(
                          phoneNumber: widget.phoneNumber,
                          hasKeyword: _searchController.text.trim().isNotEmpty,
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      sliver: SliverList.builder(
                        itemCount: filteredBindings.length,
                        itemBuilder: (context, index) => _BindingCard(
                          binding: filteredBindings[index],
                          onTap: () => _openBindingDetail(
                            filteredBindings[index].id,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('加载失败: $e')),
          ),
        ),
      ),
    );
  }

  List<BindingModel> _filterBindings(List<BindingModel> bindings) {
    final keyword = _searchController.text.trim().toLowerCase();
    if (keyword.isEmpty) return bindings;
    return bindings.where((binding) {
      final name = (binding.platformName ?? '').toLowerCase();
      return name.contains(keyword);
    }).toList();
  }
}

class _OverviewCard extends StatelessWidget {
  final String phoneNumber;
  final int bindingCount;
  final int pendingCount;

  const _OverviewCard({
    required this.phoneNumber,
    required this.bindingCount,
    required this.pendingCount,
  });

  @override
  Widget build(BuildContext context) {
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
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.phone_iphone_rounded,
                  color: AppTheme.primaryColor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '当前查看手机号',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      phoneNumber,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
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
                icon: Icons.apps_outlined,
                label: '$bindingCount 条绑定',
              ),
              _MiniTag(
                icon: Icons.pending_actions_outlined,
                label: '$pendingCount 条待确认',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SearchCard extends StatelessWidget {
  final TextEditingController controller;

  const _SearchCard({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '搜索平台',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          const Text(
            '输入平台名称，快速筛选当前手机号下的绑定记录。',
            style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: controller,
            decoration: InputDecoration(
              hintText: '例如：京东、支付宝、微信',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: controller.text.trim().isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => controller.clear(),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BindingCard extends StatelessWidget {
  final BindingModel binding;
  final VoidCallback onTap;

  const _BindingCard({
    required this.binding,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: AppTheme.primaryColor.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(
            Icons.apps_rounded,
            color: AppTheme.primaryColor,
          ),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                binding.platformName ?? '未知平台',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            if (binding.needsConfirm)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.warningColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  '待确认',
                  style: TextStyle(
                    color: AppTheme.warningColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            '${binding.sourceLabel} · ${binding.identifiedAt.month}月${binding.identifiedAt.day}日',
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.textSecondary,
            ),
          ),
        ),
        trailing: const Icon(Icons.chevron_right, color: AppTheme.textHint),
        onTap: onTap,
      ),
    );
  }
}

class _PhoneEmptyState extends StatelessWidget {
  final String phoneNumber;
  final bool hasKeyword;

  const _PhoneEmptyState({
    required this.phoneNumber,
    required this.hasKeyword,
  });

  @override
  Widget build(BuildContext context) {
    final text = hasKeyword ? '没有匹配的平台记录' : '$phoneNumber 暂无绑定记录';
    return Center(
      child: Column(
        children: [
          Icon(
            Icons.inbox_outlined,
            size: 48,
            color: AppTheme.textHint.withValues(alpha: 0.7),
          ),
          const SizedBox(height: 12),
          Text(
            text,
            style: const TextStyle(color: AppTheme.textSecondary),
          ),
        ],
      ),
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

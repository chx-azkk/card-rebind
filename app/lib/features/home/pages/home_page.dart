import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../models/binding_model.dart';
import '../../../services/binding_service.dart';

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _refreshHomeData();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    if (state == AppLifecycleState.resumed) {
      _refreshHomeData();
    }
  }

  void _refreshHomeData() {
    ref.invalidate(bindingsProvider(null));
    ref.invalidate(bindingStatsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final bindingsAsync = ref.watch(bindingsProvider(null));

    return Scaffold(
      appBar: AppBar(
        title: const Text('手机号管理'),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () {
              showSearch(
                context: context,
                delegate: _BindingSearchDelegate(),
              );
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => _refreshHomeData(),
        child: bindingsAsync.when(
          data: (bindings) {
            final summaries = _buildPhoneSummaries(bindings);
            final totalBindings = summaries.fold<int>(
              0,
              (sum, item) => sum + item.bindingCount,
            );
            final pendingCount = summaries.fold<int>(
              0,
              (sum, item) => sum + item.pendingCount,
            );

            return CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: _DataBoard(
                    phoneCount: summaries.length,
                    bindingCount: totalBindings,
                    pendingCount: pendingCount,
                    onAdd: () => context.go('/add'),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            '选择手机号',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          '${summaries.length} 个号码',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (summaries.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      child: _EmptyState(onAdd: () => context.go('/add')),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    sliver: SliverList.builder(
                      itemCount: summaries.length,
                      itemBuilder: (context, index) {
                        final summary = summaries[index];
                        return _PhoneSummaryCard(
                          summary: summary,
                          onTap: () async {
                            await context.push(
                              '/home/phone/${Uri.encodeComponent(summary.phoneNumber)}',
                            );
                            if (!context.mounted) return;
                            _refreshHomeData();
                          },
                        );
                      },
                    ),
                  ),
              ],
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('加载失败: $e')),
        ),
      ),
    );
  }

  List<_PhoneSummary> _buildPhoneSummaries(List<BindingModel> bindings) {
    final grouped = <String, List<BindingModel>>{};
    for (final binding in bindings) {
      final phone = binding.phoneNumber.trim();
      if (phone.isEmpty) continue;
      grouped.putIfAbsent(phone, () => []).add(binding);
    }

    final summaries = grouped.entries.map((entry) {
      final items = entry.value
        ..sort((a, b) => b.identifiedAt.compareTo(a.identifiedAt));
      final preview = <String>[];
      for (final item in items) {
        final name = (item.platformName ?? '未知平台').trim();
        if (!preview.contains(name)) {
          preview.add(name);
        }
        if (preview.length >= 3) break;
      }
      return _PhoneSummary(
        phoneNumber: entry.key,
        bindingCount: items.length,
        pendingCount: items.where((item) => item.needsConfirm).length,
        latestIdentifiedAt: items.first.identifiedAt,
        previewPlatforms: preview,
      );
    }).toList()
      ..sort((a, b) => b.latestIdentifiedAt.compareTo(a.latestIdentifiedAt));

    return summaries;
  }
}

class _PhoneSummary {
  final String phoneNumber;
  final int bindingCount;
  final int pendingCount;
  final DateTime latestIdentifiedAt;
  final List<String> previewPlatforms;

  const _PhoneSummary({
    required this.phoneNumber,
    required this.bindingCount,
    required this.pendingCount,
    required this.latestIdentifiedAt,
    required this.previewPlatforms,
  });
}

class _DataBoard extends StatelessWidget {
  final int phoneCount;
  final int bindingCount;
  final int pendingCount;
  final VoidCallback onAdd;

  const _DataBoard({
    required this.phoneCount,
    required this.bindingCount,
    required this.pendingCount,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF103B73), Color(0xFF146C94), Color(0xFF19A7CE)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(12),
          topRight: Radius.circular(28),
          bottomLeft: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF103B73).withValues(alpha: 0.20),
            blurRadius: 22,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.blur_on_rounded,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '号码数据看板',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '聚合账号内已有绑定记录',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.45,
                        color: Colors.white.withValues(alpha: 0.78),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              TextButton.icon(
                onPressed: onAdd,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: Colors.white.withValues(alpha: 0.10),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('添加'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _BoardMetric(
                  label: '手机号',
                  value: '$phoneCount',
                  icon: Icons.phone_android_rounded,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _BoardMetric(
                  label: '绑定记录',
                  value: '$bindingCount',
                  icon: Icons.account_tree_outlined,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _BoardMetric(
                  label: '待确认',
                  value: '$pendingCount',
                  icon: Icons.pending_actions_outlined,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BoardMetric extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _BoardMetric({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: Colors.white.withValues(alpha: 0.92)),
          const SizedBox(height: 18),
          Text(
            value,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.76),
            ),
          ),
        ],
      ),
    );
  }
}

class _PhoneSummaryCard extends StatelessWidget {
  final _PhoneSummary summary;
  final Future<void> Function() onTap;

  const _PhoneSummaryCard({
    required this.summary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.phone_android_rounded,
                  color: AppTheme.primaryColor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            summary.phoneNumber,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (summary.pendingCount > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  AppTheme.warningColor.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${summary.pendingCount} 待确认',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.warningColor,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '共 ${summary.bindingCount} 条绑定 · 最近更新 ${summary.latestIdentifiedAt.month}月${summary.latestIdentifiedAt.day}日',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    if (summary.previewPlatforms.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: summary.previewPlatforms
                            .map((platform) => _PreviewTag(label: platform))
                            .toList(),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              const Icon(Icons.chevron_right, color: AppTheme.textHint),
            ],
          ),
        ),
      ),
    );
  }
}

class _PreviewTag extends StatelessWidget {
  final String label;

  const _PreviewTag({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: AppTheme.primaryColor,
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onAdd;

  const _EmptyState({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        children: [
          Icon(
            Icons.inbox_outlined,
            size: 48,
            color: AppTheme.textHint.withValues(alpha: 0.7),
          ),
          const SizedBox(height: 12),
          const Text(
            '还没有可管理的手机号',
            style: TextStyle(color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add),
            label: const Text('添加第一条绑定'),
          ),
        ],
      ),
    );
  }
}

class _BindingSearchDelegate extends SearchDelegate {
  @override
  List<Widget> buildActions(BuildContext context) =>
      [IconButton(icon: const Icon(Icons.clear), onPressed: () => query = '')];

  @override
  Widget buildLeading(BuildContext context) => IconButton(
        icon: const Icon(Icons.arrow_back),
        onPressed: () => close(context, null),
      );

  @override
  Widget buildResults(BuildContext context) => _buildSearchResults(context);

  @override
  Widget buildSuggestions(BuildContext context) => _buildSearchResults(context);

  Widget _buildSearchResults(BuildContext context) {
    if (query.trim().isEmpty) {
      return const Center(
        child: Text(
          '输入平台名称或手机号搜索',
          style: TextStyle(color: AppTheme.textHint),
        ),
      );
    }

    return Consumer(
      builder: (context, ref, _) {
        final bindingsAsync = ref.watch(bindingsProvider(null));
        return bindingsAsync.when(
          data: (bindings) {
            final q = query.trim().toLowerCase();
            final filtered = bindings.where((binding) {
              final nameMatch =
                  (binding.platformName ?? '').toLowerCase().contains(q);
              final phoneMatch = binding.phoneNumber.contains(q);
              return nameMatch || phoneMatch;
            }).toList();

            if (filtered.isEmpty) {
              return const Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.search_off, size: 48, color: AppTheme.textHint),
                    SizedBox(height: 12),
                    Text(
                      '没有找到相关绑定记录',
                      style: TextStyle(color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              );
            }

            return ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: filtered.length,
              itemBuilder: (context, index) {
                final binding = filtered[index];
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.apps_rounded,
                        color: AppTheme.primaryColor,
                        size: 18,
                      ),
                    ),
                    title: Text(
                      binding.platformName ?? '未知平台',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      binding.phoneNumber.isNotEmpty
                          ? binding.phoneNumber
                          : '未填写手机号',
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: binding.needsConfirm
                        ? const Chip(
                            label: Text('待确认', style: TextStyle(fontSize: 10)),
                            backgroundColor: Color(0x1FFFA500),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          )
                        : null,
                    onTap: () {
                      close(context, null);
                      context.push('/binding/${binding.id}');
                    },
                  ),
                );
              },
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('加载失败: $e')),
        );
      },
    );
  }
}

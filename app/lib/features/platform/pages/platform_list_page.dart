import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/platform_model.dart';
import '../../../services/platform_service.dart';

class PlatformListPage extends ConsumerStatefulWidget {
  const PlatformListPage({super.key});

  @override
  ConsumerState<PlatformListPage> createState() => _PlatformListPageState();
}

class _PlatformListPageState extends ConsumerState<PlatformListPage> {
  String? _selectedCategory;
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final platformsAsync = _searchController.text.isNotEmpty
        ? ref.watch(platformSearchProvider(_searchController.text))
        : ref.watch(platformsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('平台管理'),
      ),
      body: Column(
        children: [
          Container(
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: LinearGradient(
                colors: [
                  AppTheme.primaryColor.withValues(alpha: 0.08),
                  AppTheme.accentColor.withValues(alpha: 0.05),
                ],
              ),
              border: Border.all(
                  color: AppTheme.primaryColor.withValues(alpha: 0.14)),
            ),
            child: const Row(
              children: [
                Icon(Icons.widgets_rounded, color: AppTheme.primaryColor),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '维护平台词库，提升自动识别准确率。官方平台不可删除，自定义平台可随时调整。',
                    style:
                        TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                  ),
                ),
              ],
            ),
          ),
          // 搜索栏
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: '搜索平台...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {});
                        },
                      )
                    : null,
              ),
            ),
          ),

          // 分类筛选
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: const Text('全部'),
                    selected: _selectedCategory == null,
                    onSelected: (_) => setState(() => _selectedCategory = null),
                  ),
                ),
                ...PlatformService.categories.map((cat) {
                  final color = PlatformModel.categoryColors[cat] ?? 0xFF8C8C8C;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(cat),
                      selected: _selectedCategory == cat,
                      selectedColor: Color(color).withValues(alpha: 0.15),
                      onSelected: (selected) {
                        setState(
                            () => _selectedCategory = selected ? cat : null);
                      },
                    ),
                  );
                }),
              ],
            ),
          ),

          // 平台列表
          Expanded(
            child: platformsAsync.when(
              data: (platforms) {
                final filtered = _selectedCategory != null
                    ? platforms
                        .where((p) => p.category == _selectedCategory)
                        .toList()
                    : platforms;

                if (filtered.isEmpty) {
                  return const Center(
                    child: Text('暂无匹配平台',
                        style: TextStyle(color: AppTheme.textHint)),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final platform = filtered[index];
                    final color = PlatformModel
                            .categoryColors[platform.category ?? '其他'] ??
                        0xFF8C8C8C;
                    final tone = Color(color);
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 4),
                        leading: Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: tone.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Center(
                            child: Text(
                              platform.name.substring(0, 1),
                              style: TextStyle(
                                color: tone,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ),
                        ),
                        title: Text(platform.name),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              _buildTag(
                                platform.category ?? '其他',
                                background: tone.withValues(alpha: 0.12),
                                textColor: tone,
                              ),
                              _buildTag(
                                platform.isOfficial ? '官方' : '自定义',
                                background: platform.isOfficial
                                    ? AppTheme.successColor
                                        .withValues(alpha: 0.12)
                                    : AppTheme.warningColor
                                        .withValues(alpha: 0.12),
                                textColor: platform.isOfficial
                                    ? AppTheme.successColor
                                    : AppTheme.warningColor,
                              ),
                            ],
                          ),
                        ),
                        trailing: !platform.isOfficial
                            ? IconButton(
                                icon: const Icon(Icons.delete_outline,
                                    color: AppTheme.dangerColor),
                                onPressed: () async {
                                  final confirmed = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: const Text('删除平台'),
                                      content:
                                          Text('确定要删除 "${platform.name}" 吗？'),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, false),
                                          child: const Text('取消'),
                                        ),
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, true),
                                          child: const Text('删除'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirmed == true) {
                                    try {
                                      await PlatformService.deletePlatform(
                                        platform.id,
                                      );
                                      ref.invalidate(platformsProvider);
                                    } catch (e) {
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(content: Text('$e')),
                                      );
                                    }
                                  }
                                },
                              )
                            : const Icon(Icons.verified_rounded,
                                color: AppTheme.successColor),
                      ),
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('加载失败: $e')),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddPlatformDialog(),
        tooltip: '添加平台',
        child: const Icon(Icons.add),
      ),
    );
  }

  void _showAddPlatformDialog() {
    final nameController = TextEditingController();
    String? category;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('批量添加自定义平台'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                maxLines: 6,
                decoration: const InputDecoration(
                  hintText: '每行一个平台名称，或使用逗号分隔',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: category,
                decoration: const InputDecoration(hintText: '选择分类'),
                items: PlatformService.categories
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (v) => setDialogState(() => category = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            ElevatedButton(
              onPressed: () async {
                final names = nameController.text
                    .split(RegExp(r'[\n,，;；]+'))
                    .map((item) => item.trim())
                    .where((item) => item.isNotEmpty)
                    .toSet()
                    .toList();
                if (names.isEmpty) return;
                final created = await PlatformService.createPlatforms(
                  names: names,
                  category: category,
                );
                if (!mounted) return;
                ref.invalidate(platformsProvider);
                if (ctx.mounted) {
                  Navigator.pop(ctx);
                }
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('已处理 ${created.length} 个平台')),
                );
              },
              child: const Text('批量添加'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTag(
    String label, {
    required Color background,
    required Color textColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          color: textColor,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

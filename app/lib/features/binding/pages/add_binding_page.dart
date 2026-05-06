import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../models/platform_model.dart';
import '../../../services/binding_service.dart';
import '../../../services/platform_service.dart';
import '../../../services/user_preferences_service.dart';

class AddBindingPage extends ConsumerStatefulWidget {
  const AddBindingPage({super.key});

  @override
  ConsumerState<AddBindingPage> createState() => _AddBindingPageState();
}

class _AddBindingPageState extends ConsumerState<AddBindingPage> {
  final _phoneController = TextEditingController();
  final _smsController = TextEditingController();
  final _customPlatformController = TextEditingController();
  final _searchController = TextEditingController();

  final Set<String> _selectedPlatformIds = <String>{};
  String? _selectedCategory;
  List<String> _recentPhones = [];
  bool _isCustomPlatform = false;
  bool _isSaving = false;
  bool _isSearchVisible = false;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      if (mounted) setState(() {});
    });
    _customPlatformController.addListener(() {
      if (_isCustomPlatform && mounted) setState(() {});
    });
    _loadPhoneSuggestions();
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _smsController.dispose();
    _customPlatformController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadPhoneSuggestions() async {
    final defaultPhone = await UserPreferencesService.getDefaultPhoneNumber();
    final phones = await BindingService.getPhoneNumbers();
    if (!mounted) return;

    setState(() {
      _recentPhones = phones;
      if ((defaultPhone ?? '').isNotEmpty &&
          _phoneController.text.trim().isEmpty) {
        _phoneController.text = defaultPhone!;
      }
    });
  }

  Future<void> _save() async {
    if (_selectedPlatformIds.isEmpty && !_isCustomPlatform) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请至少选择一个平台')),
      );
      return;
    }
    final customNames = _customPlatformNames;
    if (_isCustomPlatform && customNames.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请输入至少一个自定义平台名称')),
      );
      return;
    }
    if (_phoneController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请输入手机号')),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      late final List<String> platformIds;
      if (_isCustomPlatform) {
        final platforms = await PlatformService.createPlatforms(
          names: customNames,
          category: _selectedCategory,
        );
        platformIds = platforms.map((item) => item.id).toList();
      } else {
        platformIds = _selectedPlatformIds.toList();
      }

      final created = await BindingService.addManualBindings(
        platformIds: platformIds,
        phoneNumber: _phoneController.text.trim(),
        rawSmsText: _smsController.text.trim().isNotEmpty
            ? _smsController.text.trim()
            : null,
      );

      if (mounted) {
        await UserPreferencesService.setDefaultPhoneNumber(
          _phoneController.text.trim(),
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('已新增 ${created.length} 条绑定记录'),
            backgroundColor: AppTheme.successColor,
          ),
        );
        context.go('/home');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('添加失败: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final platformsAsync = ref.watch(platformsProvider);

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(title: const Text('添加绑定')),
      body: platformsAsync.when(
        data: (platforms) {
          final filteredPlatforms = _filterPlatforms(platforms);
          final selectedPlatformNames = platforms
              .where((platform) => _selectedPlatformIds.contains(platform.id))
              .map((platform) => platform.name)
              .toList();

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildIntroCard(),
                const SizedBox(height: 12),
                _buildPlatformCard(
                  filteredPlatforms,
                  selectedPlatformNames: selectedPlatformNames,
                ),
                const SizedBox(height: 12),
                _buildPhoneCard(),
                const SizedBox(height: 12),
                _buildSmsCard(),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: _isSaving ? null : _save,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_circle_outline),
                  label: Text(
                    _isSaving
                        ? '保存中...'
                        : '保存${_selectedPlatformIds.length > 1 ? _selectedPlatformIds.length : ""}绑定记录',
                  ),
                ),
              ],
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载平台失败: $e')),
      ),
    );
  }

  Widget _buildIntroCard() {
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
        boxShadow: [
          BoxShadow(
            color: AppTheme.primaryColor.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.playlist_add_check_circle_rounded,
                color: AppTheme.primaryColor,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  '手动补录绑定关系',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            '按平台 + 手机号创建绑定记录，可选附加短信内容作为留档或辅助信息。',
            style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: const [
              _MiniTag(icon: Icons.apps_outlined, label: '选择平台'),
              _MiniTag(icon: Icons.phone_android_outlined, label: '填写手机号'),
              _MiniTag(icon: Icons.sms_outlined, label: '可附加短信'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPlatformCard(
    List<PlatformModel> filteredPlatforms, {
    List<String> selectedPlatformNames = const [],
  }) {
    final activeCustomName = _customPlatformNames.join('、');
    final hasSelectedSummary =
        (_isCustomPlatform && activeCustomName.isNotEmpty) ||
            (!_isCustomPlatform && selectedPlatformNames.isNotEmpty);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _SectionHeader(
              icon: Icons.apps_rounded,
              title: '选择平台',
              subtitle: '支持分类筛选、搜索和自定义平台。',
            ),
            const SizedBox(height: 10),
            _SoftPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.tune_rounded,
                        size: 16,
                        color: AppTheme.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      const Text(
                        '分类筛选',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      const Spacer(),
                      _SearchToggleButton(
                        active: _isSearchVisible,
                        hasKeyword: _searchController.text.trim().isNotEmpty,
                        onTap: () {
                          setState(() {
                            if (_isSearchVisible &&
                                _searchController.text.trim().isEmpty) {
                              _isSearchVisible = false;
                            } else {
                              _isSearchVisible = true;
                            }
                          });
                        },
                      ),
                    ],
                  ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: !_isSearchVisible
                        ? const SizedBox.shrink()
                        : Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 38),
                              child: TextField(
                                controller: _searchController,
                                autofocus: true,
                                textAlignVertical: TextAlignVertical.center,
                                decoration: InputDecoration(
                                  hintText: '搜索平台',
                                  prefixIcon:
                                      const Icon(Icons.search, size: 18),
                                  suffixIcon:
                                      _searchController.text.trim().isEmpty
                                          ? IconButton(
                                              icon: const Icon(
                                                Icons.close,
                                                size: 16,
                                              ),
                                              onPressed: () {
                                                setState(() {
                                                  _isSearchVisible = false;
                                                });
                                              },
                                            )
                                          : IconButton(
                                              icon: const Icon(
                                                Icons.close,
                                                size: 16,
                                              ),
                                              onPressed: () {
                                                setState(() {
                                                  _searchController.clear();
                                                  _isSearchVisible = false;
                                                });
                                              },
                                            ),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 0,
                                  ),
                                  filled: true,
                                  fillColor: Colors.white,
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(
                                      color: AppTheme.divider,
                                    ),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide(
                                      color: AppTheme.primaryColor.withValues(
                                        alpha: 0.35,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 42,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        _CategoryFilterChip(
                          label: '全部',
                          selected: _selectedCategory == null,
                          color: AppTheme.primaryColor,
                          onTap: () => setState(() => _selectedCategory = null),
                        ),
                        const SizedBox(width: 8),
                        ...PlatformService.categories.expand((cat) {
                          final color = Color(
                            PlatformModel.categoryColors[cat] ?? 0xFF8C8C8C,
                          );
                          return [
                            _CategoryFilterChip(
                              label: cat,
                              selected: _selectedCategory == cat,
                              color: color,
                              onTap: () {
                                setState(() {
                                  _selectedCategory =
                                      _selectedCategory == cat ? null : cat;
                                });
                              },
                            ),
                            const SizedBox(width: 8),
                          ];
                        }),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (hasSelectedSummary) ...[
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppTheme.primaryColor.withValues(alpha: 0.15),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        size: 18,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _isCustomPlatform
                            ? '将创建 ${_customPlatformNames.length} 个自定义平台：$activeCustomName'
                            : '已选择 ${selectedPlatformNames.length} 个平台：${selectedPlatformNames.take(3).join("、")}${selectedPlatformNames.length > 3 ? "..." : ""}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),
            Container(
              constraints: const BoxConstraints(maxHeight: 236),
              decoration: BoxDecoration(
                color: const Color(0xFFF7F9FC),
                border: Border.all(color: AppTheme.divider),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.02),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: filteredPlatforms.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          '没有匹配的平台，可以使用下方自定义平台。',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppTheme.textSecondary),
                        ),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.all(10),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 1.42,
                      ),
                      itemCount: filteredPlatforms.length,
                      itemBuilder: (context, index) {
                        final platform = filteredPlatforms[index];
                        final selected =
                            _selectedPlatformIds.contains(platform.id);
                        final color = Color(
                          PlatformModel
                                  .categoryColors[platform.category ?? '其他'] ??
                              0xFF8C8C8C,
                        );
                        return _PlatformOptionCard(
                          platform: platform,
                          selected: selected,
                          accentColor: color,
                          onTap: () {
                            setState(() {
                              _isCustomPlatform = false;
                              if (selected) {
                                _selectedPlatformIds.remove(platform.id);
                              } else {
                                _selectedPlatformIds.add(platform.id);
                              }
                            });
                          },
                        );
                      },
                    ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
              decoration: BoxDecoration(
                color: _isCustomPlatform
                    ? AppTheme.primaryColor.withValues(alpha: 0.08)
                    : const Color(0xFFF7F9FC),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _isCustomPlatform
                      ? AppTheme.primaryColor.withValues(alpha: 0.15)
                      : AppTheme.divider,
                ),
              ),
              child: SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _isCustomPlatform,
                title: const Text('使用自定义平台'),
                subtitle: const Text(
                  '当列表没有对应平台时使用',
                  style: TextStyle(fontSize: 12),
                ),
                onChanged: (value) {
                  setState(() {
                    _isCustomPlatform = value;
                    if (_isCustomPlatform) {
                      _selectedPlatformIds.clear();
                    }
                  });
                },
              ),
            ),
            if (_isCustomPlatform) ...[
              const SizedBox(height: 10),
              _SoftPanel(
                child: TextField(
                  controller: _customPlatformController,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    hintText: '输入平台名称，支持每行一个或用逗号分隔',
                    prefixIcon: Icon(Icons.edit),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPhoneCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _SectionHeader(
              icon: Icons.phone_android_rounded,
              title: '手机号',
              subtitle: '默认会优先带入最近使用的手机号。',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                hintText: '输入绑定的手机号',
                prefixIcon: Icon(Icons.phone_android),
              ),
            ),
            if (_recentPhones.isNotEmpty) ...[
              const SizedBox(height: 10),
              _SoftPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '预设手机号',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 44,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _recentPhones.take(8).length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          final phone = _recentPhones[index];
                          final selected =
                              _phoneController.text.trim() == phone;
                          return _PhonePresetChip(
                            phone: phone,
                            selected: selected,
                            compact: true,
                            onTap: () {
                              setState(() => _phoneController.text = phone);
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSmsCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _SectionHeader(
              icon: Icons.sms_outlined,
              title: '短信内容（可选）',
              subtitle: '可作为辅助识别或后续留档。',
            ),
            const SizedBox(height: 12),
            _SoftPanel(
              child: TextField(
                controller: _smsController,
                maxLines: 4,
                decoration: const InputDecoration(
                  hintText: '粘贴短信内容，可辅助识别',
                  alignLabelWithHint: true,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<PlatformModel> _filterPlatforms(List<PlatformModel> platforms) {
    final keyword = _searchController.text.trim().toLowerCase();
    return platforms.where((platform) {
      final categoryMatch =
          _selectedCategory == null || platform.category == _selectedCategory;
      final keywordMatch = keyword.isEmpty ||
          platform.name.toLowerCase().contains(keyword) ||
          (platform.category ?? '').toLowerCase().contains(keyword);
      return categoryMatch && keywordMatch;
    }).toList();
  }

  List<String> get _customPlatformNames {
    final raw = _customPlatformController.text;
    return raw
        .split(RegExp(r'[\n,，;；]+'))
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toSet()
        .toList();
  }
}

class _SoftPanel extends StatelessWidget {
  final Widget child;

  const _SoftPanel({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F9FC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.divider),
      ),
      child: child,
    );
  }
}

class _CategoryFilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  const _CategoryFilterChip({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.16) : Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? color.withValues(alpha: 0.42) : AppTheme.divider,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: color.withValues(alpha: 0.10),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected ? color : AppTheme.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _SearchToggleButton extends StatelessWidget {
  final bool active;
  final bool hasKeyword;
  final VoidCallback onTap;

  const _SearchToggleButton({
    required this.active,
    required this.hasKeyword,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final highlighted = active || hasKeyword;

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: highlighted
              ? AppTheme.primaryColor.withValues(alpha: 0.12)
              : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: highlighted
                ? AppTheme.primaryColor.withValues(alpha: 0.20)
                : AppTheme.divider,
          ),
        ),
        child: Icon(
          Icons.search_rounded,
          size: 18,
          color: highlighted ? AppTheme.primaryColor : AppTheme.textSecondary,
        ),
      ),
    );
  }
}

class _PhonePresetChip extends StatelessWidget {
  final String phone;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  const _PhonePresetChip({
    required this.phone,
    required this.selected,
    this.compact = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 12 : 14,
          vertical: compact ? 9 : 10,
        ),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primaryColor : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? AppTheme.primaryColor
                : AppTheme.primaryColor.withValues(alpha: 0.12),
          ),
          boxShadow: [
            BoxShadow(
              color:
                  (selected ? AppTheme.primaryColor : const Color(0xFF0F172A))
                      .withValues(alpha: selected ? 0.16 : 0.04),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              selected ? Icons.check_circle : Icons.history,
              size: compact ? 15 : 16,
              color: selected ? Colors.white : AppTheme.primaryColor,
            ),
            const SizedBox(width: 8),
            Text(
              phone,
              style: TextStyle(
                fontSize: compact ? 11.5 : 12,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : AppTheme.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlatformOptionCard extends StatelessWidget {
  final PlatformModel platform;
  final bool selected;
  final Color accentColor;
  final VoidCallback onTap;

  const _PlatformOptionCard({
    required this.platform,
    required this.selected,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? accentColor.withValues(alpha: 0.12) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? accentColor.withValues(alpha: 0.48)
                : AppTheme.divider,
          ),
          boxShadow: [
            BoxShadow(
              color: (selected ? accentColor : const Color(0xFF0F172A))
                  .withValues(alpha: selected ? 0.10 : 0.03),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Center(
                    child: Text(
                      platform.name.substring(0, 1),
                      style: TextStyle(
                        color: accentColor,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? accentColor : const Color(0xFFF3F5F8),
                  ),
                  child: Icon(
                    selected ? Icons.check_rounded : Icons.add_rounded,
                    size: 14,
                    color: selected ? Colors.white : AppTheme.textHint,
                  ),
                ),
              ],
            ),
            const Spacer(),
            Text(
              platform.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              platform.category ?? '其他',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: selected ? accentColor : AppTheme.textSecondary,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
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
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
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

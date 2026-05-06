import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/recognition_record_model.dart';
import '../../../models/sms_model.dart';
import '../../../services/binding_service.dart';
import '../../../services/engine/engine_factory.dart';
import '../../../services/recognition_record_service.dart';
import '../../../services/engine/regex_engine.dart';
import '../../../services/native_config_service.dart';
import '../../../services/sms_reader_service.dart';

enum _HistoryFilter { verificationOnly, all }

class _SimHistoryGroup {
  final String key;
  final String label;
  final String? phoneNumber;
  final List<SmsMessage> messages;
  final int sortOrder;

  const _SimHistoryGroup({
    required this.key,
    required this.label,
    required this.phoneNumber,
    required this.messages,
    required this.sortOrder,
  });
}

class SmsCenterPage extends ConsumerStatefulWidget {
  const SmsCenterPage({super.key});

  @override
  ConsumerState<SmsCenterPage> createState() => _SmsCenterPageState();
}

class _SmsCenterPageState extends ConsumerState<SmsCenterPage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const int _historyLimit = 100;
  static const int _pageSize = 40;
  static const String _permissionGuideShownKey = 'sms_permission_guide_shown';

  late TabController _tabController;
  final _smsTextController = TextEditingController();
  final _historyScrollController = ScrollController();
  final _regexEngine = RegexEngine();
  final _timeFormat = DateFormat('MM-dd HH:mm');
  final _dateFormat = DateFormat('yyyy-MM-dd');
  final Map<String, bool> _historyVerificationMap = {};
  final Map<String, _HistoryFilter> _groupFilters = {};
  final Map<String, int> _groupVisibleCounts = {};

  List<SmsMessage> _historySms = [];
  List<RecognitionRecordModel> _recognitionRecords = [];
  bool _isProcessing = false;
  bool _isLoadingHistory = false;
  bool _isLoadingRecognitionRecords = false;
  bool _isListening = false;
  bool _isBatchProcessing = false;
  int _processingCount = 0;
  String? _selectedGroupKey;
  DateTime? _startDate;
  DateTime? _endDate;
  StreamSubscription<SmsMessage>? _smsSubscription;
  final Set<String> _realtimeHandledHashes = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tabController = TabController(length: 3, vsync: this);
    _historyScrollController.addListener(_handleHistoryScroll);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadRecognitionRecords();
      if (Platform.isAndroid) {
        _loadSmsHistory();
        _startListening();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tabController.dispose();
    _smsTextController.dispose();
    _historyScrollController
      ..removeListener(_handleHistoryScroll)
      ..dispose();
    _stopListening();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    if (state == AppLifecycleState.resumed) {
      _loadRecognitionRecords();
      if (Platform.isAndroid) {
        _loadSmsHistory();
        if (!_isListening) {
          _startListening();
        }
      }
    }
  }

  void _handleHistoryScroll() {
    if (!_historyScrollController.hasClients) return;
    final position = _historyScrollController.position;
    if (position.pixels >= position.maxScrollExtent - 240) {
      _loadMoreForSelectedGroup();
    }
  }

  void _startListening() {
    _smsSubscription?.cancel();
    _smsSubscription = SmsReaderService.startListening().listen(
      (sms) => _handleRealtimeSms(sms),
      onError: (_) {
        if (mounted) {
          setState(() => _isListening = false);
        }
      },
      onDone: () {
        if (mounted) {
          setState(() => _isListening = false);
        }
      },
    );

    if (mounted) {
      setState(() => _isListening = true);
    }
  }

  void _stopListening() {
    _smsSubscription?.cancel();
    _smsSubscription = null;
    _isListening = false;
  }

  Future<void> _loadRecognitionRecords() async {
    if (!mounted) return;
    setState(() => _isLoadingRecognitionRecords = true);
    try {
      final records = await RecognitionRecordService.getRecords();
      if (!mounted) return;
      setState(() {
        _recognitionRecords = records;
        _isLoadingRecognitionRecords = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingRecognitionRecords = false);
    }
  }

  Future<void> _handleRealtimeSms(SmsMessage sms) async {
    if (mounted) {
      setState(() {
        _historySms = [sms, ..._historySms];
        _historyVerificationMap.remove(_smsKey(sms));
        _groupVisibleCounts.clear();
        _ensureGroupSelection();
      });
    }

    final smsHash = sms.hash?.trim();
    final shouldProcessLocally = smsHash == null ||
        smsHash.isEmpty ||
        _realtimeHandledHashes.add(smsHash);
    if (shouldProcessLocally) {
      await _processSmsSafe(
        sms,
        recordSource: 'foreground_realtime',
        persistRecord: false,
        persistBinding: false,
      );
    }

    await Future.delayed(const Duration(milliseconds: 1800));
    if (!mounted) return;
    await _loadRecognitionRecords();
  }

  Future<void> _loadSmsHistory() async {
    if (!mounted) return;

    setState(() => _isLoadingHistory = true);
    try {
      final sms = await SmsReaderService.readSmsHistory(
        limit: _historyLimit,
        startDate: _startDate,
        endDate: _effectiveEndDate,
      );

      if (!mounted) return;
      setState(() {
        _historySms = sms;
        _historyVerificationMap.clear();
        _groupVisibleCounts.clear();
        _ensureGroupSelection();
        _isLoadingHistory = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingHistory = false);
      }
    }
  }

  Future<void> _pickDateRange() async {
    final now = DateUtils.dateOnly(DateTime.now());
    DateTime tempStart = DateUtils.dateOnly(
      _startDate ?? now.subtract(const Duration(days: 30)),
    );
    DateTime tempEnd = DateUtils.dateOnly(_endDate ?? now);
    bool editingStart = true;
    final startNotifier = ValueNotifier<DateTime>(tempStart);
    final endNotifier = ValueNotifier<DateTime>(tempEnd);
    final editingNotifier = ValueNotifier<bool>(editingStart);

    final picked = await showModalBottomSheet<DateTimeRange>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            void applyPreset(int days) {
              final presetEnd = now;
              final presetStart = now.subtract(Duration(days: days - 1));
              setSheetState(() {
                tempStart = presetStart;
                tempEnd = presetEnd;
                editingStart = true;
              });
              startNotifier.value = tempStart;
              endNotifier.value = tempEnd;
              editingNotifier.value = true;
            }

            return SafeArea(
              top: false,
              child: Container(
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.10),
                      blurRadius: 28,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color:
                                AppTheme.primaryColor.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.date_range_rounded,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '历史短信时间范围',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                '选择一个精确区间，筛选对应时间内的历史短信。',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        _DatePresetChip(
                          label: '今天',
                          onTap: () => applyPreset(1),
                        ),
                        _DatePresetChip(
                          label: '近 7 天',
                          onTap: () => applyPreset(7),
                        ),
                        _DatePresetChip(
                          label: '近 30 天',
                          onTap: () => applyPreset(30),
                        ),
                        _DatePresetChip(
                          label: '近 90 天',
                          onTap: () => applyPreset(90),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    AnimatedBuilder(
                      animation: Listenable.merge([
                        startNotifier,
                        endNotifier,
                        editingNotifier,
                      ]),
                      builder: (context, _) => Row(
                        children: [
                          Expanded(
                            child: _DateValueCard(
                              label: '开始日期',
                              value: _dateFormat.format(startNotifier.value),
                              icon: Icons.wb_sunny_outlined,
                              selected: editingNotifier.value,
                              onTap: () {
                                setSheetState(() => editingStart = true);
                                editingNotifier.value = true;
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _DateValueCard(
                              label: '结束日期',
                              value: _dateFormat.format(endNotifier.value),
                              icon: Icons.nights_stay_outlined,
                              selected: !editingNotifier.value,
                              onTap: () {
                                setSheetState(() => editingStart = false);
                                editingNotifier.value = false;
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFF7F9FC),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: AppTheme.divider),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                            child: Row(
                              children: [
                                Icon(
                                  editingStart
                                      ? Icons.wb_sunny_outlined
                                      : Icons.nights_stay_outlined,
                                  size: 14,
                                  color: AppTheme.primaryColor,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  editingStart ? '正在调整开始日期' : '正在调整结束日期',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(
                            height: 220,
                            child: Localizations.override(
                              context: context,
                              locale: const Locale('zh', 'CN'),
                              child: CupertinoTheme(
                                data: const CupertinoThemeData(
                                  primaryColor: AppTheme.primaryColor,
                                ),
                                child: CupertinoDatePicker(
                                  key: ValueKey<String>(
                                    '${editingStart ? 'start' : 'end'}-${(editingStart ? tempStart : tempEnd).millisecondsSinceEpoch}',
                                  ),
                                  mode: CupertinoDatePickerMode.date,
                                  initialDateTime:
                                      editingStart ? tempStart : tempEnd,
                                  minimumDate: editingStart
                                      ? DateTime(now.year - 5)
                                      : tempStart,
                                  maximumDate: editingStart ? tempEnd : now,
                                  use24hFormat: true,
                                  dateOrder: DatePickerDateOrder.ymd,
                                  onDateTimeChanged: (value) {
                                    final normalized =
                                        DateUtils.dateOnly(value);
                                    if (editingStart) {
                                      tempStart = normalized;
                                      if (tempEnd.isBefore(tempStart)) {
                                        tempEnd = tempStart;
                                        endNotifier.value = tempEnd;
                                      }
                                      startNotifier.value = tempStart;
                                    } else {
                                      tempEnd = normalized;
                                      if (tempStart.isAfter(tempEnd)) {
                                        tempStart = tempEnd;
                                        startNotifier.value = tempStart;
                                      }
                                      endNotifier.value = tempEnd;
                                    }
                                  },
                                ),
                              ),
                            ),
                          ),
                          const Padding(
                            padding: EdgeInsets.fromLTRB(14, 0, 14, 12),
                            child: Text(
                              '直接上下滑动滚轮选择日期，点上方卡片可切换编辑开始或结束时间。',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('取消'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () {
                              Navigator.pop(
                                context,
                                DateTimeRange(start: tempStart, end: tempEnd),
                              );
                            },
                            child: const Text('应用范围'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    startNotifier.dispose();
    endNotifier.dispose();
    editingNotifier.dispose();

    if (picked == null || !mounted) return;
    setState(() {
      _startDate = picked.start;
      _endDate = picked.end;
    });
    _loadSmsHistory();
  }

  void _clearDateRange() {
    setState(() {
      _startDate = null;
      _endDate = null;
    });
    _loadSmsHistory();
  }

  DateTime? get _effectiveEndDate {
    final end = _endDate;
    if (end == null) return null;
    return DateTime(end.year, end.month, end.day, 23, 59, 59, 999);
  }

  Future<void> _processSmsSafe(
    SmsMessage sms, {
    bool silent = false,
    IdentifyEngine? engineOverride,
    String? recordSource,
    bool persistRecord = true,
    bool persistBinding = true,
  }) async {
    _processingCount++;
    if (mounted) {
      setState(() => _isProcessing = true);
    }

    try {
      final engineMode = await NativeConfigService.getEngineModeValue();
      final engine = engineOverride ?? EngineFactory.create(EngineMode.regex);
      if (!mounted && engineOverride == null) return;

      final result = await engine.identify(sms);
      if (!mounted && engineOverride == null) return;

      RecognitionRecordModel? savedRecord;
      if (persistRecord) {
        savedRecord = await RecognitionRecordService.addRecord(
          sms: sms,
          result: result,
          source: recordSource ?? 'foreground',
          engine: engineMode,
        );
      } else {
        savedRecord = _buildEphemeralRecognitionRecord(
          sms: sms,
          result: result,
          source: recordSource ?? 'foreground',
          engine: engineMode,
        );
      }

      if (mounted && savedRecord != null) {
        setState(() {
          _upsertRecognitionRecord(savedRecord!);
        });
      }

      if (persistBinding &&
          result.isBindAction &&
          result.platformName != null) {
        try {
          await BindingService.processSms(sms, resultOverride: result);
        } catch (_) {}

        if (mounted && !silent) {
          _showSnackBar(
            content: Text('已识别为 ${result.platformName} 的绑定短信'),
            backgroundColor: AppTheme.successColor,
          );
        }
      } else if (mounted && !silent) {
        _showSnackBar(
          content: const Text('该短信不属于绑定验证码，已忽略'),
        );
      }
    } catch (e) {
      if (mounted && !silent) {
        _showSnackBar(content: Text('处理失败：$e'));
      }
    } finally {
      _processingCount--;
      if (mounted) {
        setState(() => _isProcessing = _processingCount > 0);
      }
    }
  }

  RecognitionRecordModel _buildEphemeralRecognitionRecord({
    required SmsMessage sms,
    required IdentifyResult result,
    required String source,
    required String engine,
  }) {
    final timestamp = sms.receivedAt ?? DateTime.now();
    final fallbackId = sms.hash ??
        '${timestamp.microsecondsSinceEpoch}_${sms.content.hashCode}';
    return RecognitionRecordModel(
      id: 'local_$fallbackId',
      sms: sms,
      result: result,
      source: source,
      engine: engine,
      identifiedAt: timestamp,
    );
  }

  void _upsertRecognitionRecord(RecognitionRecordModel record) {
    final hash = record.sms.hash?.trim();
    final index = _recognitionRecords.indexWhere((item) {
      if (item.id == record.id) return true;
      final itemHash = item.sms.hash?.trim();
      return hash != null && hash.isNotEmpty && itemHash == hash;
    });

    if (index >= 0) {
      _recognitionRecords[index] = record;
      return;
    }
    _recognitionRecords = [record, ..._recognitionRecords];
  }

  Future<void> _batchIdentifySelectedGroup() async {
    final group = _selectedGroup;
    if (group == null || _isBatchProcessing) return;

    final targetMessages = _filteredMessagesForGroup(group);
    if (targetMessages.isEmpty) {
      _showSnackBar(content: const Text('当前筛选条件下没有可批量识别的短信'));
      return;
    }

    setState(() => _isBatchProcessing = true);
    try {
      final engine = await _buildEngine();
      for (final sms in targetMessages) {
        await _processSmsSafe(
          sms,
          silent: true,
          engineOverride: engine,
          recordSource: 'batch',
        );
      }
      if (!mounted) return;
      _showSnackBar(
        content: Text('已完成 ${targetMessages.length} 条历史短信的批量识别'),
        backgroundColor: AppTheme.successColor,
      );
    } catch (e) {
      if (!mounted) return;
      _showSnackBar(content: Text('批量识别失败：$e'));
    } finally {
      if (mounted) {
        setState(() => _isBatchProcessing = false);
      }
    }
  }

  Future<IdentifyEngine> _buildEngine() async {
    await NativeConfigService.getEngineModeValue();
    return EngineFactory.create(EngineMode.regex);
  }

  void _showSnackBar({required Widget content, Color? backgroundColor}) {
    if (!mounted || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: content, backgroundColor: backgroundColor),
    );
  }

  Future<bool> _shouldShowPermissionGuide() async {
    final prefs = await SharedPreferences.getInstance();
    return !(prefs.getBool(_permissionGuideShownKey) ?? false);
  }

  Future<void> _markPermissionGuideShown() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_permissionGuideShownKey, true);
  }

  Future<void> _showPermissionGuideDialog() async {
    if (!mounted) return;

    Future<void> openSetting(
        Future<bool> Function() action, String fallback) async {
      final opened = await action();
      if (!mounted || opened) return;
      _showSnackBar(content: Text(fallback));
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PopScope(
        canPop: false,
        child: Dialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 24),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.shield_outlined,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        '继续完善后台权限',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      icon: const Icon(Icons.close_rounded),
                      splashRadius: 18,
                      color: AppTheme.textSecondary,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  '短信和卡信息权限已开启。轻触下方项目可继续完善后台识别能力，后续也可以在“设置 - 权限引导”中随时调整。',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 14),
                _PermissionGuideItem(
                  icon: Icons.rocket_launch_outlined,
                  title: '自启动权限',
                  subtitle: '避免重启后或清理后台后无法继续监听。',
                  onTap: () async {
                    await openSetting(
                      NativeConfigService.openAutoStartSettings,
                      '未找到自启动设置页，请手动到系统设置中开启',
                    );
                  },
                ),
                const SizedBox(height: 10),
                _PermissionGuideItem(
                  icon: Icons.notifications_active_outlined,
                  title: '通知类短信权限',
                  subtitle: '小米等机型建议额外开启通知监听相关能力。',
                  onTap: () async {
                    await openSetting(
                      NativeConfigService.openNotificationListenerSettings,
                      '未找到通知监听设置页，请手动到系统设置中开启',
                    );
                  },
                ),
                const SizedBox(height: 10),
                _PermissionGuideItem(
                  icon: Icons.battery_charging_full_outlined,
                  title: '省电策略',
                  subtitle: '建议关闭电池优化或设为无限制后台运行。',
                  onTap: () async {
                    await openSetting(
                      NativeConfigService.openBatteryOptimizationSettings,
                      '未找到电池优化设置页，请手动调整后台运行限制',
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _processManualInput() {
    final text = _smsTextController.text.trim();
    if (text.isEmpty) return;

    final sms = SmsReaderService.parseManualInput(text);
    _processSmsSafe(sms, recordSource: 'manual_input');
    _smsTextController.clear();
  }

  bool _isVerificationSmsCached(SmsMessage sms) {
    final key = _smsKey(sms);
    final cached = _historyVerificationMap[key];
    if (cached != null) return cached;
    final value = _regexEngine.identify(sms).isBindAction;
    _historyVerificationMap[key] = value;
    return value;
  }

  String _smsKey(SmsMessage sms) {
    return [
      sms.sender ?? '',
      sms.content,
      sms.receivedAt?.millisecondsSinceEpoch.toString() ?? '',
      sms.subscriptionId?.toString() ?? '',
      sms.phoneNumber ?? '',
    ].join('|');
  }

  List<_SimHistoryGroup> get _historyGroups {
    final grouped = <String, List<SmsMessage>>{};
    for (final sms in _historySms) {
      final key = _groupKeyForSms(sms);
      grouped.putIfAbsent(key, () => []).add(sms);
    }

    final groups = grouped.entries.map((entry) {
      final messages = entry.value;
      final first = messages.first;
      final resolvedPhone = messages
          .map((sms) => (sms.phoneNumber ?? '').trim())
          .firstWhere((phone) => phone.isNotEmpty, orElse: () => '');
      return _SimHistoryGroup(
        key: entry.key,
        label: first.simLabel,
        phoneNumber: resolvedPhone.isEmpty ? null : resolvedPhone,
        messages: messages,
        sortOrder: _sortOrderForLabel(first.simLabel),
      );
    }).toList()
      ..retainWhere(
        (group) => group.label == '主卡' || group.label == '副卡',
      )
      ..sort((a, b) {
        final byOrder = a.sortOrder.compareTo(b.sortOrder);
        if (byOrder != 0) return byOrder;
        return a.label.compareTo(b.label);
      });

    return groups;
  }

  _SimHistoryGroup? get _selectedGroup {
    final groups = _historyGroups;
    if (groups.isEmpty) return null;
    return groups.firstWhere(
      (group) => group.key == _selectedGroupKey,
      orElse: () => groups.first,
    );
  }

  _HistoryFilter _filterForGroup(String groupKey) {
    return _groupFilters[groupKey] ?? _HistoryFilter.verificationOnly;
  }

  List<SmsMessage> _filteredMessagesForGroup(_SimHistoryGroup group) {
    final filter = _filterForGroup(group.key);
    if (filter == _HistoryFilter.all) {
      return group.messages;
    }
    return group.messages.where(_isVerificationSmsCached).toList();
  }

  int _visibleCountForGroup(_SimHistoryGroup group) {
    final total = _filteredMessagesForGroup(group).length;
    final current = _groupVisibleCounts[group.key] ?? _pageSize;
    return math.min(current, total);
  }

  List<SmsMessage> _visibleMessagesForGroup(_SimHistoryGroup group) {
    final messages = _filteredMessagesForGroup(group);
    final count = _visibleCountForGroup(group);
    return messages.take(count).toList();
  }

  void _ensureGroupSelection() {
    final groups = _historyGroups;
    if (groups.isEmpty) {
      _selectedGroupKey = null;
      return;
    }

    final hasSelected = groups.any((group) => group.key == _selectedGroupKey);
    if (!hasSelected) {
      _selectedGroupKey = groups.first.key;
    }

    for (final group in groups) {
      _groupFilters.putIfAbsent(
          group.key, () => _HistoryFilter.verificationOnly);
      _groupVisibleCounts.putIfAbsent(group.key, () => _pageSize);
    }
  }

  void _selectGroup(String groupKey) {
    if (_selectedGroupKey == groupKey) return;
    setState(() {
      _selectedGroupKey = groupKey;
    });
    if (_historyScrollController.hasClients) {
      _historyScrollController.jumpTo(0);
    }
  }

  void _changeGroupFilter(String groupKey, _HistoryFilter filter) {
    setState(() {
      _groupFilters[groupKey] = filter;
      _groupVisibleCounts[groupKey] = _pageSize;
    });
    if (_historyScrollController.hasClients) {
      _historyScrollController.jumpTo(0);
    }
  }

  void _loadMoreForSelectedGroup() {
    final group = _selectedGroup;
    if (group == null) return;

    final total = _filteredMessagesForGroup(group).length;
    final current = _visibleCountForGroup(group);
    if (current >= total) return;

    setState(() {
      _groupVisibleCounts[group.key] = math.min(current + _pageSize, total);
    });
  }

  String _groupKeyForSms(SmsMessage sms) {
    if (sms.simSlot != null && sms.simSlot! >= 0) {
      return 'slot_${sms.simSlot}';
    }
    if (sms.subscriptionId != null && sms.subscriptionId! >= 0) {
      return 'sub_${sms.subscriptionId}';
    }
    final phone = (sms.phoneNumber ?? '').trim();
    if (phone.isNotEmpty) {
      return 'phone_$phone';
    }
    return 'unknown';
  }

  int _sortOrderForLabel(String label) {
    if (label == '主卡') return 0;
    if (label == '副卡') return 1;
    return 10;
  }

  String get _dateRangeLabel {
    if (_startDate == null || _endDate == null) {
      return '不限时间';
    }
    return '${_dateFormat.format(_startDate!)} 至 ${_dateFormat.format(_endDate!)}';
  }

  String get _historyLimitDescription {
    if (_startDate != null && _endDate != null) {
      return '当前按时间范围读取历史短信，不受默认 100 条限制';
    }
    return '默认最多读取 100 条，仅展示当前设备已装 SIM 对应的短信';
  }

  String _sourceLabel(String source) {
    switch (source) {
      case 'background_worker':
        return '实时短信';
      case 'history':
        return '历史识别';
      case 'manual_input':
        return '手动识别';
      case 'batch':
        return '批量识别';
      default:
        return '识别记录';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('短信中心'),
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(text: Platform.isAndroid ? '自动识别' : '粘贴短信'),
            const Tab(text: '识别结果'),
            const Tab(text: '批量导入'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildAutoTab(),
          _buildResultsTab(),
          _buildImportTab(),
        ],
      ),
    );
  }

  Widget _buildAutoTab() {
    return Platform.isAndroid ? _buildAndroidAutoTab() : _buildManualInputTab();
  }

  Widget _buildAndroidAutoTab() {
    final groups = _historyGroups;
    final selectedGroup = _selectedGroup;

    return CustomScrollView(
      controller: _historyScrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          sliver: SliverList(
            delegate: SliverChildListDelegate.fixed([
              _buildBackendStatusBanner(),
              const SizedBox(height: 12),
              _buildPermissionCard(),
              const SizedBox(height: 12),
              _buildHistoryOverview(groups),
              if (groups.isNotEmpty) ...[
                const SizedBox(height: 12),
                _buildGroupSwitcher(groups),
              ],
              if (selectedGroup != null) ...[
                const SizedBox(height: 12),
                _buildGroupFilterPanel(selectedGroup),
              ],
            ]),
          ),
        ),
        if (_isLoadingHistory)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 24, 16, 24),
              child: Center(child: CircularProgressIndicator()),
            ),
          )
        else if (selectedGroup == null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: _buildHistoryEmptyState(),
            ),
          )
        else
          _buildHistorySliver(selectedGroup),
      ],
    );
  }

  Widget _buildPermissionCard() {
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
        border:
            Border.all(color: AppTheme.primaryColor.withValues(alpha: 0.15)),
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
                  Icons.sim_card_rounded,
                  color: AppTheme.primaryColor,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '短信与卡信息授权',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      '开启短信和卡信息权限后，历史短信才能正确区分主卡、副卡，并将对应手机号写入绑定记录。',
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
            children: const [
              _MiniTag(icon: Icons.sim_card_outlined, label: '双卡归属识别'),
              _MiniTag(icon: Icons.filter_alt_outlined, label: '验证码筛选'),
              _MiniTag(icon: Icons.batch_prediction_outlined, label: '批量补录'),
            ],
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: () async {
              final hadCorePermissions =
                  await SmsReaderService.hasCorePermissions();
              final granted = await SmsReaderService.requestSmsPermission();
              if (!mounted) return;
              if (granted) {
                _loadSmsHistory();
                _startListening();
                _showSnackBar(
                  content: const Text('短信和卡信息权限已开启'),
                  backgroundColor: AppTheme.successColor,
                );
                if (!hadCorePermissions && await _shouldShowPermissionGuide()) {
                  await _markPermissionGuideShown();
                  if (!mounted) return;
                  await _showPermissionGuideDialog();
                }
              } else {
                _showSnackBar(
                  content: const Text('请到系统设置中开启短信和电话权限后重试'),
                );
              }
            },
            icon: const Icon(Icons.verified_user_outlined),
            label: const Text('开启自动识别'),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryOverview(List<_SimHistoryGroup> groups) {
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
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(
                child: Text(
                  '历史短信',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
              _CompactAction(
                icon: Icons.date_range_outlined,
                label: _dateRangeLabel,
                onTap: _pickDateRange,
              ),
              if (_startDate != null && _endDate != null) ...[
                const SizedBox(width: 8),
                _CompactIconAction(
                  icon: Icons.close,
                  onTap: _clearDateRange,
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _historyLimitDescription,
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '当前共有 ${_historySms.length} 条历史短信，识别到 ${groups.length} 张卡',
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _isLoadingHistory ? null : _loadSmsHistory,
              child: const Text('刷新历史短信'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupSwitcher(List<_SimHistoryGroup> groups) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 12.0;
        final itemWidth = groups.length <= 1
            ? constraints.maxWidth
            : (constraints.maxWidth - spacing) / 2;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: groups.map((group) {
            final selected = group.key == _selectedGroupKey;
            return SizedBox(
              width: itemWidth,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => _selectGroup(group.key),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: selected
                        ? AppTheme.primaryColor.withValues(alpha: 0.08)
                        : AppTheme.background,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color:
                          selected ? AppTheme.primaryColor : AppTheme.divider,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            selected
                                ? Icons.radio_button_checked
                                : Icons.radio_button_off,
                            size: 18,
                            color: selected
                                ? AppTheme.primaryColor
                                : AppTheme.textHint,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              group.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: selected
                                    ? AppTheme.primaryColor
                                    : AppTheme.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        group.phoneNumber ?? '未读取到手机号',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${group.messages.length} 条历史短信',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildGroupFilterPanel(_SimHistoryGroup group) {
    final filter = _filterForGroup(group.key);
    final filteredCount = _filteredMessagesForGroup(group).length;
    final visibleCount = _visibleCountForGroup(group);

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
          Row(
            children: [
              Text(
                '${group.label} 历史短信',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                '已显示 $visibleCount/$filteredCount',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildFilterCard(
                  title: '仅看验证码',
                  subtitle: '按规则筛选验证码短信',
                  selected: filter == _HistoryFilter.verificationOnly,
                  onTap: () => _changeGroupFilter(
                    group.key,
                    _HistoryFilter.verificationOnly,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildFilterCard(
                  title: '查看全量',
                  subtitle: '展示这张卡全部短信',
                  selected: filter == _HistoryFilter.all,
                  onTap: () => _changeGroupFilter(
                    group.key,
                    _HistoryFilter.all,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed:
                  _isBatchProcessing ? null : _batchIdentifySelectedGroup,
              icon: _isBatchProcessing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.batch_prediction_outlined),
              label: Text(
                _isBatchProcessing ? '批量识别中...' : '批量识别当前筛选短信',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterCard({
    required String title,
    required String subtitle,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.primaryColor.withValues(alpha: 0.08)
              : AppTheme.background,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? AppTheme.primaryColor : AppTheme.divider,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  size: 18,
                  color: selected ? AppTheme.primaryColor : AppTheme.textHint,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? AppTheme.primaryColor
                          : AppTheme.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              style:
                  const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHistorySliver(_SimHistoryGroup group) {
    final visibleMessages = _visibleMessagesForGroup(group);
    if (visibleMessages.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: _buildEmptyGroupHistory(group),
        ),
      );
    }

    final total = _filteredMessagesForGroup(group).length;
    final hasMore = visibleMessages.length < total;

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      sliver: SliverList.builder(
        itemCount: visibleMessages.length + (hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= visibleMessages.length) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Column(
                  children: [
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(height: 8),
                    Text(
                      '正在加载更多历史短信...',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }
          return _buildSmsCard(visibleMessages[index]);
        },
      ),
    );
  }

  Widget _buildSmsCard(SmsMessage sms) {
    final isVerification = _isVerificationSmsCached(sms);
    final meta = <String>[
      if ((sms.sender ?? '').trim().isNotEmpty) sms.sender!.trim(),
      if ((sms.phoneNumber ?? '').trim().isNotEmpty) sms.phoneNumber!.trim(),
      if (sms.receivedAt != null) _timeFormat.format(sms.receivedAt!),
    ];

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _processSmsSafe(sms, recordSource: 'history'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: isVerification
                      ? AppTheme.successColor.withValues(alpha: 0.12)
                      : AppTheme.background,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isVerification
                      ? Icons.mark_email_read_outlined
                      : Icons.sms_outlined,
                  color: isVerification
                      ? AppTheme.successColor
                      : AppTheme.textSecondary,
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
                            sms.content,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: isVerification
                                ? AppTheme.successColor.withValues(alpha: 0.10)
                                : AppTheme.warningColor.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            isVerification ? '验证码' : '普通短信',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: isVerification
                                  ? AppTheme.successColor
                                  : AppTheme.warningColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      meta.join('  ·  '),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              IconButton(
                onPressed: _isProcessing
                    ? null
                    : () => _processSmsSafe(sms, recordSource: 'history'),
                icon: const Icon(
                  Icons.add_circle_outline,
                  color: AppTheme.primaryColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyGroupHistory(_SimHistoryGroup group) {
    final filter = _filterForGroup(group.key);
    final message = filter == _HistoryFilter.verificationOnly
        ? '当前这张卡没有命中规则的验证码短信'
        : '当前这张卡没有历史短信';

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.inbox_outlined,
            size: 48,
            color: AppTheme.textHint.withValues(alpha: 0.7),
          ),
          const SizedBox(height: 12),
          Text(
            message,
            style: const TextStyle(color: AppTheme.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.inbox_outlined,
            size: 48,
            color: AppTheme.textHint.withValues(alpha: 0.7),
          ),
          const SizedBox(height: 12),
          const Text(
            '暂无历史短信记录',
            style: TextStyle(color: AppTheme.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildBackendStatusBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.blue.withValues(alpha: 0.08),
            Colors.cyan.withValues(alpha: 0.05),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.blue.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          const Icon(Icons.cloud_done_rounded, color: Colors.blue),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _isListening
                  ? '前台实时监听已开启，新短信会自动识别并同步显示主副卡归属。'
                  : '后台识别仍可工作，前台监听开启后会同步刷新历史短信与归属信息。',
              style:
                  const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildManualInputTab() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Row(
                    children: [
                      Icon(Icons.paste, color: AppTheme.primaryColor),
                      SizedBox(width: 8),
                      Text(
                        '粘贴短信',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 8),
                  Text(
                    '将短信内容粘贴到下方，系统会按当前规则判断是否属于绑定验证码。',
                    style:
                        TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _smsTextController,
            maxLines: 6,
            decoration: const InputDecoration(
              hintText: '例如：【京东】您的验证码为123456，请在10分钟内完成验证。',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _isProcessing ? null : _processManualInput,
            icon: _isProcessing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.auto_fix_high),
            label: Text(_isProcessing ? '识别中...' : '识别短信'),
          ),
        ],
      ),
    );
  }

  Widget _buildResultsTab() {
    if (_isLoadingRecognitionRecords) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_recognitionRecords.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inbox_outlined, size: 48, color: AppTheme.textHint),
            SizedBox(height: 12),
            Text('暂无识别结果', style: TextStyle(color: AppTheme.textHint)),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _recognitionRecords.length,
      itemBuilder: (context, index) {
        final item = _recognitionRecords[index];
        final result = item.result;
        final phone = (item.sms.phoneNumber ?? '').trim();

        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      result.isBindAction
                          ? Icons.check_circle
                          : Icons.cancel_outlined,
                      color: result.isBindAction
                          ? AppTheme.successColor
                          : AppTheme.textHint,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        result.isBindAction
                            ? '绑定平台：${result.platformName ?? "未知"}'
                            : '非绑定短信',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (result.confidence != null)
                      Text(
                        '${(result.confidence! * 100).toInt()}%',
                        style: TextStyle(
                          fontSize: 12,
                          color: (result.confidence ?? 0) >= 0.7
                              ? AppTheme.successColor
                              : AppTheme.warningColor,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _ResultTag(label: item.sms.simLabel),
                    if (phone.isNotEmpty) _ResultTag(label: phone),
                    if ((item.sms.sender ?? '').trim().isNotEmpty)
                      _ResultTag(label: item.sms.sender!.trim()),
                    _ResultTag(label: _sourceLabel(item.source)),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  item.sms.content,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12, color: AppTheme.textSecondary),
                ),
                if (result.reason != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    result.reason!,
                    style:
                        const TextStyle(fontSize: 11, color: AppTheme.textHint),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  _timeFormat.format(item.identifiedAt.toLocal()),
                  style:
                      const TextStyle(fontSize: 11, color: AppTheme.textHint),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildImportTab() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Row(
                    children: [
                      Icon(Icons.upload_file, color: AppTheme.primaryColor),
                      SizedBox(width: 8),
                      Text(
                        '批量导入',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 8),
                  Text(
                    '后续可以继续扩展截图 OCR 和文件导入，统一走同一套识别与绑定逻辑。',
                    style:
                        TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('OCR 截图导入功能开发中...')),
              );
            },
            icon: const Icon(Icons.camera_alt_outlined),
            label: const Text('上传短信截图'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('文件导入功能开发中...')),
              );
            },
            icon: const Icon(Icons.insert_drive_file_outlined),
            label: const Text('导入短信记录文件'),
          ),
        ],
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MiniTag({
    required this.icon,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppTheme.primaryColor),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _ResultTag extends StatelessWidget {
  final String label;

  const _ResultTag({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary),
      ),
    );
  }
}

class _PermissionGuideItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _PermissionGuideItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Ink(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.background,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppTheme.divider),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: AppTheme.primaryColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, size: 18, color: AppTheme.primaryColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: AppTheme.textHint,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _CompactAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: AppTheme.background,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppTheme.divider),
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
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactIconAction extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _CompactIconAction({
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: AppTheme.background,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppTheme.divider),
        ),
        child: Icon(icon, size: 16, color: AppTheme.textSecondary),
      ),
    );
  }
}

class _DatePresetChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _DatePresetChip({
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: AppTheme.primaryColor.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: AppTheme.primaryColor.withValues(alpha: 0.12),
          ),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AppTheme.primaryColor,
          ),
        ),
      ),
    );
  }
}

class _DateValueCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _DateValueCard({
    required this.label,
    required this.value,
    required this.icon,
    this.selected = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.primaryColor.withValues(alpha: 0.08)
              : const Color(0xFFF7F9FC),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected
                ? AppTheme.primaryColor.withValues(alpha: 0.20)
                : AppTheme.divider,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  icon,
                  size: 14,
                  color:
                      selected ? AppTheme.primaryColor : AppTheme.textSecondary,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: selected
                        ? AppTheme.primaryColor
                        : AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              value,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../models/sms_model.dart';
import '../../services/binding_service.dart';
import '../../services/engine/engine_factory.dart';
import '../../services/native_config_service.dart';
import '../../services/recognition_record_service.dart';
import '../../services/sms_reader_service.dart';

class MainScaffold extends StatefulWidget {
  final Widget child;

  const MainScaffold({super.key, required this.child});

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold> {
  StreamSubscription<SmsMessage>? _smsSubscription;
  final Set<String> _foregroundHandledHashes = <String>{};

  @override
  void initState() {
    super.initState();
    NativeConfigService.syncCurrentSettings();
    unawaited(_consumePendingSmsEvents());
    if (Platform.isAndroid) {
      _smsSubscription = SmsReaderService.startListening().listen(
        (sms) => _handleRealtimeSms(sms),
      );
    }
  }

  @override
  void dispose() {
    _smsSubscription?.cancel();
    super.dispose();
  }

  Future<void> _handleRealtimeSms(
    SmsMessage sms, {
    bool showSnack = true,
  }) async {
    final hash = sms.hash?.trim();
    if (hash != null &&
        hash.isNotEmpty &&
        !_foregroundHandledHashes.add(hash)) {
      return;
    }

    try {
      final engineMode = await NativeConfigService.getEngineModeValue();
      final engine = EngineFactory.create(EngineMode.regex);
      final result = await engine.identify(sms);

      await RecognitionRecordService.addRecord(
        sms: sms,
        result: result,
        source: 'foreground',
        engine: engineMode,
      );

      if (result.isBindAction && result.platformName != null) {
        await BindingService.processSms(sms, resultOverride: result);
        if (!mounted || !showSnack) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('实时识别到绑定短信：${result.platformName}'),
          ),
        );
      }
    } catch (_) {
      // 全局前台识别失败时不打断用户操作，后台 Worker 仍会兜底
    }
  }

  Future<void> _consumePendingSmsEvents() async {
    final events = await NativeConfigService.consumePendingSmsEvents();
    for (final event in events) {
      final sms = SmsMessage(
        content: event['body'] as String? ?? '',
        sender: event['sender'] as String?,
        receivedAt: event['date'] != null
            ? DateTime.fromMillisecondsSinceEpoch(
                (event['date'] as num).toInt(),
              )
            : DateTime.now(),
        hash: event['hash'] as String?,
        subscriptionId: (event['subscription_id'] as num?)?.toInt(),
        simSlot: (event['sim_slot'] as num?)?.toInt(),
        phoneNumber: event['phone_number'] as String?,
      );
      await _handleRealtimeSms(sms, showSnack: false);
    }
  }

  int _getCurrentIndex(BuildContext context) {
    final location = GoRouterState.of(context).uri.toString();
    if (location.startsWith('/sms')) return 1;
    if (location.startsWith('/add')) return 2;
    if (location.startsWith('/profile')) return 3;
    return 0;
  }

  void _onTapDestination(int index) {
    switch (index) {
      case 0:
        context.go('/home');
        break;
      case 1:
        context.go('/sms');
        break;
      case 2:
        context.go('/add');
        break;
      case 3:
        context.go('/profile');
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final index = _getCurrentIndex(context);

    return Scaffold(
      body: widget.child,
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: index,
        onTap: _onTapDestination,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            activeIcon: Icon(Icons.home_rounded),
            label: '首页',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.sms_outlined),
            activeIcon: Icon(Icons.sms_rounded),
            label: '短信',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.add_circle_outline_rounded),
            activeIcon: Icon(Icons.add_circle_rounded),
            label: '添加',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_outline_rounded),
            activeIcon: Icon(Icons.person_rounded),
            label: '我的',
          ),
        ],
      ),
    );
  }
}

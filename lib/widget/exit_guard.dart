import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:peacock/page/web/web_back.dart';
import 'package:peacock/utils/floating_tip.dart';

/// 连续两次返回（右滑 / 返回键）才退出应用。
///
/// 第一次拦截并提示「再滑一次退出」，[window] 内再返回一次才真正退出。
class ExitGuard extends StatefulWidget {
  const ExitGuard({
    super.key,
    required this.child,
    this.window = const Duration(seconds: 2),
  });

  final Widget child;
  final Duration window;

  @override
  State<ExitGuard> createState() => _ExitGuardState();
}

class _ExitGuardState extends State<ExitGuard> with WidgetsBindingObserver {
  DateTime? _lastBack;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 回到前台时清掉上一次的时间戳，保证"第一次一定是提示"
    if (state == AppLifecycleState.resumed) {
      _lastBack = null;
    }
  }

  Future<void> _exit() async {
    // 等返回手势的回调结束再结束 Activity，部分机型（含 Android 14 预测性返回）
    // 在手势进行中调用会被忽略
    await Future<void>.delayed(const Duration(milliseconds: 120));
    await SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;

        // 先让网页页处理：能后退就后退，退不了就切回主界面
        final handler = WebBackHandlerRegistry.handler;
        if (handler != null) {
          try {
            if (await handler()) return;
          } catch (_) {
            // 网页侧异常时继续走退出逻辑
          }
        }

        final now = DateTime.now();
        final last = _lastBack;
        if (last != null && now.difference(last) <= widget.window) {
          _lastBack = null;
          _exit();
          return;
        }

        _lastBack = now;
        floatingTip('再滑一次退出', level: FloatingTipLevel.warning);
      },
      child: widget.child,
    );
  }
}

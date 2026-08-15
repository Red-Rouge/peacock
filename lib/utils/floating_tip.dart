import 'package:flutter/material.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

enum FloatingTipLevel {
  info(backgroundColor: Colors.blue, textColor: Colors.white),
  success(backgroundColor: Colors.green, textColor: Colors.white),
  warning(backgroundColor: Colors.orange, textColor: Colors.white),
  error(backgroundColor: Colors.red, textColor: Colors.white);

  const FloatingTipLevel({
    required this.backgroundColor,
    required this.textColor,
  });

  final Color backgroundColor;
  final Color textColor;
}

/// 显示悬浮提示。
///
/// [level] 等级：info(蓝) / success(绿) / warning(橙) / error(红)。
/// 若显式传入 [backgroundColor] / [textColor]，则覆盖等级默认色。
void floatingTip(
  String message, {
  FloatingTipLevel level = FloatingTipLevel.info,
  Color? backgroundColor,
  Color? textColor,
  double duration = 1, // 默认1秒
}) {
  backgroundColor ??= level.backgroundColor;
  textColor ??= level.textColor;
  duration = duration.clamp(0.7, 1.7).toDouble();
  _floatingTip(
    message,
    backgroundColor: backgroundColor,
    textColor: textColor,
    duration: duration,
  );
}

void _floatingTip(
  String message, {
  required Color backgroundColor,
  required Color textColor,
  required double duration,
}) {
  final context = navigatorKey.currentContext;
  if (context == null) {
    debugPrint("警告: 无法显示悬浮消息，navigatorKey.currentContext 为空");
    return;
  }

  final overlay = Navigator.of(context, rootNavigator: true).overlay!;
  final overlayEntry = OverlayEntry(
    builder: (context) {
      // 使用MediaQuery直接获取屏幕高度
      final screenHeight = MediaQuery.of(context).size.height;

      return Stack(
        children: [
          // 占位Widget，用于触发布局重建
          Positioned.fill(child: Container()),

          // 悬浮消息组件
          Positioned(
            // 计算消息位置（考虑键盘高度）
            top:
                screenHeight * 6 / 7 - MediaQuery.of(context).viewInsets.bottom,
            left: 0,
            right: 0,
            child: Center(
              child: Material(
                color: Colors.transparent,
                child: _FloatingMessage(
                  message: message,
                  backgroundColor: backgroundColor,
                  textColor: textColor,
                  duration: duration,
                ),
              ),
            ),
          ),
        ],
      );
    },
  );

  overlay.insert(overlayEntry);
  Future.delayed(Duration(milliseconds: (duration * 1000).round()), () {
    overlayEntry.remove();
  });
}

class _FloatingMessage extends StatefulWidget {
  final String message;
  final Color backgroundColor;
  final Color textColor;
  final double duration;

  const _FloatingMessage({
    required this.message,
    required this.backgroundColor,
    required this.textColor,
    required this.duration,
  });

  @override
  _FloatingMessageState createState() => _FloatingMessageState();
}

class _FloatingMessageState extends State<_FloatingMessage> {
  double _opacity = 0.0;

  @override
  void initState() {
    super.initState();
    // 延迟显示，确保布局完成
    Future.delayed(
      const Duration(milliseconds: 100),
      () => setState(() => _opacity = 1.0),
    );
    // 延迟消失
    Future.delayed(
      Duration(milliseconds: (widget.duration * 1000).round() - 100),
      () => setState(() => _opacity = 0.0),
    );
  }

  @override
  Widget build(BuildContext context) {
    final maxWidth = MediaQuery.of(context).size.width * 3 / 4; // 最大宽度

    return AnimatedOpacity(
      opacity: _opacity,
      duration: const Duration(milliseconds: 200),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth), // 最大宽度限制
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
          decoration: BoxDecoration(
            color: widget.backgroundColor.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(8),
          ),
          child: IntrinsicWidth(
            child: Text(
              widget.message,
              style: TextStyle(color: widget.textColor, fontSize: 16),
              textAlign: TextAlign.left,
              maxLines: null,
              overflow: TextOverflow.visible,
              softWrap: true,
            ),
          ),
        ),
      ),
    );
  }
}

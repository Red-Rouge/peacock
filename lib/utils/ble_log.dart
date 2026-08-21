import 'package:flutter/foundation.dart';

/// 蓝牙统一日志：带时间戳 + 标签，方便过滤排查。
class BleLog {
  BleLog._();

  /// 输出一条蓝牙日志，如 `[12:03:45.678][蓝牙设备] 已连接: xxx`
  static void log(String tag, String msg) {
    final t = DateTime.now();
    final stamp = '${t.hour.toString().padLeft(2, '0')}:'
        '${t.minute.toString().padLeft(2, '0')}:'
        '${t.second.toString().padLeft(2, '0')}.'
        '${t.millisecond.toString().padLeft(3, '0')}';
    debugPrint('[$stamp][$tag] $msg');
  }
}

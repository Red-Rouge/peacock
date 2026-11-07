import 'dart:async';

import 'package:peacock/controller/ble/ble_exception.dart';
import 'package:peacock/utils/floating_tip.dart';

Future<bool> guardBle(
  Future<void> Function() action, {
  String? success,
  String? failurePrefix,
  FloatingTipLevel failureLevel = FloatingTipLevel.error,
}) async {
  try {
    await action();
    if (success != null) {
      floatingTip(success, level: FloatingTipLevel.success);
    }
    return true;
  } catch (e) {
    floatingTip(_compose(e, failurePrefix), level: failureLevel);
    return false;
  }
}

/// 需要返回值时用它：失败返回 null。
Future<T?> guardBleValue<T>(
  Future<T> Function() action, {
  String? success,
  String? failurePrefix,
  FloatingTipLevel failureLevel = FloatingTipLevel.error,
}) async {
  try {
    final value = await action();
    if (success != null) {
      floatingTip(success, level: FloatingTipLevel.success);
    }
    return value;
  } catch (e) {
    floatingTip(_compose(e, failurePrefix), level: failureLevel);
    return null;
  }
}

/// 把各种异常翻译成一句能看的话
String describeBleError(Object error) {
  if (error is BleException) return error.friendly;
  if (error is TimeoutException) return '操作超时，请靠近设备后重试';

  final text = error.toString().replaceFirst('Exception: ', '');
  final lower = text.toLowerCase();
  if (lower.contains('timed out') || lower.contains('timeout')) {
    return '设备无响应，请靠近后重试';
  }
  if (lower.contains('not connected') || lower.contains('disconnected')) {
    return '设备已断开';
  }
  if (lower.contains('bluetooth_scan') ||
      lower.contains('bluetooth_connect') ||
      lower.contains('permission')) {
    return '缺少蓝牙权限，请到系统设置开启「附近设备」';
  }
  return text;
}

String _compose(Object error, String? prefix) {
  final text = describeBleError(error);
  return prefix == null ? text : '$prefix：$text';
}

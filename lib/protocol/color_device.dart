import 'package:flutter/material.dart';
import 'package:peacock/protocol/ble_protocol.dart';

abstract class ColorDevice extends BleProtocol {
  ColorDevice(super.device);

  /// 应用颜色（默认作用于主灯）
  Future<void> applyColor(Color color);

  /// 置黑 / 关闭
  Future<void> clear();
}

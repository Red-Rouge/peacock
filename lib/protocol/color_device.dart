import 'package:flutter/material.dart';
import 'package:peacock/protocol/ble_protocol.dart';

/// 可设置颜色的设备能力（光剑等）。
///
/// 协议实现这个接口后，界面的「点成员发应援色」「一键置黑」才会对它生效；
/// 没实现该接口的设备（例如纯回显测试设备）会被自动跳过。
///
/// 继承 [BleProtocol] 是为了让 `protocol is ColorDevice` 能做类型收窄。
abstract class ColorDevice extends BleProtocol {
  ColorDevice(super.device);

  /// 应用颜色（默认作用于主灯）
  Future<void> applyColor(Color color);

  /// 置黑 / 关闭
  Future<void> clear();

  bool get acceptsSingleColor => true;
}

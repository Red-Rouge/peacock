import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:peacock/controller/ble/bluetooth_device.dart';

abstract class BleProtocol {
  BleProtocol(this.device);

  final DeviceController device;

  /// 协议标识，同时也是「用哪个设备界面」的键
  String get id;

  String get displayName;

  /// 连接后调用：发现服务、绑通道、必要时的握手。
  /// [services] 已经发现过就传进来，避免重复 discoverServices。
  Future<void> bootstrap({List<BluetoothService>? services});

  /// 设备主动上报的帧（由 `DeviceController.onFrame` 转发进来）
  void onFrame(List<int> frame) {}

  Widget? buildPanel(BuildContext context) => null;

  /// 无人等待的失败
  void Function(Object error)? onError;

  /// 断开/销毁
  void dispose() {}
}

typedef BleProtocolFactory = BleProtocol Function(DeviceController device);

/// 注册项：连上设备后用 [matches] 判断这台设备归不归我的协议管
class ProtocolEntry {
  const ProtocolEntry({
    required this.id,
    required this.name,
    required this.matches,
    required this.create,
    this.validateManual = true,
  });

  final String id;

  /// 给用户看的名字（手动指定设备类型时的选项）
  final String name;

  final bool Function(List<BluetoothService> services) matches;
  final BleProtocolFactory create;

  /// 手动指定时是否也要通过 [matches] 指纹校验。
  /// 通用测试类协议可以设为 false，任何设备都能手动挂上去。
  final bool validateManual;
}

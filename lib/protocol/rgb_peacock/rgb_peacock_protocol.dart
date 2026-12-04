import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:peacock/controller/ble/ble_exception.dart';
import 'package:peacock/protocol/ble_protocol.dart';
import 'package:peacock/protocol/color_device.dart';
import 'package:peacock/protocol/rgb_peacock/rgb_peacock_console.dart';
import 'package:peacock/protocol/rgb_peacock/rgb_peacock_frame.dart';
import 'package:peacock/protocol/rgb_peacock/rgb_peacock_panel.dart';
import 'package:peacock/utils/ble_log.dart';

/// RGB 孔雀：沿用旧 Ble_Devices 项目的 0x7B…0xBF 协议。
///
/// 通道：
/// ```
/// service  FFE0
/// write    FFE1   WRITE_NR（设备不支持带响应写入）
/// ```
/// 设备不回包，所有指令都是无响应写入。
class RgbPeacockProtocol extends BleProtocol implements ColorDevice {
  RgbPeacockProtocol(super.device);

  static const String protocolId = 'rgb_peacock_v1';

  static const String serviceUuid = 'ffe0';
  static const String writeUuid = 'ffe1';

  @override
  String get id => protocolId;

  @override
  String get displayName => 'RGB孔雀';

  @override
  Widget? buildPanel(BuildContext context) => RgbPeacockPanel(device: device);

  @override
  bool get acceptsSingleColor => true;

  RgbPeacockConsole get console =>
      RgbPeacockConsole.of(device.device.remoteId.str);

  // ---------------- 绑定 ----------------

  static bool matchesServices(List<BluetoothService> services) {
    for (final service in services) {
      if (!_is16(service.serviceUuid, serviceUuid)) continue;
      final writable = service.characteristics.any(
        (c) => c.properties.write || c.properties.writeWithoutResponse,
      );
      if (writable) return true;
    }
    return false;
  }

  @override
  Future<void> bootstrap({List<BluetoothService>? services}) async {
    final list = services ?? await device.device.discoverServices();

    final chars = <BluetoothCharacteristic>[];
    for (final service in list) {
      if (_is16(service.serviceUuid, serviceUuid)) {
        chars.addAll(service.characteristics);
      }
    }
    if (chars.isEmpty) {
      throw BleException(
        BleErrorCode.channelNotReady,
        '没有找到服务 $serviceUuid，现有: '
        '${list.map((s) => s.serviceUuid.str).join(' | ')}',
      );
    }

    _log('特征: ${_summary(chars)}');

    bool writable(BluetoothCharacteristic c) =>
        c.properties.write || c.properties.writeWithoutResponse;

    BluetoothCharacteristic? write;
    for (final c in chars) {
      if (_is16(c.characteristicUuid, writeUuid) && writable(c)) {
        write = c;
        break;
      }
    }
    write ??= chars.where(writable).firstOrNull;

    if (write == null) {
      throw BleException(
        BleErrorCode.channelNotReady,
        '未找到可写特征，现有: ${_summary(chars)}',
      );
    }

    // 设备只有 WRITE_NR，attachChannels 会自动归到「无响应写入」
    await device.attachChannels(write: write, remember: true);
    await console.ensureLoaded();
    _log('通道已绑定: 写=${write.characteristicUuid.str}');
  }

  static bool _is16(Guid guid, String shortUuid) =>
      guid.str128.toLowerCase().startsWith('0000$shortUuid');

  static String _summary(List<BluetoothCharacteristic> chars) =>
      chars.map((c) => '${c.characteristicUuid.str}(${_props(c)})').join(' | ');

  static String _props(BluetoothCharacteristic c) {
    final p = c.properties;
    return [
      if (p.read) 'r',
      if (p.write) 'w',
      if (p.writeWithoutResponse) 'wnr',
      if (p.notify) 'n',
      if (p.indicate) 'i',
    ].join(',');
  }

  // ---------------- 业务命令 ----------------

  Future<void> _send(Uint8List bytes) {
    _log('发送 ${RgbPeacockFrame.hex(bytes)}');
    return device.sendFast(bytes);
  }

  Future<void> turnOn() => _send(RgbPeacockFrame.turnOn());

  Future<void> turnOff() => _send(RgbPeacockFrame.turnOff());

  Future<void> setColor(Color color) => _send(RgbPeacockFrame.color(color));

  Future<void> setBrightness(int value) =>
      _send(RgbPeacockFrame.brightness(value));

  Future<void> setSpeed(int value) => _send(RgbPeacockFrame.speed(value));

  Future<void> setEffect(RgbPeacockEffect effect) =>
      _send(RgbPeacockFrame.effect(effect));

  Future<void> setDirection(bool forward) =>
      _send(RgbPeacockFrame.direction(forward));

  Future<void> setPixelCount(int count, RgbOrder order) =>
      _send(RgbPeacockFrame.pixelCount(count, order));

  Future<void> addCustomColor(int index, Color color) =>
      _send(RgbPeacockFrame.addCustomColor(index, color));

  Future<void> deleteCustomColor(int index) =>
      _send(RgbPeacockFrame.deleteCustomColor(index));

  /// 常亮：先设亮度，再发单色
  Future<void> applySingle(Color color, {required int brightness}) async {
    await setBrightness(brightness);
    await setColor(color);
  }

  /// 动效：渐变效果 + 自定义色表（设备端循环）
  ///
  /// [colors] 会写进自定义色库，index 从 0 开始；
  /// [pixelCount] 用于决定清理多少个旧颜色。
  Future<void> applyGradient(
    List<Color> colors, {
    required int brightness,
    required int speed,
    required int pixelCount,
    RgbPeacockEffect effect = RgbPeacockEffect.gradient,
  }) async {
    if (colors.isEmpty) return;

    await setEffect(effect);
    await setSpeed(speed);
    await setBrightness(brightness);

    final clearCount = pixelCount > colors.length ? pixelCount : colors.length;
    for (var i = 0; i < clearCount; i++) {
      await deleteCustomColor(i);
    }
    for (var i = 0; i < colors.length; i++) {
      await addCustomColor(i, colors[i]);
    }
  }

  // ---------------- ColorDevice ----------------

  @override
  Future<void> applyColor(Color color) => applySingle(
    color,
    brightness: console.deviceBrightness,
  );

  @override
  Future<void> clear() => setColor(Colors.black);

  static void _log(String msg) => BleLog.log('RGB孔雀', msg);
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:peacock/controller/ble/ble_exception.dart';
import 'package:peacock/protocol/ble_protocol.dart';
import 'package:peacock/protocol/color_device.dart';
import 'package:peacock/protocol/little_peacock/little_peacock_frame.dart';
import 'package:peacock/protocol/little_peacock/little_peacock_panel.dart';
import 'package:peacock/utils/ble_log.dart';

class LittlePeacockProtocol extends BleProtocol implements ColorDevice {
  LittlePeacockProtocol(super.device);

  static const String protocolId = 'little_peacock_v1';

  static const String serviceUuid = 'fff0';
  static const String writeUuid = 'fff2';
  static const String notifyUuid = 'fff1';

  @override
  String get id => protocolId;

  @override
  String get displayName => '小孔雀';

  @override
  Widget? buildPanel(BuildContext context) =>
      LittlePeacockPanel(device: device);

  @override
  bool get acceptsSingleColor => true;

  /// 设备应答帧
  final StreamController<List<int>> _responses =
      StreamController<List<int>>.broadcast();

  Stream<List<int>> get responses => _responses.stream;

  List<int>? _lastResponse;

  List<int>? get lastResponse => _lastResponse;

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

    BluetoothCharacteristic? find(
      String shortUuid,
      bool Function(BluetoothCharacteristic c) test,
    ) {
      for (final c in chars) {
        if (_is16(c.characteristicUuid, shortUuid) && test(c)) return c;
      }
      return null;
    }

    BluetoothCharacteristic? any(
      bool Function(BluetoothCharacteristic c) test,
    ) {
      for (final c in chars) {
        if (test(c)) return c;
      }
      return null;
    }

    bool writable(BluetoothCharacteristic c) =>
        c.properties.write || c.properties.writeWithoutResponse;
    bool notifyable(BluetoothCharacteristic c) =>
        c.properties.notify || c.properties.indicate;

    final write = find(writeUuid, writable) ?? any(writable);
    final notify = find(notifyUuid, notifyable) ?? any(notifyable);

    if (write == null) {
      throw BleException(
        BleErrorCode.channelNotReady,
        '未找到可写特征，现有: ${_summary(chars)}',
      );
    }
    if (notify == null) {
      throw BleException(
        BleErrorCode.channelNotReady,
        '未找到可通知特征，现有: ${_summary(chars)}',
      );
    }

    // 这台设备会按帧回复，按 55 AA + 长度分帧
    device.frameParser = LittlePeacockFrame.tryParse;

    await device.attachChannels(write: write, notify: notify, remember: true);
    _log(
      '通道已绑定: 写=${write.characteristicUuid.str} '
      '通知=${notify.characteristicUuid.str}',
    );
  }

  static bool _is16(Guid guid, String shortUuid) =>
      guid.str128.toLowerCase().startsWith('0000$shortUuid');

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

  static String _summary(List<BluetoothCharacteristic> chars) =>
      chars.map((c) => '${c.characteristicUuid.str}(${_props(c)})').join(' | ');

  // ---------------- 接收 ----------------

  @override
  void onFrame(List<int> frame) {
    if (!LittlePeacockFrame.isValid(frame)) {
      _log('丢弃非法帧: ${LittlePeacockFrame.hex(frame)}');
      return;
    }
    _lastResponse = frame;
    if (!_responses.isClosed) _responses.add(frame);

    final parsed = LittlePeacockFrame.parse(frame);
    if (parsed != null) {
      _log(
        '应答 cmd=0x${parsed.$1.toRadixString(16).padLeft(4, '0')} '
        'data=${LittlePeacockFrame.hex(parsed.$2)}',
      );
    }
  }

  // ---------------- 业务命令 ----------------

  /// 发一帧；[expectReply] 为 true 时等待设备应答帧
  Future<List<int>?> sendCommand(
    List<int> frame, {
    bool expectReply = false,
    int timeoutSeconds = 3,
  }) async {
    if (!expectReply) {
      await device.send(frame);
      return null;
    }
    return device.sendAndAwait(
      frame,
      timeoutSeconds: timeoutSeconds,
      acceptFrame: LittlePeacockFrame.isValid,
    );
  }

  /// 单色
  Future<void> setSingleColor(Color color) =>
      sendCommand(LittlePeacockFrame.singleColor(color));

  /// 亮度 0~100
  Future<void> setBrightness(int percent) =>
      sendCommand(LittlePeacockFrame.brightness(percent));

  /// 动态色
  Future<void> setDynamicColor(
    List<Color> colors, {
    int onTimeMs = 1000,
    int offTimeMs = 1000,
  }) {
    if (colors.isEmpty) {
      throw const BleException(BleErrorCode.emptyPayload, '颜色列表为空');
    }
    return sendCommand(
      LittlePeacockFrame.dynamicColor(
        colors,
        onTimeMs: onTimeMs,
        offTimeMs: offTimeMs,
      ),
    );
  }

  Future<void> powerOff() => sendCommand(LittlePeacockFrame.powerOff());

  /// 纵向色块（7 色一组，不足补黑）
  Future<void> setVerticalColors(
    List<Color> colors, {
    int onTimeMs = 1000,
    int offTimeMs = 1000,
  }) {
    if (colors.isEmpty) {
      throw const BleException(BleErrorCode.emptyPayload, '颜色列表为空');
    }
    return sendCommand(
      LittlePeacockFrame.verticalColor(
        colors,
        onTimeMs: onTimeMs,
        offTimeMs: offTimeMs,
      ),
    );
  }

  /// 多帧纵向色块（用于纵向动画）
  Future<void> setVerticalFrames(
    List<List<Color>> frames, {
    int onTimeMs = 1000,
    int offTimeMs = 1000,
  }) {
    if (frames.isEmpty) {
      throw const BleException(BleErrorCode.emptyPayload, '帧列表为空');
    }
    return sendCommand(
      LittlePeacockFrame.verticalFrames(
        frames,
        onTimeMs: onTimeMs,
        offTimeMs: offTimeMs,
      ),
    );
  }

  /// 横向色块（12 色一组，不足补黑）
  Future<void> setHorizontalColors(
    List<Color> colors, {
    int onTimeMs = 1000,
    int offTimeMs = 1000,
  }) {
    if (colors.isEmpty) {
      throw const BleException(BleErrorCode.emptyPayload, '颜色列表为空');
    }
    return sendCommand(
      LittlePeacockFrame.horizontalColor(
        colors,
        onTimeMs: onTimeMs,
        offTimeMs: offTimeMs,
      ),
    );
  }

  /// 保存当前光效到第 index 档（0~8）
  Future<void> saveEffect(int index) =>
      sendCommand(LittlePeacockFrame.saveEffect(index));

  Future<List<int>?> queryBattery() => sendCommand(
    LittlePeacockFrame.query(LittlePeacockFrame.queryBattery),
    expectReply: true,
  );

  Future<int?> readBatteryMillivolts() async {
    final frame = await queryBattery();
    if (frame == null) return null;
    final parsed = LittlePeacockFrame.parse(frame);
    if (parsed == null) return null;

    final (status, data) = parsed;
    if (status != 0) {
      _log('电量查询失败 status=0x${status.toRadixString(16)}');
      return null;
    }
    if (data.length < 2) return null;

    final mv = (data[1] << 8) | data[0];
    if (mv == 0xFFFF) return null;
    return mv;
  }

  Future<List<int>?> queryChargeStatus() => sendCommand(
    LittlePeacockFrame.query(LittlePeacockFrame.queryCharge),
    expectReply: true,
  );

  Future<int?> readChargeStatus() async {
    final frame = await queryChargeStatus();
    if (frame == null) return null;
    final parsed = LittlePeacockFrame.parse(frame);
    if (parsed == null || parsed.$1 != 0 || parsed.$2.isEmpty) return null;
    return parsed.$2[0];
  }

  Future<List<int>?> querySystemStatus() => sendCommand(
    LittlePeacockFrame.query(LittlePeacockFrame.queryStatus),
    expectReply: true,
  );

  // ---------------- ColorDevice ----------------

  @override
  Future<void> applyColor(Color color) => setSingleColor(color);

  /// 置黑（单色模式下发黑色）
  @override
  Future<void> clear() => setSingleColor(Colors.black);

  @override
  void dispose() {
    if (!_responses.isClosed) _responses.close();
    super.dispose();
  }

  static void _log(String msg) => BleLog.log('小孔雀', msg);
}

import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:peacock/controller/ble/ble_exception.dart';
import 'package:peacock/protocol/ble_protocol.dart';
import 'package:peacock/protocol/esp32_echo/esp32_echo_frame.dart';
import 'package:peacock/utils/ble_log.dart';

class Esp32EchoProtocol extends BleProtocol {
  Esp32EchoProtocol(super.device);

  static const String protocolId = 'esp32_echo_v1';

  static const String deviceName = 'ESP32S3_BLE';
  static const String serviceUuid = 'fff0';
  static const String readUuid = 'fff1';
  static const String writeUuid = 'fff2';
  static const String notifyUuid = 'fff3';

  @override
  String get id => protocolId;

  @override
  String get displayName => 'ESP32 测试设备';

  /// 主动上报（其实就是回显）的帧
  final StreamController<List<int>> _received =
      StreamController<List<int>>.broadcast();

  Stream<List<int>> get received => _received.stream;

  List<int> _lastFrame = const <int>[];

  List<int> get lastFrame => _lastFrame;

  BluetoothCharacteristic? _readChar;

  // ---------------- 绑定 ----------------

  /// 指纹：0xFFF0 服务 + 至少一个可写特征。
  /// 不强制要求独立通知特征 —— 有的固件写和通知是同一个特征。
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

    // 先在 0xFFF0 服务里找，找不到再全量找（有些固件把特征放在别的服务下）
    final scoped = <BluetoothCharacteristic>[];
    for (final service in list) {
      if (_is16(service.serviceUuid, serviceUuid)) {
        scoped.addAll(service.characteristics);
      }
    }
    final chars = scoped.isNotEmpty
        ? scoped
        : list.expand((s) => s.characteristics).toList();

    _log(
      '特征: ${chars.map((c) => '${c.characteristicUuid.str}(${_props(c)})').join(' | ')}',
    );

    BluetoothCharacteristic? find(
      String shortUuid,
      bool Function(BluetoothCharacteristic c) test,
    ) {
      for (final c in chars) {
        if (_is16(c.characteristicUuid, shortUuid) && test(c)) return c;
      }
      return null;
    }

    BluetoothCharacteristic? any(bool Function(BluetoothCharacteristic c) test) {
      for (final c in chars) {
        if (test(c)) return c;
      }
      return null;
    }

    bool writable(BluetoothCharacteristic c) =>
        c.properties.write || c.properties.writeWithoutResponse;
    bool notifyable(BluetoothCharacteristic c) =>
        c.properties.notify || c.properties.indicate;

    _readChar =
        find(readUuid, (c) => c.properties.read) ?? any((c) => c.properties.read);

    // 有的固件写和通知是同一个特征（比如 0xFFF2 同时支持 WRITE+NOTIFY）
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

    await device.attachChannels(write: write, notify: notify, remember: true);
    _log(
      '通道已绑定: 写=${write.characteristicUuid.str} 通知=${notify.characteristicUuid.str}',
    );
  }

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

  static String _summary(List<BluetoothCharacteristic> chars) => chars
      .map((c) => '${c.characteristicUuid.str}(${_props(c)})')
      .join(' | ');

  /// 16 位 UUID 比较：FBP 的 str128 会补成 0000xxxx-0000-1000-…
  static bool _is16(Guid guid, String shortUuid) {
    final s = guid.str128.toLowerCase();
    return s.startsWith('0000$shortUuid') || s == shortUuid;
  }

  // ---------------- 接收 ----------------

  @override
  void onFrame(List<int> frame) {
    _lastFrame = frame;
    if (!_received.isClosed) _received.add(frame);
    _log('收到 ${frame.length} 字节: ${Esp32EchoFrame.toHex(frame)}');
  }

  // ---------------- 发送 ----------------

  /// 有响应写入（设备会回显，需要等）
  Future<List<int>> echo(List<int> bytes, {int timeoutSeconds = 3}) {
    if (bytes.isEmpty) {
      throw const BleException(BleErrorCode.emptyPayload, '发送内容为空');
    }
    return device.sendAndAwait(bytes, timeoutSeconds: timeoutSeconds);
  }

  Future<List<int>> echoText(String text, {int timeoutSeconds = 3}) =>
      echo(Esp32EchoFrame.encodeText(text), timeoutSeconds: timeoutSeconds);

  /// 无响应写入（高频/压测用）
  Future<void> send(List<int> bytes) => device.sendFast(bytes);

  Future<void> sendText(String text) =>
      device.sendFast(Esp32EchoFrame.encodeText(text));

  /// 读 0xFFF1（设备保存的最近一次数据）
  Future<List<int>> readLast() async {
    final read = _readChar;
    if (read == null) {
      throw const BleException(BleErrorCode.channelNotReady, '未找到读特征(0xFFF1)');
    }
    return read.read();
  }

  @override
  void dispose() {
    if (!_received.isClosed) _received.close();
    super.dispose();
  }

  static void _log(String msg) => BleLog.log('ESP32测试协议', msg);
}

import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:peacock/controller/ble/ble_exception.dart';
import 'package:peacock/protocol/ble_protocol.dart';
import 'package:peacock/protocol/esp32_echo/esp32_echo_frame.dart';
import 'package:peacock/utils/ble_log.dart';

/// ESP32 BLE 透传 / 回显设备（`E:\Code\ESP32\ESP32S3\project_02 - BLE`）。
///
/// 通道（16 位自定义 UUID，避开通用 0xFFF0 家族，也不靠设备名识别）：
/// ```
/// service  A5A0
/// write    A5A1   WRITE / WRITE_NR
/// notify   A5A2   STAT 回复与回显都从这里来
/// ```
///
/// 行为：往 write 写什么，就从 notify 收到一模一样的内容；
/// 写入 `STAT`（4 字节）时设备回一行统计文本而不是回显。
class Esp32EchoProtocol extends BleProtocol {
  Esp32EchoProtocol(super.device);

  static const String protocolId = 'esp32_echo_v1';

  /// 16 位 UUID 的短写；比较时统一补成 128 位形态
  static const String serviceUuid = 'a5a0';
  static const String writeUuid = 'a5a1';
  static const String notifyUuid = 'a5a2';

  @override
  String get id => protocolId;

  @override
  String get displayName => 'ESP32 回显设备';

  /// 主动上报（回显 / STAT 回复）的帧
  final StreamController<List<int>> _received =
      StreamController<List<int>>.broadcast();

  Stream<List<int>> get received => _received.stream;

  List<int> _lastFrame = const <int>[];

  List<int> get lastFrame => _lastFrame;

  /// 发现的服务表，留给测试界面手动选择特征值用
  List<BluetoothService> _services = const <BluetoothService>[];

  List<BluetoothService> get services => _services;

  // ---------------- 绑定 ----------------

  /// 指纹：只认服务 UUID，不依赖设备名
  static bool matchesServices(List<BluetoothService> services) =>
      services.any((s) => _is16(s.serviceUuid, serviceUuid));

  @override
  Future<void> bootstrap({List<BluetoothService>? services}) async {
    final list = services ?? await device.device.discoverServices();
    _services = list;

    for (final service in list) {
      _log('服务 ${service.serviceUuid.str}: ${_summary(service.characteristics)}');
    }
    _log('跳过特征值绑定（在测试界面手动选择）');
  }

  /// 16 位 UUID 比较：FBP 的 str128 会补成 0000xxxx-0000-1000-…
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

  /// 查询设备统计（设备回 `STAT rx=… pkts=… drop=… mtu=…`）
  Future<List<int>> queryStat({int timeoutSeconds = 3}) =>
      echo(Esp32EchoFrame.encodeText('STAT'), timeoutSeconds: timeoutSeconds);

  @override
  void dispose() {
    if (!_received.isClosed) _received.close();
    super.dispose();
  }

  static void _log(String msg) => BleLog.log('ESP32测试协议', msg);
}

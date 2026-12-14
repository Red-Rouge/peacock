import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:get/get.dart';
import 'package:peacock/controller/ble/bluetooth_device.dart';
import 'package:peacock/controller/ble/bluetooth_scan.dart';
import 'package:peacock/protocol/ble_protocol.dart';
import 'package:peacock/protocol/color_device.dart';
import 'package:peacock/protocol/protocol_binding_store.dart';
import 'package:peacock/protocol/protocol_registry.dart';
import 'package:peacock/utils/ble_log.dart';

/// 批量操作结果（例如「所有设备置黑」）
class DeviceCommandResult {
  const DeviceCommandResult({
    required this.available,
    required this.succeeded,
    required this.failed,
  });

  /// 具备该能力的设备数
  final int available;

  final int succeeded;

  /// 失败原因（`设备名: 错误`）
  final List<String> failed;

  bool get allOk => available > 0 && failed.isEmpty;
}

enum ProtocolStatus {
  /// 还没识别（未连接）
  idle,

  /// 正在发现服务 / 识别
  identifying,

  /// 已识别并绑好通道
  bound,

  /// 没有匹配的协议
  unknown,

  /// 手动指定的协议和这台设备的特征不符
  mismatch,

  /// 识别过程中出错（发现服务失败、绑通道失败…）
  failed,
}

class ProtocolState {
  const ProtocolState({
    this.status = ProtocolStatus.idle,
    this.protocolId,
    this.name,
    this.manual = false,
    this.message,
  });

  final ProtocolStatus status;
  final String? protocolId;
  final String? name;
  final bool manual;
  final String? message;

  bool get isBound => status == ProtocolStatus.bound;

  bool get isError =>
      status == ProtocolStatus.mismatch || status == ProtocolStatus.failed;
}

/// 协议运行时：盯着已连接的设备，连接成功就自动识别 + 绑通道。
///
/// - 自动识别：连上后 `discoverServices()` → 指纹匹配 → `bootstrap()`
/// - 手动指定：**先校验特征，通过才保存**，不通过直接返回错误文案
/// - 结果通过 [states] 暴露给界面（RxMap，按 remoteId 索引）
class ProtocolRuntime extends GetxController {
  static ProtocolRuntime get to => Get.find<ProtocolRuntime>();

  final RxMap<String, ProtocolState> states = <String, ProtocolState>{}.obs;

  final RxString currentDeviceId = RxString('');

  void setCurrentDevice(DeviceController? device) {
    final id = device?.device.remoteId.str ?? '';
    if (currentDeviceId.value != id) currentDeviceId.value = id;
  }

  DeviceController? get currentDevice {
    final id = currentDeviceId.value;
    if (id.isEmpty) return null;
    for (final device in _blue.devices) {
      if (device.device.remoteId.str == id) return device;
    }
    return null;
  }

  /// 当前设备的协议实例（未识别时为 null）
  BleProtocol? get currentProtocol {
    final device = currentDevice;
    return device == null ? null : protocolOf(device);
  }

  final BlueController _blue = Get.find<BlueController>();
  final Map<String, BleProtocol> _protocols = <String, BleProtocol>{};

  final Map<String, DeviceController> _attached = <String, DeviceController>{};
  final Map<String, Future<void>> _inflight = <String, Future<void>>{};
  final Map<String, Timer> _retryTimers = <String, Timer>{};
  final Map<String, Timer> _rssiTimers = <String, Timer>{};
  final Map<String, int> _retryCounts = <String, int>{};

  @override
  void onInit() {
    super.onInit();
    // 扫描出来的设备一出现就挂上（连上时自动识别）
    final devices = _blue.devices;
    for (final device in devices) {
      attach(device);
    }
    ever<List<DeviceController>>(devices, (list) {
      for (final device in list) {
        attach(device);
      }
    });
  }

  @override
  void onClose() {
    for (final timer in _retryTimers.values) {
      timer.cancel();
    }
    _retryTimers.clear();
    for (final timer in _rssiTimers.values) {
      timer.cancel();
    }
    _rssiTimers.clear();
    for (final protocol in _protocols.values) {
      protocol.dispose();
    }
    _protocols.clear();
    super.onClose();
  }

  /// 挂上设备：每次连接成功都会重新识别（重连后通道句柄会变）
  void attach(DeviceController device) {
    final id = device.device.remoteId.str;
    if (!identical(_attached[id], device)) {
      _attached[id] = device;
      device.onConnected = () async {
        // 每次（重）连都重置重试计数，并稍等一下再发现服务
        _retryCounts.remove(id);
        await Future<void>.delayed(const Duration(milliseconds: 150));
        await identify(device);
        _startRssiPolling(device);
      };
      _log('挂接设备: ${device.deviceName}');
    }
    if (device.isConnected) {
      unawaited(identify(device));
      _startRssiPolling(device);
    }
  }

  void _startRssiPolling(DeviceController device) {
    final id = device.device.remoteId.str;
    _rssiTimers[id]?.cancel();

    Future<void> read() async {
      if (!device.isConnected) return;
      try {
        device.rssi.value = await device.device.readRssi();
      } catch (e) {
        _log('读取信号失败: $e');
      }
    }

    unawaited(read());
    _rssiTimers[id] = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!device.isConnected) {
        _rssiTimers.remove(id)?.cancel();
        return;
      }
      unawaited(read());
    });
  }

  BleProtocol? protocolOf(DeviceController device) =>
      _protocols[device.device.remoteId.str];

  ProtocolState stateOf(DeviceController device) =>
      states[device.device.remoteId.str] ?? const ProtocolState();

  // ---------------- 颜色指令 ----------------

  final RxBool broadcastColor = false.obs;

  final StreamController<Color> _colorSent =
      StreamController<Color>.broadcast();

  /// 每次成功发色（点头像 / 网页 cue）推送一次
  Stream<Color> get colorSent => _colorSent.stream;

  void setBroadcastColor(bool value) {
    if (broadcastColor.value == value) return;
    broadcastColor.value = value;
    _log(value ? '已切换为：所有设备同步' : '已切换为：只控制当前设备');
  }

  /// 按当前模式发色：单设备 → [applyColorToCurrent]，同步 → [applyColorToAll]
  Future<String?> applyColorByMode(Color color) async {
    final error = broadcastColor.value
        ? await applyColorToAll(color)
        : await applyColorToCurrent(color);
    if (error == null) _colorSent.add(color);
    return error;
  }

  /// 把颜色发给「当前控制设备」。
  ///
  /// 返回 null 表示已发出（或该设备当前不接受单色，静默跳过）；
  /// 返回字符串是给用户看的原因。
  Future<String?> applyColorToCurrent(Color color) async {
    final device = currentDevice;
    if (device == null || !device.isConnected) {
      return '没有已连接的设备';
    }

    final state = stateOf(device);
    if (!state.isBound) {
      return '当前设备还没识别出类型，先连接或手动指定';
    }

    final protocol = protocolOf(device);
    if (protocol is! ColorDevice) {
      return '「${state.name ?? device.deviceName}」不支持设置颜色';
    }
    if (!protocol.acceptsSingleColor) {
      return null;
    }

    try {
      await protocol.applyColor(color);
      _log(
        '已发送颜色 ${color.toARGB32().toRadixString(16)} → ${device.deviceName}',
      );
      return null;
    } catch (e) {
      _log('发送颜色失败: $e');
      return '发送失败：$e';
    }
  }

  /// 把颜色发给所有支持颜色的设备；返回给界面看的结果摘要。
  /// 每台设备各自判断是否接受单色（光剑多色模式下会被跳过，其它设备照常）。
  Future<String?> applyColorToAll(Color color) async {
    var available = 0;
    var succeeded = 0;
    final failed = <String>[];

    for (final device in _blue.connectedDevices) {
      final protocol = protocolOf(device);
      if (protocol is! ColorDevice) continue;
      if (!protocol.acceptsSingleColor) continue;
      available++;
      try {
        await protocol.applyColor(color);
        succeeded++;
      } catch (e) {
        failed.add('${device.deviceName}: $e');
        _log('同步发色失败 ${device.deviceName}: $e');
      }
    }

    _log('同步发色: $succeeded/$available 成功');
    if (available == 0) return '没有可控颜色的设备';
    if (failed.isNotEmpty) {
      return '同步 $succeeded/$available 台：${failed.first}';
    }
    return null;
  }

  /// 所有设备置黑
  Future<DeviceCommandResult> clearAllDevices() async {
    var available = 0;
    var succeeded = 0;
    final failed = <String>[];

    for (final device in _blue.connectedDevices) {
      final protocol = protocolOf(device);
      if (protocol is! ColorDevice) continue;
      available++;
      try {
        await protocol.clear();
        succeeded++;
      } catch (e) {
        failed.add('${device.deviceName}: $e');
        _log('置黑失败 ${device.deviceName}: $e');
      }
    }

    _log('置黑: $succeeded/$available 成功，失败 ${failed.length}');
    return DeviceCommandResult(
      available: available,
      succeeded: succeeded,
      failed: failed,
    );
  }

  /// 识别这台设备（发现服务 → 手动/指纹 → 绑通道）
  Future<void> identify(
    DeviceController device, {
    List<BluetoothService>? services,
    bool force = false,
  }) {
    final id = device.device.remoteId.str;
    if (!force) {
      final running = _inflight[id];
      if (running != null) return running;
    }
    late final Future<void> future;
    future = _identify(device, services).whenComplete(() {
      if (identical(_inflight[id], future)) _inflight.remove(id);
    });
    _inflight[id] = future;
    return future;
  }

  /// 刚连上时 ESP32 偶尔会 discoverServices 失败，重试几次
  Future<List<BluetoothService>> _discover(DeviceController device) async {
    Object? last;
    for (var i = 0; i < 3; i++) {
      try {
        final list = await device.device.discoverServices();
        _log('服务表: ${list.map((s) => s.serviceUuid.str128).join(' | ')}');
        return list;
      } catch (e) {
        last = e;
        _log('discoverServices 第 ${i + 1} 次失败: $e');
        if (!device.isConnected) break;
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
    }
    throw last ?? Exception('discoverServices 失败');
  }

  Future<void> _identify(
    DeviceController device,
    List<BluetoothService>? services,
  ) async {
    final id = device.device.remoteId.str;
    try {
      await _identifyInner(device, services);
    } catch (e) {
      _log('识别异常: $e');
      states[id] = ProtocolState(
        status: ProtocolStatus.failed,
        manual: ProtocolBindingStore.instance.protocolIdOf(id) != null,
        message: '$e',
      );
    }

    // 临时性失败（GATT 没就绪等）自动重试，最多 3 次，避免死循环
    if (states[id]?.status == ProtocolStatus.failed) {
      _scheduleRetry(device);
    } else {
      _retryCounts.remove(id);
    }
  }

  void _scheduleRetry(DeviceController device) {
    final id = device.device.remoteId.str;
    final count = _retryCounts[id] ?? 0;
    if (count >= 3) {
      _log('重试次数已达上限，停止重试: ${device.deviceName}');
      return;
    }
    _retryCounts[id] = count + 1;
    _retryTimers[id]?.cancel();
    _retryTimers[id] = Timer(const Duration(milliseconds: 1500), () {
      _retryTimers.remove(id);
      if (device.isConnected) {
        _log('重试识别(${count + 1}/3): ${device.deviceName}');
        unawaited(identify(device, force: true));
      }
    });
  }

  Future<void> _identifyInner(
    DeviceController device,
    List<BluetoothService>? services,
  ) async {
    final id = device.device.remoteId.str;

    // 没连上就别去发现服务，否则只会拿到一条假失败
    if (!device.isConnected) {
      states[id] = const ProtocolState();
      return;
    }

    await ProtocolBindingStore.instance.ensureLoaded();
    final manualId = ProtocolBindingStore.instance.protocolIdOf(id);

    states[id] = ProtocolState(
      status: ProtocolStatus.identifying,
      protocolId: manualId,
      manual: manualId != null,
    );

    // 1. 发现服务
    List<BluetoothService> list;
    try {
      list = services ?? await _discover(device);
      if (services != null) {
        _log('服务表(复用): ${list.map((s) => s.serviceUuid.str128).join(' | ')}');
      }
    } catch (e) {
      _log('发现服务失败: $e');
      states[id] = ProtocolState(
        status: ProtocolStatus.failed,
        protocolId: manualId,
        manual: manualId != null,
        message: '读取服务列表失败：$e',
      );
      return;
    }

    // 2. 选手动指定，否则按指纹
    final entry = manualId != null
        ? ProtocolRegistry.entryById(manualId)
        : ProtocolRegistry.matchByFingerprint(list);

    if (entry == null) {
      _detachProtocol(device);
      states[id] = ProtocolState(
        status: manualId != null
            ? ProtocolStatus.mismatch
            : ProtocolStatus.unknown,
        protocolId: manualId,
        manual: manualId != null,
        message: manualId != null ? '指定的协议已不存在' : '没有匹配的设备协议',
      );
      return;
    }

    // 3. 手动指定的，默认必须和真实特征对得上（通用测试协议可跳过）
    if (manualId != null && entry.validateManual && !entry.matches(list)) {
      _detachProtocol(device);
      states[id] = ProtocolState(
        status: ProtocolStatus.mismatch,
        protocolId: entry.id,
        name: entry.name,
        manual: true,
        message: '这台设备没有「${entry.name}」的特征',
      );
      return;
    }

    // 4. 绑通道
    _detachProtocol(device);
    final protocol = entry.create(device);
    device.onFrame = protocol.onFrame;
    try {
      await protocol.bootstrap(services: list);
    } catch (e) {
      protocol.dispose();
      device.onFrame = null;
      _log('绑通道失败: $e');
      states[id] = ProtocolState(
        status: ProtocolStatus.failed,
        protocolId: entry.id,
        name: entry.name,
        manual: manualId != null,
        message: '$e',
      );
      return;
    }

    _protocols[id] = protocol;
    states[id] = ProtocolState(
      status: ProtocolStatus.bound,
      protocolId: entry.id,
      name: entry.name,
      manual: manualId != null,
    );
    _log('识别为 ${entry.name}（${manualId != null ? '手动' : '自动'}）');
  }

  /// 用户手动指定设备类型。
  ///
  /// 返回 null 表示成功；返回字符串就是失败原因（界面直接提示）。
  /// [protocolId] 传空串表示恢复自动识别。
  Future<String?> assignProtocol(
    DeviceController device,
    String protocolId,
  ) async {
    final id = device.device.remoteId.str;

    if (protocolId.isEmpty) {
      await ProtocolBindingStore.instance.unbind(id);
      if (device.isConnected) {
        await identify(device, force: true);
      } else {
        states[id] = const ProtocolState();
      }
      return null;
    }

    final entry = ProtocolRegistry.entryById(protocolId);
    if (entry == null) return '未知协议：$protocolId';
    if (!device.isConnected) return '设备未连接，先连上再指定';

    // 关键：先校验这台设备到底有没有该协议的特征
    List<BluetoothService> list;
    try {
      list = await _discover(device);
    } catch (e) {
      return '读取服务列表失败：$e';
    }
    if (entry.validateManual && !entry.matches(list)) {
      return '指定失败：这台设备没有「${entry.name}」的特征(服务 UUID 不匹配)';
    }

    await ProtocolBindingStore.instance.bind(id, protocolId);
    await identify(device, services: list, force: true);

    // 类型校验通过不代表通道能绑上，把结果也报回去，别假报成功
    final state = states[id];
    if (state == null || state.status != ProtocolStatus.bound) {
      return '类型已保存，但绑定通道失败：${state?.message ?? '未知原因'}';
    }
    return null;
  }

  void _detachProtocol(DeviceController device) {
    final id = device.device.remoteId.str;
    final old = _protocols.remove(id);
    old?.dispose();
    device.onFrame = null;
  }

  static void _log(String msg) => BleLog.log('协议运行时', msg);
}

import 'dart:async';
import 'dart:math';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:get/get.dart';
import 'package:peacock/controller/ble/write_engine.dart';
import 'package:peacock/utils/ble_log.dart';
import 'package:peacock/utils/hex_tools.dart';

/// 单个蓝牙设备的控制器。
///
/// 蓝牙层职责：连接 / MTU / 收发 / 自动重连。
/// 服务与通道查找由协议层负责（找到后经 [attachChannels] 注入）。
class DeviceController extends GetxController {
  DeviceController({required this.device, int rssiValue = -100}) {
    rssi.value = rssiValue;
    rssiCache = rssiValue;
  }

  final BluetoothDevice device;

  final Rx<BluetoothConnectionState> connectionState =
      BluetoothConnectionState.disconnected.obs;
  final RxBool isConnecting = false.obs;
  final RxBool isDisconnecting = false.obs;
  final RxInt rssi = RxInt(-100);

  /// RSSI 缓存：扫描高频写入，定时 [flushRssi] 才通知 UI，避免每帧重建
  int rssiCache = -100;

  /// 协商后的 MTU（通过 device.mtu 流保持准确）
  final RxInt mtu = RxInt(23);

  /// 累计发送/接收字节数（每次连接成功后清零）
  final RxInt sentBytes = RxInt(0);
  final RxInt receivedBytes = RxInt(0);

  /// 最近一次发送/接收的数据（十六进制）
  final RxString lastSentHex = ''.obs;
  final RxString lastReceivedHex = ''.obs;

  /// 接收日志（带时间戳，批量刷新，有上限）
  final RxList<String> receivedLog = <String>[].obs;

  final RxString message = ''.obs;

  // —— 自动重连 ——
  /// 是否允许自动重连（意外断开后）
  final RxBool autoReconnect = true.obs;

  /// 最大重连尝试次数
  final RxInt maxReconnectAttempts = RxInt(5);

  /// 当前已尝试的重连次数（成功后清零）
  final RxInt reconnectAttempts = RxInt(0);

  /// 是否正处于「等待重连」状态
  final RxBool reconnecting = false.obs;

  /// 每次连接成功后的回调：未来协议层用它重新发现服务并注入通道。
  /// 协议层把「discoverServices + attachChannels」挂到这里即可，
  /// 初次连接和自动重连成功后都会自动执行；回调抛出异常会记录日志。
  Future<void> Function()? onConnected;

  /// 连接代次：connect()/disconnect() 都递增，用于识别「在途连接被手动取消」
  int _connectGeneration = 0;

  Timer? _reconnectTimer;
  bool _reconnectTimerPending = false;
  bool _isManualDisconnect = false;

  BluetoothCharacteristic? _notifyChar;

  StreamSubscription<BluetoothConnectionState>? _connSub;
  StreamSubscription<int>? _mtuSub;
  StreamSubscription<List<int>>? _notifySub;

  /// 是否曾经连接成功（用于区分「从未连接过」和「连接过又断开」）
  bool _wasConnected = false;

  bool get wasConnected => _wasConnected;

  /// 串行写入引擎
  late final WriteEngine _engine = WriteEngine(mtuGetter: () => mtu.value);

  static const int _maxLogSize = 100;
  static const int _logFlushIntervalMs = 300;
  static const int _logBatchSize = 20;

  /// 接收日志追加缓冲（批量刷入 UI）
  final List<String> _logBuffer = [];
  Timer? _logFlushTimer;

  static void _log(String msg) => BleLog.log('蓝牙设备', msg);

  bool get isConnected =>
      connectionState.value == BluetoothConnectionState.connected;

  bool get isDisconnected =>
      connectionState.value == BluetoothConnectionState.disconnected;

  /// 队列中等待发送的任务数
  int get pendingSendCount => _engine.pendingCount;

  bool get isSending => _engine.isBusy;

  String get deviceName =>
      device.platformName.isEmpty ? '未知设备' : device.platformName;

  @override
  void onInit() {
    super.onInit();
    _connSub = device.connectionState.listen((state) {
      connectionState.value = state;
      if (state == BluetoothConnectionState.connected) {
        _wasConnected = true;
        _reconnectTimer?.cancel();
        _reconnectTimer = null;
        _reconnectTimerPending = false;
        reconnectAttempts.value = 0;
        reconnecting.value = false;
        _log('已连接: $deviceName');
        // 连接成功钩子（初次连接与重连成功都会调用）
        final hook = onConnected;
        if (hook != null) {
          // Future.sync 包裹：钩子同步抛异常也会被 catchError 接管
          unawaited(
            Future.sync(hook).catchError((e) {
              _log('❌ onConnected 钩子失败: $e');
              message.value = '通道配置失败: $e';
            }),
          );
        }
      } else if (state == BluetoothConnectionState.disconnected) {
        _log('已断开: $deviceName（手动=$_isManualDisconnect, 曾连接=$_wasConnected）');
        _onDisconnected();
      }
    });
    // MTU 流：连接协商完成后自动更新
    _mtuSub = device.mtu.listen((m) => mtu.value = m);
  }

  /// 扫描层定时刷新 RSSI（批量通知 UI）
  void flushRssi() {
    if (rssiCache != rssi.value) {
      rssi.value = rssiCache;
    }
  }

  void _onDisconnected() {
    _notifySub?.cancel();
    _notifySub = null;
    _engine.abort(reason: '连接已断开');
    _flushLogBuffer();
    isConnecting.value = false;
    isDisconnecting.value = false;
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    // 只对「曾连接成功且非手动断开」的情况自动重连
    if (!autoReconnect.value || _isManualDisconnect || !_wasConnected) return;
    if (_reconnectTimerPending) return; // 已排定，避免重复
    if (reconnectAttempts.value >= maxReconnectAttempts.value) {
      _log('重连次数已达上限(${maxReconnectAttempts.value})，停止重连');
      reconnecting.value = false;
      return;
    }

    reconnectAttempts.value++;
    _reconnectTimerPending = true;
    reconnecting.value = true;
    // 指数退避：2, 4, 8, 15, 15 秒
    final seconds = min(1 << reconnectAttempts.value, 15);
    _log(
      '${reconnectAttempts.value}/${maxReconnectAttempts.value} 次重连将在 ${seconds}s 后执行',
    );
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: seconds), () {
      _reconnectTimerPending = false;
      _reconnectTimer = null;
      if (isConnected || _isManualDisconnect) return;
      _log('执行自动重连...');
      connect().catchError((e) {
        // 设备若没发 disconnected 事件，这里再兜底排下一次
        _log('重连失败: $e');
        reconnecting.value = false;
        _scheduleReconnect();
      });
    });
  }

  /// 连接设备：只负责连接与 MTU 协商。
  ///
  /// 服务/通道的查找不在这里做——后续由协议层负责，
  /// 协议层找到通道后通过 [attachChannels] 注入。
  Future<void> connect() async {
    if (isConnected || isConnecting.value) return;
    final gen = ++_connectGeneration;
    isConnecting.value = true;
    _isManualDisconnect = false;
    message.value = '';
    try {
      _log('连接中: $deviceName');
      await device.connect(license: License.nonprofit);

      // 连接期间被手动断开：放弃本次连接并立即断开
      if (gen != _connectGeneration) {
        _log('连接被手动中断，立即断开: $deviceName');
        await device.disconnect(androidDelay: 0);
        return;
      }

      mtu.value = device.mtuNow;
      _resetStats();

      message.value = '连接成功，MTU=${mtu.value}（通道待协议层配置）';
      _log('连接成功: $deviceName, MTU=${mtu.value}');
    } catch (e) {
      message.value = '连接失败: $e';
      _log('❌ 连接失败: $deviceName, $e');
      rethrow;
    } finally {
      isConnecting.value = false;
    }
  }

  /// 重置一次连接周期内的统计（连接成功后调用）
  void _resetStats() {
    sentBytes.value = 0;
    receivedBytes.value = 0;
    lastSentHex.value = '';
    lastReceivedHex.value = '';
    _logFlushTimer?.cancel();
    _logFlushTimer = null;
    _logBuffer.clear();
    receivedLog.clear();
  }

  /// 通道是否已注入（协议层找到服务后调用 [attachChannels] 才会变为 true）
  bool get channelsReady =>
      _engine.writeChar != null ||
      _engine.writeWithoutChar != null ||
      _notifyChar != null;

  /// 注入通道（由协议层在找到服务后调用，蓝牙层本身不做服务查找）。
  Future<void> attachChannels({
    BluetoothCharacteristic? write,
    BluetoothCharacteristic? writeWithout,
    BluetoothCharacteristic? notify,
  }) async {
    _engine.writeChar = write;
    _engine.writeWithoutChar = writeWithout;
    _notifyChar = notify;

    if (notify != null) {
      await notify.setNotifyValue(true);
      _notifySub?.cancel();
      _notifySub = notify.lastValueStream.listen(
        _onReceived,
        onError: (e) => message.value = '接收流异常: $e',
      );
      _log('通道已配置（写/通知）: $deviceName');
      message.value = '通道已配置（写/通知）';
    } else {
      _notifySub?.cancel();
      _notifySub = null;
      _log('通道已配置（仅写入）: $deviceName');
      message.value = '通道已配置（仅写入）';
    }
  }

  /// 可靠发送（带响应写入，防丢包）
  Future<List<int>> send(List<int> bytes) async {
    return _doSend(bytes, engineSend: _engine.send);
  }

  /// 快速发送（无响应写入 + 包间延时）
  Future<List<int>> sendFast(List<int> bytes) async {
    return _doSend(bytes, engineSend: _engine.sendFast);
  }

  /// 请求-响应发送：发送后等待设备通知返回
  Future<List<int>> sendAndAwait(
    List<int> bytes, {
    int timeoutSeconds = 8,
  }) async {
    if (!isConnected) {
      message.value = '设备未连接';
      throw Exception('设备未连接');
    }
    try {
      final data = await _engine.sendAndAwait(
        bytes,
        timeoutSeconds: timeoutSeconds,
      );
      sentBytes.value += bytes.length;
      lastSentHex.value = bytes.toHexString();
      message.value = '发送成功，收到响应 ${data.length} 字节';
      return data;
    } catch (e) {
      message.value = '请求-响应失败: $e';
      rethrow;
    }
  }

  Future<List<int>> _doSend(
    List<int> bytes, {
    required Future<List<int>> Function(List<int>) engineSend,
  }) async {
    if (!isConnected) {
      message.value = '设备未连接';
      throw Exception('设备未连接');
    }
    if (bytes.isEmpty) {
      message.value = '发送内容为空';
      throw Exception('发送内容为空');
    }
    try {
      final result = await engineSend(bytes);
      sentBytes.value += bytes.length;
      lastSentHex.value = bytes.toHexString();
      message.value = '已发送 ${bytes.length} 字节';
      return result;
    } catch (e) {
      message.value = '发送失败: $e';
      rethrow;
    }
  }

  void _onReceived(List<int> data) {
    if (data.isEmpty) return;

    receivedBytes.value += data.length;
    lastReceivedHex.value = data.toHexString();

    // 若正有请求-响应任务等待，则完成它（不再记日志）
    if (_engine.onIncoming(data)) return;

    _appendLog('${_stamp()} ${data.toHexString()}');
  }

  /// 接收日志批量追加（减少高频通知下的 UI 重建）
  void _appendLog(String line) {
    _logBuffer.add(line);
    _logFlushTimer ??= Timer(
      const Duration(milliseconds: _logFlushIntervalMs),
      _flushLogBuffer,
    );
    if (_logBuffer.length >= _logBatchSize) {
      _flushLogBuffer();
    }
  }

  void _flushLogBuffer() {
    _logFlushTimer?.cancel();
    _logFlushTimer = null;
    if (_logBuffer.isEmpty) return;
    receivedLog.addAll(_logBuffer);
    _logBuffer.clear();
    while (receivedLog.length > _maxLogSize) {
      receivedLog.removeAt(0);
    }
  }

  static String _stamp() {
    final now = DateTime.now();
    return '['
        '${now.hour.toString().padLeft(2, '0')}:'
        '${now.minute.toString().padLeft(2, '0')}:'
        '${now.second.toString().padLeft(2, '0')}.'
        '${now.millisecond.toString().padLeft(3, '0')}'
        ']';
  }

  /// 断开连接（手动断开不会触发自动重连）
  Future<void> disconnect() async {
    // 使在途 connect() 失效 + 取消重连计划
    _connectGeneration++;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _reconnectTimerPending = false;
    reconnectAttempts.value = 0;
    reconnecting.value = false;
    _isManualDisconnect = true;

    if (isDisconnected) return;
    isDisconnecting.value = true;
    try {
      _log('手动断开: $deviceName');
      // androidDelay: 0 避免默认 2 秒的断开延时
      await device.disconnect(androidDelay: 0);
    } catch (e) {
      message.value = '断开失败: $e';
    } finally {
      isDisconnecting.value = false;
    }
  }

  @override
  void onClose() {
    _connSub?.cancel();
    _mtuSub?.cancel();
    _notifySub?.cancel();
    _reconnectTimer?.cancel();
    _logFlushTimer?.cancel();
    _engine.abort(reason: '控制器销毁');
    // 若仍处于连接状态，尽力断开（不产生未处理异常）
    if (isConnected) {
      unawaited(device.disconnect().catchError((_) {}));
    }
    super.onClose();
  }
}

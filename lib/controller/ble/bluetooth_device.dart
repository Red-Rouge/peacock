import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:get/get.dart';
import 'package:peacock/controller/ble/ble_exception.dart';
import 'package:peacock/controller/ble/ble_store.dart';
import 'package:peacock/controller/ble/write_engine.dart';
import 'package:peacock/utils/ble_log.dart';
import 'package:peacock/utils/hex_tools.dart';

/// 单个蓝牙设备的控制器。
///
/// 蓝牙层职责：连接 / MTU / 收发 / 通道绑定 / 自动重连 / 设备记忆。
/// 服务与通道查找由协议层负责（找到后经 [attachChannels] 注入）。
class DeviceController extends GetxController {
  DeviceController({
    required this.device,
    int rssiValue = -100,
    KnownDevice? known,
  }) : _known = known,
       _autoConnectOnLaunch = known?.autoConnect ?? true {
    rssi.value = rssiValue;
    rssiCache = rssiValue;
    _binding = known?.binding;
  }

  final BluetoothDevice device;

  /// 冷启动恢复时带进来的历史记录
  final KnownDevice? _known;

  /// 下次启动是否自动重连（手动断开后置 false）
  bool _autoConnectOnLaunch;

  final Rx<BluetoothConnectionState> connectionState =
      BluetoothConnectionState.disconnected.obs;
  final RxBool isConnecting = false.obs;
  final RxBool isDisconnecting = false.obs;
  final RxInt rssi = RxInt(-100);

  /// RSSI 缓存：扫描高频写入，定时 [flushRssi] 才通知 UI
  int rssiCache = -100;

  /// 协商后的 MTU（通过 device.mtu 流保持准确）
  final RxInt mtu = RxInt(23);

  final RxInt sentBytes = RxInt(0);
  final RxInt receivedBytes = RxInt(0);

  final RxString lastSentHex = ''.obs;
  final RxString lastReceivedHex = ''.obs;

  /// 接收日志（原始通知，带时间戳，批量刷新，有上限）
  final RxList<String> receivedLog = <String>[].obs;

  final RxString message = ''.obs;

  /// 最近一次断连原因（可读文本），供上层做错误输出
  final RxString lastDisconnectReason = ''.obs;

  // —— 自动重连 ——
  final RxBool autoReconnect = true.obs;
  final RxInt maxReconnectAttempts = RxInt(5);
  final RxInt reconnectAttempts = RxInt(0);
  final RxBool reconnecting = false.obs;

  /// 同时可连接的设备上限（Android 一般 7~8 路 GATT）
  static int maxConcurrentConnections = 7;
  static final Set<String> _activeConnectionIds = <String>{};

  /// 当前已建立连接的设备数
  static int get activeConnectionCount => _activeConnectionIds.length;

  /// 每次连接成功后的回调：协议层把「发现服务 + attachChannels」挂到这里。
  Future<void> Function()? onConnected;

  /// 无人等待的失败
  /// 有人 await 的操作不经过这里——它们直接抛 [BleException]。
  void Function(BleException error)? onError;

  /// 分帧器：为空时「一条通知算一帧」。
  /// 设备主动上报的长帧跨多条通知时，必须设置它来重组。
  FrameParseFn? get frameParser => _engine.frameParser;
  set frameParser(FrameParseFn? parser) => _engine.frameParser = parser;

  /// 没匹配上「在途请求」的帧（设备主动上报）。
  void Function(List<int> frame)? onFrame;

  /// 每条通知的原始字节（分帧前，请求应答也算），用于监控/抓包/录波。
  void Function(List<int> data)? onRawNotify;

  int _connectGeneration = 0;

  Timer? _reconnectTimer;
  bool _reconnectTimerPending = false;
  bool _isManualDisconnect = false;

  BluetoothCharacteristic? _notifyChar;

  StreamSubscription<BluetoothConnectionState>? _connSub;
  StreamSubscription<int>? _mtuSub;
  StreamSubscription<List<int>>? _notifySub;

  bool _wasConnected = false;

  bool get wasConnected => _wasConnected;

  /// 通知是否订阅成功
  bool _notifying = false;

  /// 链路自愈进行中 / 已触发次数 / 上次时间
  bool _recovering = false;
  int _linkRecoveries = 0;
  DateTime? _lastRecoveryAt;

  /// 已绑定的通道（断连后 characteristic 句柄失效，靠它重连后重新查找）
  ChannelBinding? _binding;

  Future<void>? _postConnect;

  /// 单次写入超时（秒），要小于请求-应答超时，否则写入会拖住整个请求
  static const int _writeTimeoutSeconds = 5;

  late final WriteEngine _engine = WriteEngine(
    mtuGetter: () => mtu.value,
    isConnected: () => isConnected,
  );

  static const int _maxLogSize = 100;
  static const int _logFlushIntervalMs = 300;
  static const int _logBatchSize = 20;

  final List<String> _logBuffer = [];
  Timer? _logFlushTimer;

  static void _log(String msg) => BleLog.log('蓝牙设备', msg);

  bool get isConnected =>
      connectionState.value == BluetoothConnectionState.connected;

  bool get isDisconnected =>
      connectionState.value == BluetoothConnectionState.disconnected;

  int get pendingSendCount => _engine.pendingCount;

  bool get isSending => _engine.isBusy;

  /// 写通道与（若有）通知通道都已就绪
  bool get channelsReady =>
      _engine.canWrite && (_notifyChar == null || _notifying);

  /// 发送统计
  int get sentChunks => _engine.sentChunks;

  int get writeFailures => _engine.failedWrites;

  int get writeRetries => _engine.retries;

  int get responseTimeouts => _engine.timeouts;

  int get unsolicitedFrames => _engine.unsolicitedFrames;

  int get droppedRxBytes => _engine.droppedRxBytes;

  /// 当前分片大小（字节）
  int get chunkSize => _engine.chunkSize;

  String get deviceName {
    if (device.platformName.isNotEmpty) return device.platformName;
    if (device.advName.isNotEmpty) return device.advName;
    final saved = _known?.name;
    if (saved != null && saved.isNotEmpty) return saved;
    return '未知设备';
  }

  @override
  void onInit() {
    super.onInit();
    _engine
      ..onFrame = _handleFrame
      ..onLinkUnhealthy = () {
        unawaited(_recoverLink());
      };

    _connSub = device.connectionState.listen((state) {
      connectionState.value = state;
      if (state == BluetoothConnectionState.connected) {
        _wasConnected = true;
        _activeConnectionIds.add(device.remoteId.str);
        _reconnectTimer?.cancel();
        _reconnectTimer = null;
        _reconnectTimerPending = false;
        reconnectAttempts.value = 0;
        reconnecting.value = false;
        _log('已连接: $deviceName');
        // MTU / 通道重绑 / 协议钩子都在这条流程里，首次连接与自动重连一致
        unawaited(_runPostConnectSafely());
      } else if (state == BluetoothConnectionState.disconnected) {
        _activeConnectionIds.remove(device.remoteId.str);
        _log('已断开: $deviceName（手动=$_isManualDisconnect, 曾连接=$_wasConnected）');
        _onDisconnected();
      }
    });
    _mtuSub = device.mtu.listen((m) => mtu.value = m);
  }

  /// 扫描层定时刷新 RSSI（批量通知 UI）
  void flushRssi() {
    if (rssiCache != rssi.value) {
      rssi.value = rssiCache;
    }
  }

  void _onDisconnected() {
    // 断连原因（code/description 由协议栈给出，可为空）
    final reason = device.disconnectReason;
    final desc = reason == null
        ? '未知'
        : '${reason.description ?? '无描述'}（code=${reason.code ?? '-'}）';
    lastDisconnectReason.value = desc;
    _log('断开原因: $desc');
    if (_isManualDisconnect) {
      message.value = '已断开';
    } else {
      message.value = '连接已断开：$desc';
    }

    _notifySub?.cancel();
    _notifySub = null;
    _notifyChar = null;
    _notifying = false;
    // 通道句柄已失效，必须作废，否则 send 会拿旧句柄写
    _engine.detachChannels();
    _engine.abort(reason: '连接已断开');
    _engine.resetBackoff(conservative: true);
    mtu.value = 23;
    _postConnect = null;
    _flushLogBuffer();
    isConnecting.value = false;
    isDisconnecting.value = false;
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (!autoReconnect.value || _isManualDisconnect || !_wasConnected) return;
    if (_reconnectTimerPending) return;
    if (reconnectAttempts.value >= maxReconnectAttempts.value) {
      _log('重连次数已达上限(${maxReconnectAttempts.value})，停止重连');
      reconnecting.value = false;
      // 放弃重连属于无人等待的失败，通知 UI 一次
      onError?.call(
        BleException(
          BleErrorCode.linkUnhealthy,
          '重连 ${maxReconnectAttempts.value} 次仍失败，请手动重连',
        ),
      );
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
        _log('重连失败: $e');
        reconnecting.value = false;
        _scheduleReconnect();
      });
    });
  }

  /// 连接设备：只负责连接、MTU 与通道重绑。
  Future<void> connect() async {
    if (isConnected || isConnecting.value) return;

    // 并发连接上限：超过直接报错，避免第 N 台以 133/超时这种模糊错误失败
    final id = device.remoteId.str;
    if (!_activeConnectionIds.contains(id) &&
        _activeConnectionIds.length >= maxConcurrentConnections) {
      final e = BleException(
        BleErrorCode.connectionLimitReached,
        '同时连接数已达上限($maxConcurrentConnections)',
      );
      _log('❌ ${e.message}，当前已连 ${_activeConnectionIds.length} 台');
      throw e;
    }

    final gen = ++_connectGeneration;
    isConnecting.value = true;
    _isManualDisconnect = false;
    _postConnect = null;
    message.value = '';
    try {
      _log('连接中: $deviceName');
      // mtu: null —— MTU 由 _negotiateMtu 自己协商，
      // 避免插件的 requestMtu 失败把「已连上」判成连接失败。
      await device.connect(
        license: License.nonprofit,
        timeout: const Duration(seconds: 15),
        mtu: null,
      );

      if (gen != _connectGeneration) {
        _log('连接被手动中断，立即断开: $deviceName');
        await device.disconnect(androidDelay: 0);
        return;
      }

      try {
        await _runPostConnect();
      } catch (e) {
        _log('❌ 连接后处理失败: $e');
      }

      _log('连接成功: $deviceName, MTU=${mtu.value}, 通道就绪=$channelsReady');
    } catch (e) {
      // 错误只往上抛，不在这里写 message、也不弹提示
      _log('❌ 连接失败: $deviceName, $e');
      rethrow;
    } finally {
      isConnecting.value = false;
    }
  }

  Future<void> _runPostConnectSafely() async {
    try {
      await _runPostConnect();
    } catch (e) {
      _log('❌ 连接后处理失败: $e');
    }
  }

  Future<void> _runPostConnect() {
    final existing = _postConnect;
    if (existing != null) return existing;
    final future = _doPostConnect(_connectGeneration);
    _postConnect = future;
    return future;
  }

  Future<void> _doPostConnect(int gen) async {
    _resetStats();
    lastDisconnectReason.value = '';
    // 重连后先给一个保守节拍，再靠 AIMD 慢慢加速
    _engine.resetBackoff(conservative: true);
    await _negotiateMtu();
    if (gen != _connectGeneration) return;
    await _rebindChannels();
    if (gen != _connectGeneration) return;

    final hook = onConnected;
    if (hook != null) {
      try {
        await Future<void>.sync(hook);
      } catch (e) {
        _log('❌ onConnected 钩子失败: $e');
        // 通道配置失败没人 await，走事件通知
        onError?.call(
          BleException(BleErrorCode.channelNotReady, '通道配置失败: $e', cause: e),
        );
      }
    }
    // 记住这台设备：下次冷启动可以直接连回来
    _autoConnectOnLaunch = true;
    await _saveKnown();
  }

  Future<void> _negotiateMtu() async {
    if (!Platform.isAndroid) {
      mtu.value = device.mtuNow;
      return;
    }
    // 247 覆盖绝大多数从机，个别能到 512
    for (final target in const <int>[247, 512]) {
      try {
        final got = await device.requestMtu(target, timeout: 8);
        _log('MTU 协商: 请求 $target → 实际 $got');
        if (got > 23) {
          mtu.value = got;
          _requestHighPriority();
          return;
        }
      } catch (e) {
        _log('MTU 请求 $target 失败: $e');
      }
    }
    mtu.value = device.mtuNow;
    _log('MTU 协商未提升，沿用 ${mtu.value}');
    _requestHighPriority();
  }

  void _requestHighPriority() {
    // 高优先级 = 更短 connection interval，多设备同步更快
    unawaited(() async {
      try {
        await device.requestConnectionPriority(
          connectionPriorityRequest: ConnectionPriority.high,
        );
      } catch (e) {
        _log('连接优先级设置失败: $e');
      }
    }());
  }

  Future<void> _rebindChannels() async {
    final binding = _binding;
    if (binding == null) return;
    try {
      final services = await device.discoverServices();
      BluetoothCharacteristic? find(CharRef? ref) {
        if (ref == null) return null;
        for (final s in services) {
          if (s.serviceUuid.str128 != ref.serviceUuid) continue;
          for (final c in s.characteristics) {
            if (c.characteristicUuid.str128 == ref.characteristicUuid &&
                c.instanceId == ref.instanceId) {
              return c;
            }
          }
        }
        return null;
      }

      final write = find(binding.write);
      final notify = find(binding.notify);
      if (write == null && notify == null) {
        _log('重连后没找到原通道，需上层重新绑定');
        return;
      }
      await attachChannels(
        write: write,
        writeWithout: find(binding.writeWithout),
        notify: notify,
        remember: false,
      );
      _log('重连后通道已重绑');
    } catch (e) {
      _log('❌ 重连后重绑通道失败: $e');
      onError?.call(
        BleException(BleErrorCode.channelNotReady, '通道重绑失败: $e', cause: e),
      );
    }
  }

  /// 连续写失败后的链路自愈：清一次 GATT 缓存 → 断开 → 交给自动重连接管
  Future<void> _recoverLink() async {
    if (_recovering || !isConnected) return;
    if (!autoReconnect.value) {
      _log('链路异常，但自动重连已关闭，跳过自愈');
      onError?.call(BleException(BleErrorCode.linkUnhealthy, '连续写失败，且自动重连已关闭'));
      return;
    }
    // 防止「连上就失败 → 自愈 → 再失败」的死循环
    final now = DateTime.now();
    final last = _lastRecoveryAt;
    if (last != null && now.difference(last) < const Duration(seconds: 8)) {
      _log('自愈过于频繁，跳过本次');
      return;
    }
    _lastRecoveryAt = now;
    _recovering = true;
    _linkRecoveries++;
    _log('链路异常：连续写失败，触发第 $_linkRecoveries 次自愈');
    message.value = '链路异常，正在自动重连…';
    try {
      if (Platform.isAndroid) {
        await device.clearGattCache();
      }
    } catch (e) {
      _log('清理 GATT 缓存失败: $e');
    }
    try {
      await device.disconnect(androidDelay: 0);
    } catch (e) {
      _log('自愈断开失败: $e');
    } finally {
      _recovering = false;
    }
  }

  void _resetStats() {
    sentBytes.value = 0;
    receivedBytes.value = 0;
    lastSentHex.value = '';
    lastReceivedHex.value = '';
    _logFlushTimer?.cancel();
    _logFlushTimer = null;
    _logBuffer.clear();
    receivedLog.clear();
    _engine.resetStats();
  }

  /// 注入通道（由协议层在找到服务后调用，蓝牙层本身不做服务查找）。
  /// [remember] 为 true 时记住通道 UUID，供重连后自动重绑。
  Future<void> attachChannels({
    BluetoothCharacteristic? write,
    BluetoothCharacteristic? writeWithout,
    BluetoothCharacteristic? notify,
    bool remember = true,
  }) async {
    _validateWrite(write);
    _validateWrite(writeWithout);
    _validateNotify(notify);

    // 按能力归位：无响应通道缺失时用支持 WWR 的写通道顶上
    var withResponse = write;
    var withoutResponse = writeWithout;
    final pWrite = write?.properties;
    if (withResponse != null &&
        pWrite != null &&
        !pWrite.write &&
        pWrite.writeWithoutResponse) {
      withoutResponse ??= withResponse;
      withResponse = null;
    }
    if (withoutResponse == null &&
        withResponse != null &&
        withResponse.properties.writeWithoutResponse) {
      withoutResponse = withResponse;
    }

    _engine.sink = CharacteristicWriteSink(
      withResponse: withResponse,
      withoutResponse: withoutResponse,
      writeTimeout: _writeTimeoutSeconds,
    );

    _notifyChar = notify;
    _notifying = false;
    if (notify != null) {
      try {
        final p = notify.properties;
        // forceIndications 仅 Android 支持，其它平台断言会触发
        final forceIndications = Platform.isAndroid && p.indicate && !p.notify;
        final hasCccd = await notify.setNotifyValue(
          true,
          timeout: 10,
          forceIndications: forceIndications,
        );
        _notifySub?.cancel();
        _notifySub = notify.lastValueStream.listen(
          _onReceived,
          onError: (Object e) {
            _log('❌ 接收流异常: $e');
            onError?.call(
              BleException(BleErrorCode.notifyFailed, '接收流异常: $e', cause: e),
            );
          },
        );
        _notifying = true;
        if (!hasCccd) {
          _log('注意: ${notify.uuid} 无 CCCD 描述符，依赖从机默认上报');
        }
      } catch (e) {
        _notifySub?.cancel();
        _notifySub = null;
        _log('❌ 订阅通知失败: $e');
        throw BleException(BleErrorCode.notifyFailed, '订阅通知失败: $e', cause: e);
      }
    } else {
      _notifySub?.cancel();
      _notifySub = null;
    }

    if (remember) {
      _binding = ChannelBinding(
        write: _refOf(withResponse),
        writeWithout: _refOf(withoutResponse),
        notify: _refOf(notify),
      );
      unawaited(_saveKnown());
    }

    _log(
      '通道已配置: 写=${withResponse != null}, 快速写=${withoutResponse != null}, '
      '通知=${notify != null}',
    );
    message.value = notify != null ? '通道已配置（写/通知）' : '通道已配置（仅写入）';
  }

  /// 记住这台设备（含通道位置），供冷启动/重连使用
  Future<void> _saveKnown() async {
    await BleStore.instance.upsert(
      KnownDevice(
        remoteId: device.remoteId.str,
        name: deviceName,
        mtu: mtu.value,
        binding: _binding,
        lastConnectedAt: DateTime.now(),
        autoConnect: _autoConnectOnLaunch,
      ),
    );
  }

  /// 忘记这台设备（删除持久化记录，之后不会再自动连）
  Future<void> forget() async {
    _binding = null;
    await BleStore.instance.remove(device.remoteId.str);
  }

  static CharRef? _refOf(BluetoothCharacteristic? c) {
    if (c == null) return null;
    return CharRef(
      serviceUuid: c.serviceUuid.str128,
      characteristicUuid: c.characteristicUuid.str128,
      instanceId: c.instanceId,
    );
  }

  static void _validateWrite(BluetoothCharacteristic? c) {
    if (c == null) return;
    final p = c.properties;
    // properties 全 false 说明服务缓存里没有它，此时不做判定，避免误杀
    final known =
        p.read ||
        p.write ||
        p.writeWithoutResponse ||
        p.notify ||
        p.indicate ||
        p.broadcast ||
        p.authenticatedSignedWrites ||
        p.extendedProperties;
    if (known && !p.write && !p.writeWithoutResponse) {
      throw BleException(BleErrorCode.channelNotReady, '${c.uuid} 不支持写入');
    }
  }

  static void _validateNotify(BluetoothCharacteristic? c) {
    if (c == null) return;
    final p = c.properties;
    final known =
        p.read ||
        p.write ||
        p.writeWithoutResponse ||
        p.notify ||
        p.indicate ||
        p.broadcast ||
        p.authenticatedSignedWrites ||
        p.extendedProperties;
    if (known && !p.notify && !p.indicate) {
      throw BleException(BleErrorCode.notifyFailed, '${c.uuid} 不支持通知');
    }
  }

  /// 可靠发送（带响应写入，防丢包）
  Future<void> send(List<int> bytes) async {
    _assertUsable(bytes);
    try {
      await _engine.send(bytes);
      sentBytes.value += bytes.length;
      lastSentHex.value = bytes.toHexString();
      message.value = '已发送 ${bytes.length} 字节';
    } catch (e) {
      _logSendError(e);
      rethrow;
    }
  }

  /// 快速发送（无响应写入 + 包间延时）
  Future<void> sendFast(List<int> bytes) async {
    _assertUsable(bytes);
    try {
      await _engine.sendFast(bytes);
      sentBytes.value += bytes.length;
      lastSentHex.value = bytes.toHexString();
      message.value = '已发送 ${bytes.length} 字节';
    } catch (e) {
      _logSendError(e);
      rethrow;
    }
  }

  /// 请求-响应发送：发送后等待设备通知返回。
  /// [acceptFrame] 用于从通知流里挑出本请求的应答，主动上报会被忽略。
  Future<List<int>> sendAndAwait(
    List<int> bytes, {
    int timeoutSeconds = 8,
    bool Function(List<int> frame)? acceptFrame,
  }) async {
    _assertUsable(bytes);
    try {
      final data = await _engine.sendAndAwait(
        bytes,
        timeoutSeconds: timeoutSeconds,
        acceptFrame: acceptFrame,
      );
      sentBytes.value += bytes.length;
      lastSentHex.value = bytes.toHexString();
      message.value = '发送成功，收到应答 ${data.length} 字节';
      return data;
    } catch (e) {
      _logSendError(e);
      rethrow;
    }
  }

  /// 发送前置校验：不合格直接抛，由调用方决定怎么提示
  void _assertUsable(List<int> bytes) {
    if (!isConnected) {
      throw const BleException(BleErrorCode.notConnected, '设备未连接');
    }
    if (!channelsReady) {
      throw const BleException(BleErrorCode.channelNotReady, '通道未就绪');
    }
    if (bytes.isEmpty) {
      throw const BleException(BleErrorCode.emptyPayload, '发送内容为空');
    }
  }

  /// 只记日志，不写 message、不弹提示
  void _logSendError(Object e) {
    if (e is BleException) {
      _log('❌ ${e.code.name}: ${e.message}');
    } else {
      _log('❌ 发送失败: $e');
    }
  }

  /// 主动上报帧：先记日志，再交给上层（协议层 / 监控）
  void _handleFrame(List<int> frame) {
    _onUnsolicitedFrame(frame);
    onFrame?.call(frame);
  }

  void _onUnsolicitedFrame(List<int> frame) {
    _appendLog('${_stamp()} [主动] ${frame.toHexString()}');
  }

  void _onReceived(List<int> data) {
    if (data.isEmpty) return;

    // 原始通知字节（分帧前）：监控用，不影响主流程
    onRawNotify?.call(data);

    receivedBytes.value += data.length;
    lastReceivedHex.value = data.toHexString();
    _appendLog('${_stamp()} ${data.toHexString()}');

    // 分帧与应答匹配都在引擎里，这里只负责原始字节
    _engine.onIncoming(data);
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
    _connectGeneration++;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _reconnectTimerPending = false;
    reconnectAttempts.value = 0;
    reconnecting.value = false;
    _postConnect = null;
    _isManualDisconnect = true;
    // 用户主动断开：下次启动不再自动连它
    if (_autoConnectOnLaunch) {
      _autoConnectOnLaunch = false;
      unawaited(_saveKnown());
    }

    if (isDisconnected) return;
    isDisconnecting.value = true;
    try {
      _log('手动断开: $deviceName');
      // androidDelay: 0 避免默认 2 秒的断开延时
      await device.disconnect(androidDelay: 0);
    } catch (e) {
      _log('❌ 断开失败: $deviceName, $e');
      rethrow;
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
    _engine.detachChannels();
    _engine.abort(reason: '控制器销毁');
    // 接收钩子置空：避免上层持有的协议对象被这里拖住
    onFrame = null;
    onRawNotify = null;
    onConnected = null;
    _engine.frameParser = null;
    _activeConnectionIds.remove(device.remoteId.str);
    if (isConnected) {
      unawaited(device.disconnect().catchError((_) {}));
    }
    super.onClose();
  }
}

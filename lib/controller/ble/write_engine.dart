import 'dart:async';
import 'dart:collection';
import 'dart:math';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:peacock/controller/ble/ble_exception.dart';

/// 写入通道抽象。抽出接口是为了让单测能替换掉真实 characteristic。
abstract class BleWriteSink {
  bool get canWriteWithResponse;

  bool get canWriteWithoutResponse;

  /// 写入一段不超过 MTU 的字节
  Future<void> write(List<int> data, {required bool withoutResponse});
}

/// 基于 characteristic 的默认实现。
class CharacteristicWriteSink implements BleWriteSink {
  CharacteristicWriteSink({
    BluetoothCharacteristic? withResponse,
    BluetoothCharacteristic? withoutResponse,
    this.writeTimeout = 10,
  })  : _withResponse = withResponse,
        _withoutResponse = withoutResponse;

  final BluetoothCharacteristic? _withResponse;
  final BluetoothCharacteristic? _withoutResponse;

  /// 单次写入超时（秒），需小于请求-响应超时
  final int writeTimeout;

  @override
  bool get canWriteWithResponse => _withResponse != null;

  @override
  bool get canWriteWithoutResponse => _withoutResponse != null;

  @override
  Future<void> write(List<int> data, {required bool withoutResponse}) async {
    final withResp = _withResponse;
    final fastChar = _withoutResponse;

    BluetoothCharacteristic? target;
    bool fast;
    if (!withoutResponse && withResp != null) {
      target = withResp;
      fast = false;
    } else {
      // 没有无响应通道时降级为带响应：宁可慢，不丢包
      target = fastChar ?? withResp;
      fast = identical(target, fastChar);
    }

    if (target == null) {
      throw const BleException(BleErrorCode.channelNotReady, '没有可用的写入通道');
    }
    await target.write(data, withoutResponse: fast, timeout: writeTimeout);
  }
}

/// 一次分帧结果：[frames] 为切出的完整帧，[consumed] 为吃掉的字节数。
class FrameParseResult {
  const FrameParseResult(this.frames, this.consumed);

  static const FrameParseResult none = FrameParseResult(<List<int>>[], 0);

  final List<List<int>> frames;
  final int consumed;
}

/// 分帧器：把累积缓冲切成完整帧，残包留在缓冲里等下次通知。
typedef FrameParseFn = FrameParseResult Function(List<int> buffer);

/// 写入结果回调。
typedef WriteResultCallback = void Function({
  required bool isSuccess,
  required bool isTimeout,
  BleErrorCode? code,
  List<int>? data,
  String? error,
});

/// 一个逻辑发送任务（内部按 MTU 分片）。
class WriteTask {
  WriteTask({
    required this.id,
    required this.value,
    this.waitForResponse = false,
    this.withoutResponse = false,
    this.timeoutSeconds = 8,
    this.acceptFrame,
    this.onResult,
  });

  final int id;
  final List<int> value;
  final bool waitForResponse;
  final bool withoutResponse;
  final int timeoutSeconds;

  /// 判断一个完整帧是否为本请求的应答；为 null 时接受第一帧
  final bool Function(List<int> frame)? acceptFrame;
  final WriteResultCallback? onResult;
  final Completer<List<int>> completer = Completer<List<int>>();
  Timer? timeoutTimer;

  bool get isDone => completer.isCompleted;
}

/// 串行写入引擎。
///
/// - 同一设备同一时刻只有一个写入在途，杜绝 ATT 层交错；
/// - 按 MTU-3 分片，「值过长」时自动下调分片重来；
/// - 写入失败按次退避重试，断连立即中止；
/// - 接收统一走通知：先进缓冲，再由 [frameParser] 分帧；
/// - 请求-响应模式用 [WriteTask.acceptFrame] 判定应答，主动上报不会被误当应答。
class WriteEngine {
  WriteEngine({
    required int Function() mtuGetter,
    required bool Function() isConnected,
    this.defaultTimeoutSeconds = 8,
    this.maxWriteRetries = 2,
    this.retryDelay = const Duration(milliseconds: 60),
    this.fastGap = const Duration(milliseconds: 12),
    this.maxRxBuffer = 4096,
    this.minGap = Duration.zero,
    this.maxGap = const Duration(milliseconds: 60),
    this.recoveryThreshold = 3,
    this.maxPending = 64,
  })  : _mtuGetter = mtuGetter,
        _isConnected = isConnected,
        _gap = minGap;

  final int Function() _mtuGetter;
  final bool Function() _isConnected;

  final int defaultTimeoutSeconds;
  final int maxWriteRetries;
  final Duration retryDelay;

  /// 无响应写入的基础包间延时（从机缓冲小，太快会丢）
  final Duration fastGap;

  /// 接收缓冲上限，分帧器始终匹配不上时防止无限增长
  final int maxRxBuffer;

  /// 自适应节拍的下限 / 上限
  final Duration minGap;
  final Duration maxGap;

  /// 连续多少次「整包写失败」触发一次链路自愈
  final int recoveryThreshold;

  /// 发送队列上限，防止业务狂塞把内存撑爆
  final int maxPending;

  BleWriteSink? sink;

  /// 分帧器；为空时「一条通知 = 一帧」
  FrameParseFn? frameParser;

  /// 非应答帧（设备主动上报）
  void Function(List<int> frame)? onFrame;

  /// 连续写失败后请求上层「断开重连」做链路自愈
  void Function()? onLinkUnhealthy;

  static const int _minChunkSize = 20;

  final Queue<WriteTask> _queue = Queue<WriteTask>();
  final List<int> _rxBuffer = <int>[];

  bool _processing = false;
  int _nextTaskId = 1;
  WriteTask? _awaiting;

  /// 值过长时下调的分片上限（按连接生效，detach 时清空）
  int? _chunkCap;

  /// 当前自适应包间节拍（AIMD）
  Duration _gap;

  /// 连续整包写失败次数
  int _failStreak = 0;
  int _recoveries = 0;

  int _sentChunks = 0;
  int _failedWrites = 0;
  int _retries = 0;
  int _timeouts = 0;
  int _unsolicitedFrames = 0;
  int _droppedRxBytes = 0;

  int get pendingCount => _queue.length;

  bool get isBusy => _processing;

  /// 是否有可用的写通道
  bool get canWrite {
    final s = sink;
    return s != null && (s.canWriteWithResponse || s.canWriteWithoutResponse);
  }

  int get sentChunks => _sentChunks;

  int get failedWrites => _failedWrites;

  int get retries => _retries;

  int get timeouts => _timeouts;

  int get unsolicitedFrames => _unsolicitedFrames;

  int get droppedRxBytes => _droppedRxBytes;

  /// 当前自适应包间节拍（毫秒）
  int get gapMs => _gap.inMilliseconds;

  /// 连续整包写失败次数
  int get failStreak => _failStreak;

  /// 已触发的链路自愈次数
  int get recoveries => _recoveries;

  /// 当前实际使用的分片大小
  int get chunkSize {
    final mtu = _mtuGetter();
    final base = mtu > 23 ? mtu - 3 : _minChunkSize;
    final cap = _chunkCap;
    return cap == null ? base : max(_minChunkSize, min(base, cap));
  }

  /// 可靠发送（带响应写入）
  Future<void> send(List<int> bytes) async {
    await _enqueue(WriteTask(id: _nextTaskId++, value: bytes));
  }

  /// 快速发送（无响应写入 + 包间延时）
  Future<void> sendFast(List<int> bytes) async {
    await _enqueue(
      WriteTask(id: _nextTaskId++, value: bytes, withoutResponse: true),
    );
  }

  /// 请求-响应：发送后等待设备通知返回
  Future<List<int>> sendAndAwait(
    List<int> bytes, {
    int? timeoutSeconds,
    bool Function(List<int> frame)? acceptFrame,
    WriteResultCallback? onResult,
  }) {
    return _enqueue(
      WriteTask(
        id: _nextTaskId++,
        value: bytes,
        waitForResponse: true,
        timeoutSeconds: timeoutSeconds ?? defaultTimeoutSeconds,
        acceptFrame: acceptFrame,
        onResult: onResult,
      ),
    );
  }

  Future<List<int>> _enqueue(WriteTask task) {
    if (_queue.length >= maxPending) {
      throw BleException(
        BleErrorCode.queueFull,
        '发送队列已满($maxPending)',
      );
    }
    _queue.add(task);
    unawaited(_process());
    return task.completer.future;
  }

  Future<void> _process() async {
    if (_processing) return;
    _processing = true;
    try {
      while (_queue.isNotEmpty) {
        final task = _queue.first;
        if (task.waitForResponse) {
          _awaiting = task;
          // 新请求开始，丢弃上一轮残包
          _rxBuffer.clear();
          task.timeoutTimer = Timer(
            Duration(seconds: task.timeoutSeconds),
            () {
              _timeouts++;
              _fail(
                task,
                BleErrorCode.responseTimeout,
                '等待应答超时(${task.timeoutSeconds}s)',
              );
            },
          );
        }
        try {
          await _writeChunks(task);
          // 按「整包」加速：分片粒度收得太快，会让保守节拍瞬间归零
          _onWriteOk();
          if (task.waitForResponse) {
            await task.completer.future; // 由 onIncoming 完成
          } else {
            _complete(task, const <int>[]);
          }
        } on BleException catch (e) {
          _fail(task, e.code, e.message);
        } catch (e) {
          _fail(task, BleErrorCode.writeFailed, '$e');
        } finally {
          task.timeoutTimer?.cancel();
          task.timeoutTimer = null;
          if (identical(_awaiting, task)) {
            _awaiting = null;
            _rxBuffer.clear();
          }
          if (_queue.isNotEmpty && identical(_queue.first, task)) {
            _queue.removeFirst();
          }
        }
      }
    } finally {
      _processing = false;
      // abort 或入队时正有任务在跑，可能留下没被泵到的任务，这里兜底
      if (_queue.isNotEmpty) {
        unawaited(_process());
      }
    }
  }

  Future<void> _writeChunks(WriteTask task) async {
    final writeSink = sink;
    if (writeSink == null) {
      throw const BleException(BleErrorCode.channelNotReady, '通道未就绪');
    }
    if (task.value.isEmpty) {
      throw const BleException(BleErrorCode.emptyPayload, '发送内容为空');
    }
    if (!_isConnected()) {
      throw const BleException(BleErrorCode.notConnected, '设备未连接');
    }

    var offset = 0;
    while (offset < task.value.length) {
      if (task.isDone) {
        throw const BleException(BleErrorCode.aborted, '任务已取消');
      }
      final end = min(offset + chunkSize, task.value.length);
      final chunk = task.value.sublist(offset, end);
      try {
        await _writeChunk(writeSink, chunk, withoutResponse: task.withoutResponse);
      } on _ChunkTooLong {
        // 通道吃不下这么长的分片：下调后从当前位置重来
        _chunkCap = max(_minChunkSize, chunk.length ~/ 2);
        continue;
      }
      offset = end;
      if (offset < task.value.length) {
        final gap = _gapFor(task.withoutResponse);
        if (gap > Duration.zero) {
          await Future<void>.delayed(gap);
        }
      }
    }
  }

  /// 无响应写入在基础延时上叠加自适应节拍
  Duration _gapFor(bool withoutResponse) =>
      (withoutResponse ? fastGap : Duration.zero) + _gap;

  Future<void> _writeChunk(
    BleWriteSink writeSink,
    List<int> chunk, {
    required bool withoutResponse,
  }) async {
    Object? last;
    for (var attempt = 0; attempt <= maxWriteRetries; attempt++) {
      if (!_isConnected()) {
        throw const BleException(BleErrorCode.notConnected, '写入时连接已断开');
      }
      try {
        await writeSink.write(chunk, withoutResponse: withoutResponse);
        _sentChunks++;
        return;
      } catch (e) {
        _failedWrites++;
        last = e;
        if (_looksLikeLengthError(e) && chunk.length > _minChunkSize) {
          throw _ChunkTooLong(e);
        }
        if (_isFatalWriteError(e)) {
          throw BleException(
            BleErrorCode.notConnected,
            '链路已断开: $e',
            cause: e,
          );
        }
        // 拥塞信号：放慢节拍再试
        _slowDown();
        if (attempt == maxWriteRetries) break;
        _retries++;
        await Future<void>.delayed(retryDelay * (attempt + 1));
      }
    }
    _noteTaskWriteFailure();
    throw BleException(
      BleErrorCode.writeFailed,
      '写入失败: $last',
      cause: last,
    );
  }

  /// 写成功：清零连败，并小幅加快节拍（AIMD 的加性恢复）
  void _onWriteOk() {
    _failStreak = 0;
    if (_gap > minGap) {
      _gap = Duration(
        milliseconds: max(minGap.inMilliseconds, _gap.inMilliseconds - 2),
      );
    }
  }

  /// 写失败：节拍翻倍（AIMD 的乘性退避），上限 [maxGap]
  void _slowDown() {
    if (_gap >= maxGap) return;
    _gap = Duration(
      milliseconds: min(maxGap.inMilliseconds, max(4, _gap.inMilliseconds * 2)),
    );
  }

  /// 整包写失败：连败达到阈值就请上层做链路自愈
  void _noteTaskWriteFailure() {
    _failStreak++;
    final cb = onLinkUnhealthy;
    if (cb == null || _failStreak < recoveryThreshold) return;
    _failStreak = 0;
    _recoveries++;
    // 走微任务，避免在写入路径里直接操作连接
    scheduleMicrotask(cb);
  }

  /// 重连后重置节拍；[conservative] 为 true 时先给一个保守值
  void resetBackoff({bool conservative = false}) {
    _failStreak = 0;
    if (conservative && maxGap > minGap) {
      _gap = Duration(
        milliseconds: max(minGap.inMilliseconds, maxGap.inMilliseconds ~/ 4),
      );
    } else {
      _gap = minGap;
    }
  }

  /// 重试是否有意义：断连、权限/加密类错误重试也没用
  static bool _isFatalWriteError(Object e) {
    if (e is FlutterBluePlusException) {
      if (e.platform == ErrorPlatform.fbp) {
        final code = e.code;
        return code == FbpErrorCode.deviceIsDisconnected.index ||
            code == FbpErrorCode.adapterIsOff.index ||
            code == FbpErrorCode.connectionCanceled.index ||
            code == FbpErrorCode.serviceNotFound.index ||
            code == FbpErrorCode.characteristicNotFound.index;
      }
      if (e.platform == ErrorPlatform.android) {
        // 2 读无权限 / 3 写无权限 / 5 认证不足 / 15 加密不足
        const fatal = <int>{2, 3, 5, 15};
        return e.code != null && fatal.contains(e.code);
      }
      return false;
    }
    final m = e.toString().toLowerCase();
    return m.contains('not connected') || m.contains('disconnected');
  }

  static bool _looksLikeLengthError(Object e) {
    final m = e.toString().toLowerCase();
    return m.contains('too long') ||
        m.contains('invalid length') ||
        m.contains('invalid attribute length') ||
        m.contains('value length') ||
        m.contains('exceeds') ||
        m.contains('max length');
  }

  /// 通知数据入口：所有接收都走这里。
  void onIncoming(List<int> data) {
    if (data.isEmpty) return;

    _rxBuffer.addAll(data);
    if (_rxBuffer.length > maxRxBuffer) {
      final drop = _rxBuffer.length - maxRxBuffer;
      _rxBuffer.removeRange(0, drop);
      _droppedRxBytes += drop;
    }

    for (final frame in _extractFrames()) {
      if (frame.isEmpty) continue;
      final task = _awaiting;
      if (task != null &&
          !task.isDone &&
          (task.acceptFrame?.call(frame) ?? true)) {
        _complete(task, frame);
      } else {
        _unsolicitedFrames++;
        onFrame?.call(frame);
      }
    }
  }

  List<List<int>> _extractFrames() {
    final parser = frameParser;
    if (parser == null) {
      if (_rxBuffer.isEmpty) return const <List<int>>[];
      final frame = List<int>.of(_rxBuffer);
      _rxBuffer.clear();
      return <List<int>>[frame];
    }
    final frames = <List<int>>[];
    while (_rxBuffer.isNotEmpty) {
      final result = parser(List<int>.unmodifiable(_rxBuffer));
      if (result.frames.isEmpty || result.consumed <= 0) break;
      frames.addAll(result.frames);
      _rxBuffer.removeRange(0, min(result.consumed, _rxBuffer.length));
    }
    return frames;
  }

  void _complete(WriteTask task, List<int> data) {
    if (task.isDone) return;
    task.timeoutTimer?.cancel();
    task.timeoutTimer = null;
    task.onResult?.call(
      isSuccess: true,
      isTimeout: false,
      code: null,
      data: data,
      error: null,
    );
    task.completer.complete(data);
  }

  void _fail(WriteTask task, BleErrorCode code, String message) {
    if (task.isDone) return;
    task.timeoutTimer?.cancel();
    task.timeoutTimer = null;
    task.onResult?.call(
      isSuccess: false,
      isTimeout: code == BleErrorCode.responseTimeout,
      code: code,
      data: null,
      error: message,
    );
    task.completer.completeError(BleException(code, message));
  }

  /// 作废通道：之后 send 会立刻抛 channelNotReady
  void detachChannels() {
    sink = null;
    _chunkCap = null;
    _rxBuffer.clear();
  }

  void resetStats() {
    _sentChunks = 0;
    _failedWrites = 0;
    _retries = 0;
    _timeouts = 0;
    _unsolicitedFrames = 0;
    _droppedRxBytes = 0;
  }

  /// 断连 / 销毁：取消所有在途与排队任务
  void abort({String reason = '连接已断开'}) {
    while (_queue.isNotEmpty) {
      final task = _queue.removeFirst();
      _fail(task, BleErrorCode.aborted, reason);
    }
    _awaiting = null;
    _rxBuffer.clear();
  }
}

class _ChunkTooLong implements Exception {
  const _ChunkTooLong(this.cause);

  final Object cause;
}

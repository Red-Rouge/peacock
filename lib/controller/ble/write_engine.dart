import 'dart:async';
import 'dart:collection';
import 'dart:math';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';

/// 写入结果回调。
typedef WriteResultCallback = void Function({
  required bool isSuccess,
  required bool isTimeout,
  List<int>? data,
  String? error,
});

/// 一个写入任务（逻辑层一次发送，内部按 MTU 分片）。
class WriteTask {
  WriteTask({
    required this.value,
    this.waitForResponse = false,
    this.withoutResponse = false,
    this.timeoutSeconds = 8,
    this.onResult,
  }) : completer = Completer<List<int>>();

  final List<int> value;

  /// 是否等待设备通过通知返回数据（请求-响应模式）
  final bool waitForResponse;

  /// 是否使用无响应写入（快速，防丢包性弱于带响应）
  final bool withoutResponse;

  final int timeoutSeconds;
  final WriteResultCallback? onResult;
  final Completer<List<int>> completer;
  Timer? timeoutTimer;
}

/// 串行写入引擎（从 littlePeacock 的 WriteQueueMixin 提炼并修复）。
///
/// - 队列 FIFO，同一时间只处理一个任务，杜绝并发交错；
/// - 按 MTU-3 自动分片；
/// - 「带响应」写入依赖 ATT 确认+重传，高速下不丢包；
/// - 「请求-响应」模式：发送后等待设备通知返回（[WriteTask.waitForResponse]）；
/// - 无响应模式：包间加延时，防止从机缓冲溢出；
/// - 超时、断连自动取消任务。
class WriteEngine {
  WriteEngine({required int Function() mtuGetter}) : _mtuGetter = mtuGetter;

  final int Function() _mtuGetter;

  /// 带响应写入通道
  BluetoothCharacteristic? writeChar;

  /// 无响应写入通道（未找到时回退到 [writeChar]）
  BluetoothCharacteristic? writeWithoutChar;

  final Queue<WriteTask> _queue = Queue<WriteTask>();
  bool _processing = false;

  /// 当前正等待设备返回的任务
  WriteTask? _awaitingResponse;

  /// 无响应模式下的包间延时
  static const Duration _fastGap = Duration(milliseconds: 12);

  int get pendingCount => _queue.length;

  bool get isBusy => _processing;

  int get _chunkSize {
    final mtu = _mtuGetter();
    return mtu > 23 ? mtu - 3 : 20;
  }

  /// 普通发送（可靠，带响应写入）
  Future<List<int>> send(List<int> bytes) => _enqueue(WriteTask(value: bytes));

  /// 快速发送（无响应写入 + 包间延时）
  Future<List<int>> sendFast(List<int> bytes) =>
      _enqueue(WriteTask(value: bytes, withoutResponse: true));

  /// 请求-响应发送：发送后等待设备通知返回，带超时
  Future<List<int>> sendAndAwait(
    List<int> bytes, {
    int timeoutSeconds = 8,
    WriteResultCallback? onResult,
  }) {
    return _enqueue(
      WriteTask(
        value: bytes,
        waitForResponse: true,
        timeoutSeconds: timeoutSeconds,
        onResult: onResult,
      ),
    );
  }

  Future<List<int>> _enqueue(WriteTask task) {
    _queue.add(task);
    unawaited(_process());
    return task.completer.future;
  }

  Future<void> _process() async {
    if (_processing || _queue.isEmpty) return;
    _processing = true;
    try {
      while (_queue.isNotEmpty) {
        final task = _queue.first;
        _awaitingResponse = task.waitForResponse ? task : null;
        try {
          if (task.waitForResponse) {
            // 请求-响应：发送后等待设备返回（超时定时器兜底）
            task.timeoutTimer = Timer(
              Duration(seconds: task.timeoutSeconds),
              () => _fail(task, timeout: true),
            );
            await _sendChunked(task, withoutResponse: false);
            await task.completer.future; // 由 onIncoming 完成
          } else {
            await _sendChunked(task, withoutResponse: task.withoutResponse);
            _complete(task, task.value);
          }
        } catch (e) {
          _fail(task, error: '$e');
        } finally {
          task.timeoutTimer?.cancel();
          if (identical(_awaitingResponse, task)) _awaitingResponse = null;
          // abort()（断连）会清空队列，这里只能删除「确认是当前任务」的元素，
          // 否则对空队列 removeFirst 会抛 StateError
          if (_queue.isNotEmpty && identical(_queue.first, task)) {
            _queue.removeFirst();
          }
        }
      }
    } finally {
      _processing = false;
    }
  }

  /// 按分片发送
  Future<void> _sendChunked(
    WriteTask task, {
    required bool withoutResponse,
  }) async {
    final bytes = task.value;
    if (bytes.isEmpty) throw Exception('发送内容为空');

    final target = withoutResponse
        ? (writeWithoutChar ?? writeChar)
        : writeChar;
    if (target == null) throw Exception('没有可用的写入通道');

    final chunkSize = _chunkSize;
    for (int i = 0; i < bytes.length; i += chunkSize) {
      final end = min(i + chunkSize, bytes.length);
      await target.write(bytes.sublist(i, end), withoutResponse: withoutResponse);
      if (withoutResponse) await Future.delayed(_fastGap);
    }
  }

  /// 通知数据进入：若当前有请求-响应任务在等待，则完成它。
  /// 非请求-响应场景下返回 false，由调用方自行记录。
  bool onIncoming(List<int> data) {
    final task = _awaitingResponse;
    if (task == null || !task.waitForResponse) return false;
    _complete(task, data);
    return true;
  }

  void _complete(WriteTask task, List<int>? data) {
    if (task.completer.isCompleted) return;
    task.onResult?.call(
      isSuccess: true,
      isTimeout: false,
      data: data,
      error: null,
    );
    task.completer.complete(data ?? task.value);
  }

  void _fail(WriteTask task, {bool timeout = false, String? error}) {
    if (task.completer.isCompleted) return;
    final msg = timeout ? '等待响应超时(${task.timeoutSeconds}s)' : (error ?? '发送失败');
    task.onResult?.call(
      isSuccess: false,
      isTimeout: timeout,
      data: null,
      error: msg,
    );
    task.completer.completeError(Exception(msg));
  }

  /// 断连/销毁：取消所有任务
  void abort({String reason = '连接已断开'}) {
    while (_queue.isNotEmpty) {
      final task = _queue.removeFirst();
      task.timeoutTimer?.cancel();
      _fail(task, error: reason);
    }
    _awaitingResponse = null;
    _processing = false;
  }
}

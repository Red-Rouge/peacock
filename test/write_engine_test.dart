import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peacock/controller/ble/ble_exception.dart';
import 'package:peacock/controller/ble/write_engine.dart';

class FakeSink implements BleWriteSink {
  FakeSink({this.withResponseSupported = true, this.withoutResponseSupported = true});

  final bool withResponseSupported;
  final bool withoutResponseSupported;

  final List<List<int>> writes = <List<int>>[];
  final List<bool> modes = <bool>[];

  int failTimes = 0;
  Object? error;
  Completer<void>? gate;

  @override
  bool get canWriteWithResponse => withResponseSupported;

  @override
  bool get canWriteWithoutResponse => withoutResponseSupported;

  @override
  Future<void> write(List<int> data, {required bool withoutResponse}) async {
    final g = gate;
    if (g != null) await g.future;
    if (failTimes > 0) {
      failTimes--;
      throw error ?? Exception('write failed');
    }
    writes.add(List<int>.of(data));
    modes.add(withoutResponse);
  }
}

class LengthSensitiveSink implements BleWriteSink {
  LengthSensitiveSink({required this.limit});

  final int limit;
  final List<List<int>> writes = <List<int>>[];

  @override
  bool get canWriteWithResponse => true;

  @override
  bool get canWriteWithoutResponse => false;

  @override
  Future<void> write(List<int> data, {required bool withoutResponse}) async {
    if (data.length > limit) {
      throw Exception('value too long: ${data.length}');
    }
    writes.add(List<int>.of(data));
  }
}

WriteEngine buildEngine(
  BleWriteSink sink, {
  int mtu = 23,
  bool Function()? isConnected,
}) {
  return WriteEngine(
    mtuGetter: () => mtu,
    isConnected: isConnected ?? () => true,
    retryDelay: Duration.zero,
    fastGap: Duration.zero,
  )..sink = sink;
}

void main() {
  group('分片', () {
    test('按 MTU-3 分片且字节不丢', () async {
      final sink = FakeSink();
      final engine = buildEngine(sink, mtu: 23);
      final payload = List<int>.generate(45, (i) => i);

      await engine.send(payload);

      expect(sink.writes.map((e) => e.length).toList(), [20, 20, 5]);
      expect(sink.writes.expand((e) => e).toList(), payload);
    });

    test('MTU 变大后单包写完', () async {
      final sink = FakeSink();
      final engine = buildEngine(sink, mtu: 247);
      final payload = List<int>.filled(200, 7);

      await engine.send(payload);

      expect(sink.writes.length, 1);
      expect(sink.writes.single.length, 200);
    });

    test('sendFast 使用无响应写入', () async {
      final sink = FakeSink();
      final engine = buildEngine(sink);

      await engine.sendFast(List<int>.filled(30, 1));

      expect(sink.modes.toList(), everyElement(isTrue));
    });

    test('并发发送不会交错', () async {
      final sink = FakeSink();
      final engine = buildEngine(sink, mtu: 23);

      final a = engine.send(List<int>.filled(25, 1));
      final b = engine.send(List<int>.filled(25, 2));
      await Future.wait([a, b]);

      expect(sink.writes.map((e) => e.first).toList(), [1, 1, 2, 2]);
    });
  });

  group('应答匹配', () {
    test('收到通知即完成请求', () async {
      final sink = FakeSink();
      final engine = buildEngine(sink);

      final future = engine.sendAndAwait(<int>[1, 2, 3], timeoutSeconds: 2);
      await Future<void>.delayed(Duration.zero);
      engine.onIncoming(<int>[9, 9]);

      expect(await future, <int>[9, 9]);
    });

    test('无通知时按超时失败', () async {
      final sink = FakeSink();
      final engine = buildEngine(sink);

      await expectLater(
        engine.sendAndAwait(<int>[1], timeoutSeconds: 0),
        throwsA(isA<BleException>()
            .having((e) => e.code, 'code', BleErrorCode.responseTimeout)),
      );
    });

    test('主动上报不会被当成应答', () async {
      final sink = FakeSink();
      final engine = buildEngine(sink);
      final unsolicited = <List<int>>[];
      engine.onFrame = unsolicited.add;

      final future = engine.sendAndAwait(
        <int>[1],
        timeoutSeconds: 2,
        acceptFrame: (f) => f.isNotEmpty && f[0] == 0xAA,
      );
      await Future<void>.delayed(Duration.zero);

      engine.onIncoming(<int>[0x55, 1]);
      expect(unsolicited, <List<int>>[
        <int>[0x55, 1]
      ]);

      engine.onIncoming(<int>[0xAA, 2]);
      expect(await future, <int>[0xAA, 2]);
    });

    test('应答被拆成两条通知也能拼回完整帧', () async {
      final sink = FakeSink();
      final engine = buildEngine(sink);
      // 帧格式：[长度, ...载荷]
      engine.frameParser = (buffer) {
        if (buffer.length < 2) return FrameParseResult.none;
        final len = buffer[0];
        if (buffer.length < len + 1) return FrameParseResult.none;
        return FrameParseResult(<List<int>>[buffer.sublist(1, len + 1)], len + 1);
      };

      final future = engine.sendAndAwait(<int>[1], timeoutSeconds: 2);
      await Future<void>.delayed(Duration.zero);

      engine.onIncoming(<int>[3, 0xAA]);
      engine.onIncoming(<int>[0xBB, 0xCC]);

      expect(await future, <int>[0xAA, 0xBB, 0xCC]);
    });
  });

  group('可靠性与降级', () {
    test('写入失败会重试', () async {
      final sink = FakeSink()..failTimes = 1;
      final engine = buildEngine(sink);

      await engine.send(<int>[1, 2]);

      expect(sink.writes.single, <int>[1, 2]);
      expect(engine.retries, 1);
      expect(engine.failedWrites, 1);
    });

    test('值过长自动缩小分片', () async {
      final sink = LengthSensitiveSink(limit: 20);
      final engine = buildEngine(sink, mtu: 247);
      final payload = List<int>.generate(100, (i) => i);

      await engine.send(payload);

      expect(sink.writes.expand((e) => e).toList(), payload);
      expect(sink.writes.every((w) => w.length <= 20), isTrue);
    });

    test('通道未就绪直接失败', () async {
      final engine = WriteEngine(
        mtuGetter: () => 23,
        isConnected: () => true,
        retryDelay: Duration.zero,
        fastGap: Duration.zero,
      );

      await expectLater(
        engine.send(<int>[1]),
        throwsA(isA<BleException>()
            .having((e) => e.code, 'code', BleErrorCode.channelNotReady)),
      );
    });

    test('未连接时立即失败', () async {
      var connected = true;
      final engine = buildEngine(
        FakeSink(),
        isConnected: () => connected,
      );
      connected = false;

      await expectLater(
        engine.send(<int>[1]),
        throwsA(isA<BleException>()
            .having((e) => e.code, 'code', BleErrorCode.notConnected)),
      );
    });
  });

  group('abort', () {
    test('中断在途任务后仍能继续发送', () async {
      final sink = FakeSink();
      final gate = Completer<void>();
      sink.gate = gate;
      final engine = buildEngine(sink);

      final future = engine.send(<int>[1, 2, 3]);
      await Future<void>.delayed(Duration.zero);

      engine.abort(reason: '测试中断');
      gate.complete();
      sink.gate = null;

      await expectLater(
        future,
        throwsA(isA<BleException>()
            .having((e) => e.code, 'code', BleErrorCode.aborted)),
      );

      await engine.send(<int>[4]);
      expect(sink.writes.last, <int>[4]);
    });
  });

  group('自适应节拍与链路自愈', () {
    test('失败后放慢、成功后逐步恢复', () async {
      final sink = FakeSink()..failTimes = 1;
      final engine = buildEngine(sink);

      expect(engine.gapMs, 0);
      await engine.send(<int>[1]);
      final slowed = engine.gapMs;
      expect(slowed, greaterThan(0));

      for (var i = 0; i < 10; i++) {
        await engine.send(<int>[1]);
      }
      expect(engine.gapMs, lessThan(slowed));
      expect(engine.gapMs, 0);
    });

    test('连续整包失败触发链路自愈', () async {
      final sink = FakeSink()..failTimes = 9999;
      var recovered = 0;
      final engine = WriteEngine(
        mtuGetter: () => 23,
        isConnected: () => true,
        retryDelay: Duration.zero,
        fastGap: Duration.zero,
        recoveryThreshold: 3,
      )..sink = sink;
      engine.onLinkUnhealthy = () => recovered++;

      for (var i = 0; i < 3; i++) {
        await expectLater(engine.send(<int>[1]), throwsA(isA<BleException>()));
      }
      await Future<void>.delayed(Duration.zero);

      expect(recovered, 1);
      expect(engine.recoveries, 1);
      expect(engine.failStreak, 0);
    });

    test('断连类错误不重试、也不触发自愈', () async {
      final sink = FakeSink()..failTimes = 9999;
      var recovered = 0;
      final engine = WriteEngine(
        mtuGetter: () => 23,
        isConnected: () => true,
        retryDelay: Duration.zero,
        fastGap: Duration.zero,
        recoveryThreshold: 1,
      )..sink = sink;
      engine.onLinkUnhealthy = () => recovered++;
      sink.error = FlutterBluePlusException(
        ErrorPlatform.fbp,
        'writeCharacteristic',
        FbpErrorCode.deviceIsDisconnected.index,
        'device is not connected',
      );

      await expectLater(
        engine.send(<int>[1]),
        throwsA(isA<BleException>()
            .having((e) => e.code, 'code', BleErrorCode.notConnected)),
      );
      await Future<void>.delayed(Duration.zero);

      expect(recovered, 0);
      expect(engine.failedWrites, 1);
    });

    test('等待队列超上限直接拒绝', () async {
      final sink = FakeSink();
      final gate = Completer<void>();
      sink.gate = gate;
      final engine = WriteEngine(
        mtuGetter: () => 23,
        isConnected: () => true,
        retryDelay: Duration.zero,
        fastGap: Duration.zero,
        maxPending: 2,
      )..sink = sink;

      final f1 = engine.send(<int>[1]);
      final f2 = engine.send(<int>[2]);
      await expectLater(
        engine.send(<int>[3]),
        throwsA(isA<BleException>()
            .having((e) => e.code, 'code', BleErrorCode.queueFull)),
      );

      gate.complete();
      sink.gate = null;
      await Future.wait(<Future<void>>[f1, f2]);
      expect(sink.writes.length, 2);
    });
  });
}

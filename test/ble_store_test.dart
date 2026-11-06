import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:peacock/controller/ble/ble_store.dart';

void main() {
  test('已知设备 JSON 往返不丢字段', () {
    final device = KnownDevice(
      remoteId: 'AA:BB:CC:DD:EE:FF',
      name: 'ESP32S3_Echo',
      mtu: 200,
      binding: const ChannelBinding(
        write: CharRef(serviceUuid: 'svc', characteristicUuid: 'fff2'),
        writeWithout: CharRef(serviceUuid: 'svc', characteristicUuid: 'fff2'),
        notify: CharRef(serviceUuid: 'svc', characteristicUuid: 'fff1'),
      ),
      lastConnectedAt: DateTime.fromMillisecondsSinceEpoch(1700000000000),
    );

    final decoded = jsonDecode(jsonEncode(device.toJson()));
    final back = KnownDevice.fromJson(decoded);

    expect(back, isNotNull);
    expect(back!.remoteId, device.remoteId);
    expect(back.name, device.name);
    expect(back.mtu, 200);
    expect(back.autoConnect, isTrue);
    expect(back.binding!.write!.characteristicUuid, 'fff2');
    expect(back.binding!.notify!.serviceUuid, 'svc');
    expect(back.lastConnectedAt!.millisecondsSinceEpoch, 1700000000000);
  });

  test('脏数据不炸，返回 null', () {
    expect(KnownDevice.fromJson(null), isNull);
    expect(KnownDevice.fromJson(<String, Object?>{}), isNull);
    expect(KnownDevice.fromJson(<String, Object?>{'id': ''}), isNull);
    expect(ChannelBinding.fromJson('not a map'), isNull);
    expect(ChannelBinding.fromJson(<String, Object?>{}), isNull);
    expect(CharRef.fromJson(<String, Object?>{'s': 1, 'c': null}), isNull);
  });

  test('autoConnect 可持久化为 false（手动断开过）', () {
    const device = KnownDevice(remoteId: '11:22:33:44:55:66', autoConnect: false);
    final back = KnownDevice.fromJson(jsonDecode(jsonEncode(device.toJson())))!;
    expect(back.autoConnect, isFalse);
  });
}

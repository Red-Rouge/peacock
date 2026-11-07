import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:peacock/controller/ble/bluetooth_device.dart';
import 'package:peacock/protocol/ble_protocol.dart';
import 'package:peacock/protocol/esp32_echo/esp32_echo_protocol.dart';
import 'package:peacock/protocol/lightsaber/lightsaber_protocol.dart';

class ProtocolRegistry {
  static final List<ProtocolEntry> _entries = <ProtocolEntry>[];
  static bool _defaultsRegistered = false;

  /// 内置设备协议清单
  static final List<ProtocolEntry> _defaults = <ProtocolEntry>[
    ProtocolEntry(
      id: LightsaberProtocol.protocolId,
      matches: LightsaberProtocol.matchesServices,
      create: LightsaberProtocol.new,
    ),
    ProtocolEntry(
      id: Esp32EchoProtocol.protocolId,
      matches: Esp32EchoProtocol.matchesServices,
      create: Esp32EchoProtocol.new,
    ),
  ];

  static void register(ProtocolEntry entry) => _entries.add(entry);

  static List<String> get registeredIds =>
      _entries.map((entry) => entry.id).toList();

  static void ensureDefaults() {
    if (_defaultsRegistered) return;
    _defaultsRegistered = true;
    for (final entry in _defaults) {
      register(entry);
    }
  }

  /// 按服务列表挑协议；认不出来返回 null（交给通用收发界面）
  static BleProtocol? resolve(
    DeviceController device,
    List<BluetoothService> services,
  ) {
    ensureDefaults();
    for (final entry in _entries) {
      if (entry.matches(services)) return entry.create(device);
    }
    return null;
  }
}

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:peacock/protocol/ble_protocol.dart';
import 'package:peacock/protocol/esp32_echo/esp32_echo_protocol.dart';
import 'package:peacock/protocol/lightsaber/lightsaber_protocol.dart';
import 'package:peacock/protocol/little_peacock/little_peacock_protocol.dart';
import 'package:peacock/protocol/rgb_peacock/rgb_peacock_protocol.dart';

/// 协议注册表：登记每类设备的「指纹」与工厂。
///
/// 识别顺序（谁调用谁负责）：
/// 1. **用户手动指定**（`ProtocolBindingStore` 里 remoteId → protocolId）
/// 2. **GATT 指纹**：[matchByFingerprint]
/// 3. 都不中 → null（交给通用收发界面）
///
/// 每次创建都新建实例 —— 协议实例跟着会话走，
/// 共享实例会让多台设备的状态和回调互相串台。
///
/// ## 新增一个设备协议
///
/// 1. 建目录 `lib/protocol/<设备>/`，写两个文件：
///    - `<设备>_frame.dart`：纯帧构造（静态方法，无 IO）
///    - `<设备>_protocol.dart`：继承 [BleProtocol]，实现 `bootstrap()` 与业务命令
/// 2. 在下面的 [_defaults] 里加一行 `ProtocolEntry`
class ProtocolRegistry {
  static final List<ProtocolEntry> _entries = <ProtocolEntry>[];
  static bool _defaultsRegistered = false;

  /// 内置设备协议清单
  static final List<ProtocolEntry> _defaults = <ProtocolEntry>[
    ProtocolEntry(
      id: LightsaberProtocol.protocolId,
      name: '光剑',
      matches: LightsaberProtocol.matchesServices,
      create: LightsaberProtocol.new,
    ),
    ProtocolEntry(
      id: Esp32EchoProtocol.protocolId,
      name: 'ESP32 测试设备',
      matches: Esp32EchoProtocol.matchesServices,
      create: Esp32EchoProtocol.new,
      validateManual: false,
    ),
    ProtocolEntry(
      id: LittlePeacockProtocol.protocolId,
      name: '小孔雀',
      matches: LittlePeacockProtocol.matchesServices,
      create: LittlePeacockProtocol.new,
    ),
    ProtocolEntry(
      id: RgbPeacockProtocol.protocolId,
      name: 'RGB孔雀',
      matches: RgbPeacockProtocol.matchesServices,
      create: RgbPeacockProtocol.new,
    ),
  ];

  static void register(ProtocolEntry entry) => _entries.add(entry);

  /// 全部已注册协议（界面做「手动指定」选项用）
  static List<ProtocolEntry> get entries {
    ensureDefaults();
    return List<ProtocolEntry>.unmodifiable(_entries);
  }

  static List<String> get registeredIds =>
      entries.map((entry) => entry.id).toList();

  static ProtocolEntry? entryById(String? id) {
    if (id == null) return null;
    ensureDefaults();
    for (final entry in _entries) {
      if (entry.id == id) return entry;
    }
    return null;
  }

  static void ensureDefaults() {
    if (_defaultsRegistered) return;
    _defaultsRegistered = true;
    for (final entry in _defaults) {
      register(entry);
    }
  }

  /// 按 GATT 服务表做指纹匹配；认不出来返回 null
  static ProtocolEntry? matchByFingerprint(List<BluetoothService> services) {
    ensureDefaults();
    for (final entry in _entries) {
      if (entry.matches(services)) return entry;
    }
    return null;
  }
}

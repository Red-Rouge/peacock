import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 一个通道特征值的位置（用 UUID 字符串存储，便于持久化）。
class CharRef {
  const CharRef({
    required this.serviceUuid,
    required this.characteristicUuid,
    this.instanceId = 0,
  });

  static CharRef? fromJson(Object? json) {
    if (json is! Map) return null;
    final service = json['s'];
    final chr = json['c'];
    if (service is! String || chr is! String) return null;
    return CharRef(
      serviceUuid: service,
      characteristicUuid: chr,
      instanceId: json['i'] is int ? json['i'] as int : 0,
    );
  }

  /// 128 位 UUID 小写字符串
  final String serviceUuid;
  final String characteristicUuid;
  final int instanceId;

  Map<String, Object?> toJson() => {
        's': serviceUuid,
        'c': characteristicUuid,
        'i': instanceId,
      };
}

/// 已绑定的写/通知通道，重连后可据此自动重绑。
class ChannelBinding {
  const ChannelBinding({this.write, this.writeWithout, this.notify});

  static ChannelBinding? fromJson(Object? json) {
    if (json is! Map) return null;
    final binding = ChannelBinding(
      write: CharRef.fromJson(json['w']),
      writeWithout: CharRef.fromJson(json['wn']),
      notify: CharRef.fromJson(json['n']),
    );
    if (binding.write == null &&
        binding.writeWithout == null &&
        binding.notify == null) {
      return null;
    }
    return binding;
  }

  final CharRef? write;
  final CharRef? writeWithout;
  final CharRef? notify;

  Map<String, Object?> toJson() => {
        'w': write?.toJson(),
        'wn': writeWithout?.toJson(),
        'n': notify?.toJson(),
      };
}

/// 一台已知设备（连过一次就会记住）。
class KnownDevice {
  const KnownDevice({
    required this.remoteId,
    this.name = '',
    this.mtu,
    this.binding,
    this.lastConnectedAt,
    this.autoConnect = true,
  });

  static KnownDevice? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    if (id is! String || id.isEmpty) return null;
    return KnownDevice(
      remoteId: id,
      name: json['n'] is String ? json['n'] as String : '',
      mtu: json['m'] is int ? json['m'] as int : null,
      binding: ChannelBinding.fromJson(json['b']),
      lastConnectedAt: json['t'] is int
          ? DateTime.fromMillisecondsSinceEpoch(json['t'] as int)
          : null,
      autoConnect: json['a'] is bool ? json['a'] as bool : true,
    );
  }

  final String remoteId;
  final String name;
  final int? mtu;
  final ChannelBinding? binding;
  final DateTime? lastConnectedAt;

  /// 下次启动是否自动重连（手动断开后置 false）
  final bool autoConnect;

  KnownDevice copyWith({
    String? name,
    int? mtu,
    ChannelBinding? binding,
    DateTime? lastConnectedAt,
    bool? autoConnect,
  }) {
    return KnownDevice(
      remoteId: remoteId,
      name: name ?? this.name,
      mtu: mtu ?? this.mtu,
      binding: binding ?? this.binding,
      lastConnectedAt: lastConnectedAt ?? this.lastConnectedAt,
      autoConnect: autoConnect ?? this.autoConnect,
    );
  }

  Map<String, Object?> toJson() => {
        'id': remoteId,
        'n': name,
        'm': mtu,
        'b': binding?.toJson(),
        't': lastConnectedAt?.millisecondsSinceEpoch,
        'a': autoConnect,
      };
}

/// 已知设备仓储：落盘到 SharedPreferences，
/// 冷启动/重启后用它自动重连（清应用数据才会丢）。
class BleStore {
  BleStore._();

  static final BleStore instance = BleStore._();

  static const String _prefsKey = 'ble_known_devices_v1';

  final List<KnownDevice> _devices = <KnownDevice>[];
  bool _loaded = false;

  List<KnownDevice> get devices => List<KnownDevice>.unmodifiable(_devices);

  KnownDevice? find(String remoteId) {
    for (final d in _devices) {
      if (d.remoteId == remoteId) return d;
    }
    return null;
  }

  Future<void> load({bool force = false}) async {
    if (_loaded && !force) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) return;
      final list = jsonDecode(raw);
      if (list is! List) return;
      _devices
        ..clear()
        ..addAll(list.map(KnownDevice.fromJson).whereType<KnownDevice>());
    } catch (_) {
      // 存储损坏时忽略，不阻塞蓝牙功能
    }
  }

  Future<void> upsert(KnownDevice device) async {
    await load(); // 防止未经 load 就写，把已保存的其他设备覆盖掉
    final index = _devices.indexWhere((d) => d.remoteId == device.remoteId);
    if (index >= 0) {
      _devices[index] = device;
    } else {
      _devices.add(device);
    }
    await _flush();
  }

  Future<void> remove(String remoteId) async {
    await load();
    final before = _devices.length;
    _devices.removeWhere((d) => d.remoteId == remoteId);
    if (_devices.length != before) await _flush();
  }

  Future<void> clear() async {
    await load();
    _devices.clear();
    await _flush();
  }

  Future<void> _flush() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = jsonEncode(_devices.map((d) => d.toJson()).toList());
      await prefs.setString(_prefsKey, raw);
    } catch (_) {
      // 落盘失败不影响当前连接
    }
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:peacock/controller/ble/ble_exception.dart';
import 'package:peacock/protocol/ble_protocol.dart';
import 'package:peacock/protocol/color_device.dart';
import 'package:peacock/protocol/lightsaber/lightsaber_frame.dart';
import 'package:peacock/protocol/lightsaber/lightsaber_panel.dart';
import 'package:peacock/utils/ble_log.dart';

/// 光剑协议（移植自 ll_controller_2 的 LED 控制器协议）。
///
/// 通道：
/// ```
/// service   4fafc201-…        身份识别
/// write     4fafc201-758b-…   有响应：颜色 / 校准帧
/// notify    4fafc201-758c-…   接收
/// writeWNR  4fafc201-758d-…   无响应：实时亮度帧
/// ```
class LightsaberProtocol extends BleProtocol implements ColorDevice {
  LightsaberProtocol(super.device);

  static const String protocolId = 'lightsaber_v1';

  static const String servicePrefix = '4fafc201';
  static const String writePrefix = '4fafc201-758b';
  static const String notifyPrefix = '4fafc201-758c';
  static const String writeNoResponsePrefix = '4fafc201-758d';

  @override
  String get id => protocolId;

  @override
  String get displayName => '光剑';

  @override
  Widget? buildPanel(BuildContext context) => LightsaberPanel(device: device);

  // ---------------- 绑定 ----------------

  static bool matchesServices(List<BluetoothService> services) =>
      services.any((s) => _uuid(s.serviceUuid).startsWith(servicePrefix));

  @override
  Future<void> bootstrap({List<BluetoothService>? services}) async {
    final list = services ?? await device.device.discoverServices();

    BluetoothCharacteristic? find(
      String prefix, {
      bool write = false,
      bool writeWithout = false,
      bool notify = false,
    }) {
      for (final service in list) {
        for (final c in service.characteristics) {
          if (!_uuid(c.characteristicUuid).startsWith(prefix)) continue;
          final p = c.properties;
          if (write && (p.write || p.writeWithoutResponse)) return c;
          if (writeWithout && p.writeWithoutResponse) return c;
          if (notify && (p.notify || p.indicate)) return c;
        }
      }
      return null;
    }

    final write = find(writePrefix, write: true);
    final notify = find(notifyPrefix, notify: true);
    final withoutResponse = find(writeNoResponsePrefix, writeWithout: true);

    _log(
      '特征: ${list.expand((s) => s.characteristics).map((c) => c.characteristicUuid.str).join(' | ')}',
    );

    if (write == null) {
      throw BleException(
        BleErrorCode.channelNotReady,
        '未找到写入特征($writePrefix)，现有: ${_summary(list)}',
      );
    }
    if (notify == null) {
      throw BleException(
        BleErrorCode.channelNotReady,
        '未找到通知特征($notifyPrefix)，现有: ${_summary(list)}',
      );
    }

    await device.attachChannels(
      write: write,
      writeWithout: withoutResponse,
      notify: notify,
      remember: true,
    );
    _log('通道已绑定');
  }

  static String _summary(List<BluetoothService> services) => services
      .expand((s) => s.characteristics)
      .map((c) => c.characteristicUuid.str)
      .join(' | ');

  static String _uuid(Guid guid) => guid.str128.toLowerCase();

  // ---------------- 业务命令 ----------------

  /// 单色（主灯 / 从灯）
  Future<void> setColor(
    Color color, {
    bool main = true,
    int onTime = 0,
    int offTime = 0,
  }) {
    return device.send(
      LightsaberFrame.color(
        color,
        main: main,
        onTime: onTime,
        offTime: offTime,
      ),
    );
  }

  /// [ColorDevice]：把某个成员的颜色打到主灯上
  @override
  Future<void> applyColor(Color color) => setColor(color);

  /// [ColorDevice]：置黑（关灯）
  @override
  Future<void> clear() => setColor(Colors.black);

  /// 多色闪烁；时间为 0 时退化为单色帧（与源项目一致）
  Future<void> setColors(
    List<Color> colors, {
    bool main = true,
    int onTime = 0,
    int offTime = 0,
  }) {
    if (colors.isEmpty) {
      throw const BleException(BleErrorCode.emptyPayload, '颜色列表为空');
    }
    if (onTime == 0 || offTime == 0) {
      return setColor(colors.first, main: main);
    }
    return device.send(
      LightsaberFrame.multiColor(
        colors,
        main: main,
        onTime: onTime,
        offTime: offTime,
      ),
    );
  }

  /// 校准（gamma / ratio / offset）
  Future<void> calibrate({
    required bool main,
    required double gammaR,
    required double gammaG,
    required double gammaB,
    required double ratioR,
    required double ratioG,
    required double ratioB,
    double offset = 0,
  }) {
    return device.send(
      LightsaberFrame.calibrate(
        main: main,
        gammaR: gammaR,
        gammaG: gammaG,
        gammaB: gammaB,
        ratioR: ratioR,
        ratioG: ratioG,
        ratioB: ratioB,
        offset: offset,
      ),
    );
  }

  /// 实时亮度跟随（无响应写入，高频发送用）
  Future<void> sendRealtime(Color color, double brightness) {
    return device.sendFast(LightsaberFrame.realtime(color, brightness));
  }

  // ------------- 渐变（源项目没有硬件渐变指令，靠定时器逐帧发变暗的单色帧） -------------

  static const List<double> _gradientSteps = <double>[
    0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1.0, //
    0.9, 0.8, 0.7, 0.6, 0.5, 0.4, 0.3, 0.2,
  ];

  Timer? _gradientTimer;

  bool get isGradating => _gradientTimer != null;

  void startGradient(
    Color color, {
    bool main = true,
    Duration period = const Duration(milliseconds: 200),
  }) {
    stopGradient();
    var index = 0;
    _gradientTimer = Timer.periodic(period, (_) async {
      try {
        await setColor(
          LightsaberFrame.dim(color, _gradientSteps[index]),
          main: main,
        );
        index = (index + 1) % _gradientSteps.length;
      } catch (e) {
        stopGradient();
        onError?.call(e);
      }
    });
  }

  void stopGradient() {
    _gradientTimer?.cancel();
    _gradientTimer = null;
  }

  @override
  void dispose() {
    stopGradient();
  }

  static void _log(String msg) => BleLog.log('光剑协议', msg);
}

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:peacock/controller/ble/ble_exception.dart';
import 'package:peacock/protocol/ble_protocol.dart';
import 'package:peacock/protocol/color_device.dart';
import 'package:peacock/protocol/lightsaber/lightsaber_console_controller.dart';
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
    final frame = LightsaberFrame.color(
      color,
      main: main,
      onTime: onTime,
      offTime: offTime,
    );
    _log(
      '发送 单色 main=$main on=$onTime off=$offTime: ${LightsaberFrame.hex(frame)}',
    );
    return device.send(frame);
  }

  /// 控制台（主灯 / 预览灯等）状态，按设备缓存
  LightsaberConsoleController get console =>
      LightsaberConsoleController.of(device.device.remoteId.str);

  /// [ColorDevice]：只有「多色 + 闪烁/呼吸」才拒绝点头像的单色指令。
  /// 多色 + 常亮其实等价于单色（帧会退化成第一色），所以照常接受。
  @override
  bool get acceptsSingleColor {
    final console = this.console;
    if (console.colorMode.value == LightsaberColorMode.single) return true;
    return console.effect.value == LightsaberEffect.steady;
  }

  /// [ColorDevice]：点头像时按控制台的「主灯/预览灯 + 灯效 + 亮度」发送。
  /// 闪烁要带上时间参数，呼吸要开渐变，否则会把当前效果覆盖成常亮。
  @override
  Future<void> applyColor(Color color) {
    final c = console;
    final dimmed = LightsaberFrame.dim(color, c.brightness.value);
    final main = c.mainLight.value;

    switch (c.effect.value) {
      case LightsaberEffect.steady:
        stopGradient();
        return setColor(dimmed, main: main);

      case LightsaberEffect.flash:
        stopGradient();
        return setColor(
          dimmed,
          main: main,
          onTime: c.onTime.value,
          offTime: c.offTime.value,
        );

      case LightsaberEffect.breath:
        breathe(
          <Color>[dimmed],
          main: main,
          periodMs: c.breathPeriod.value,
          curve: c.breathCurve.value,
        );
        return Future<void>.value();
    }
  }

  /// [ColorDevice]：置黑（同样按当前选择的那盏灯）
  @override
  Future<void> clear() {
    stopGradient();
    return setColor(Colors.black, main: console.mainLight.value);
  }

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
    final frame = LightsaberFrame.multiColor(
      colors,
      main: main,
      onTime: onTime,
      offTime: offTime,
    );
    _log(
      '发送 多色 ${colors.length} 色 main=$main on=$onTime off=$offTime: '
      '${LightsaberFrame.hex(frame)}',
    );
    return device.send(frame);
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

  // ------------- 呼吸（设备没有硬件渐变，靠高频逐帧发变暗的单色帧） -------------

  Timer? _gradientTimer;

  bool get isGradating => _gradientTimer != null;

  /// 呼吸效果：余弦曲线 + gamma 校正 + 无响应写入（约 25~30fps）。
  ///
  /// 单色直接调用；多色用 [breathe] 传颜色列表。
  void startGradient(
    Color color, {
    bool main = true,
    int periodMs = 2000,
    double minBrightness = 0.12,
  }) {
    breathe(
      <Color>[color],
      main: main,
      periodMs: periodMs,
      minBrightness: minBrightness,
    );
  }

  /// 多色呼吸：每个颜色各走一遍完整的呼吸斜坡，然后轮到下一个。
  ///
  /// 设备不支持「一帧多色 + 亮度」，所以只能逐色渐变（与 ll_controller_2 一致）。
  void breathe(
    List<Color> colors, {
    bool main = true,
    int periodMs = 2000,
    double minBrightness = 0.12,
    LightsaberBreathCurve curve = LightsaberBreathCurve.smooth,
  }) {
    stopGradient();
    if (colors.isEmpty) return;

    final period = periodMs.clamp(300, 20000);
    final steps = (period / 40).round().clamp(8, 500);
    final stepMs = (period / steps).round().clamp(20, 250);
    final floor = minBrightness.clamp(0.0, 0.9);
    final bases = colors.map(LightsaberFrame.rgbOf).toList();

    var colorIndex = 0;
    var index = 0;
    var last = const <int>[];

    _gradientTimer = Timer.periodic(Duration(milliseconds: stepMs), (_) {
      try {
        final base = bases[colorIndex];
        final wave = _waveOf(curve, index / steps);
        final level = floor + (1 - floor) * math.pow(wave, 1 / 2.2);

        index++;
        if (index >= steps) {
          index = 0;
          colorIndex = (colorIndex + 1) % bases.length;
        }

        final rgb = <int>[
          (base[0] * level).round().clamp(0, 255),
          (base[1] * level).round().clamp(0, 255),
          (base[2] * level).round().clamp(0, 255),
        ];
        if (last.length == 3 &&
            rgb[0] == last[0] &&
            rgb[1] == last[1] &&
            rgb[2] == last[2]) {
          return;
        }
        last = rgb;

        final frame = LightsaberFrame.color(
          Color.fromARGB(255, rgb[0], rgb[1], rgb[2]),
          main: main,
        );
        device.sendFast(frame).catchError((Object e) {
          stopGradient();
          onError?.call(e);
        });
      } catch (e) {
        stopGradient();
        onError?.call(e);
      }
    });
  }

  /// 不同呼吸曲线的波形函数，输入相位 0~1，输出 0~1
  static double _waveOf(LightsaberBreathCurve curve, double phase) {
    final p = phase.clamp(0.0, 1.0);
    switch (curve) {
      case LightsaberBreathCurve.smooth:
        return 0.5 - 0.5 * math.cos(2 * math.pi * p);

      case LightsaberBreathCurve.heartbeat:
        // 快起慢落：前 12% 冲到顶，然后平方衰减
        if (p < 0.12) return p / 0.12;
        final t = (p - 0.12) / 0.88;
        return math.pow(1 - t, 2.0).toDouble();

      case LightsaberBreathCurve.pulse:
        // 窄脉冲：中间一个尖峰，两侧迅速回落
        return math.pow(math.sin(math.pi * p), 6).toDouble();

      case LightsaberBreathCurve.step:
        // 阶梯：把平滑曲线量化成 5 档，硬切换
        final smooth = 0.5 - 0.5 * math.cos(2 * math.pi * p);
        return (smooth * 4).round() / 4;

      case LightsaberBreathCurve.doublePeak:
        // 双峰：一个周期内呼吸两次
        return 0.5 - 0.5 * math.cos(4 * math.pi * p);
    }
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

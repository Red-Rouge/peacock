import 'package:flutter/material.dart';

/// 光剑协议的帧构造（纯函数、无 IO，方便单测）。
///
/// 控制帧（8 字节头 + 可选载荷，无校验）：
/// ```
/// A0 | opHi opLo | p1 p2 p3 p4 | len | payload...
/// ```
///
/// 实时帧（带 CRC）：
/// ```
/// 55 AA 10 00 03 | R G B | crcLo crcHi
/// ```
class LightsaberFrame {
  static const int header = 0xA0;
  static const int realtimeHeader = 0x55;
  static const int realtimeType = 0xAA;

  // 操作码（移植自 ll_controller_2 的 writeColor 分支）
  static const int opColorSlave = 0x0000; // 非主灯，单色，不带时间
  static const int opColorSlaveTimed = 0x0001; // 非主灯，单色，带时间
  static const int opColorSlaveMulti = 0x0002; // 非主灯，多色，带时间
  static const int opColorMain = 0x0003; // 主灯，单色，不带时间
  static const int opColorMainTimed = 0x0004; // 主灯，单色，带时间
  static const int opColorMainMulti = 0x0005; // 主灯，多色，带时间
  static const int opCalibrateSlave = 0x0100;
  static const int opCalibrateMain = 0x0101;

  /// `A0 | op | p1..p4 | len | payload`
  static List<int> assemble({
    required int operateCode,
    int p1 = 0x00,
    int p2 = 0x00,
    int p3 = 0x00,
    int p4 = 0x00,
    List<int>? payload,
  }) {
    final data = payload ?? const <int>[];
    return <int>[
      header,
      (operateCode >> 8) & 0xFF,
      operateCode & 0xFF,
      p1 & 0xFF,
      p2 & 0xFF,
      p3 & 0xFF,
      p4 & 0xFF,
      data.length & 0xFF,
      ...data,
    ];
  }

  /// 单色帧。[onTime] 非 0 时补 on/off 两个大端 u16。
  static List<int> color(
    Color color, {
    bool main = true,
    int onTime = 0,
    int offTime = 0,
  }) {
    final timed = onTime != 0 && !isBlack(color);
    final op = timed
        ? (main ? opColorMainTimed : opColorSlaveTimed)
        : (main ? opColorMain : opColorSlave);

    final payload = <int>[...rgbOf(color)];
    if (timed) {
      payload
        ..addAll(u16(onTime))
        ..addAll(u16(offTime));
    }
    return assemble(operateCode: op, payload: payload);
  }

  /// 多色帧：`count | (R G B onHi onLo offHi offLo) * count`
  static List<int> multiColor(
    List<Color> colors, {
    bool main = true,
    required int onTime,
    required int offTime,
  }) {
    final payload = <int>[colors.length & 0xFF];
    for (final color in colors) {
      payload
        ..addAll(rgbOf(color))
        ..addAll(u16(onTime))
        ..addAll(u16(offTime));
    }
    return assemble(
      operateCode: main ? opColorMainMulti : opColorSlaveMulti,
      payload: payload,
    );
  }

  /// 校准帧：gamma(RGB) + ratio(RGB) + offset，各 2 字节大端。
  static List<int> calibrate({
    required bool main,
    required double gammaR,
    required double gammaG,
    required double gammaB,
    required double ratioR,
    required double ratioG,
    required double ratioB,
    double offset = 0,
  }) {
    int gamma(double v) => ((v - 1.0) / 4.0 * 65535.0).round().clamp(0, 65535);
    int ratio(double v) => (v / 2.0 * 65535.0).round().clamp(0, 65535);
    final offsetValue = offset.round().clamp(-8192, 8192) + 8192;

    final payload = <int>[
      ...u16(gamma(gammaR)),
      ...u16(gamma(gammaG)),
      ...u16(gamma(gammaB)),
      ...u16(ratio(ratioR)),
      ...u16(ratio(ratioG)),
      ...u16(ratio(ratioB)),
      ...u16(offsetValue),
    ];
    return assemble(
      operateCode: main ? opCalibrateMain : opCalibrateSlave,
      payload: payload,
    );
  }

  /// 实时帧：`55 AA 10 00 03 | R G B | crcLo crcHi`
  static List<int> realtime(Color color, double brightness) {
    final frame = <int>[
      realtimeHeader,
      realtimeType,
      0x10,
      0x00,
      0x03,
      ...rgbOf(dim(color, brightness)),
    ];
    return <int>[...frame, ...crc16(frame)];
  }

  /// CRC16-Modbus（低字节在前）
  static List<int> crc16(List<int> data) {
    var crc = 0xFFFF;
    for (final byte in data) {
      crc ^= byte;
      for (var i = 0; i < 8; i++) {
        crc = (crc & 0x0001) != 0 ? (crc >> 1) ^ 0xA001 : crc >> 1;
      }
    }
    return <int>[crc & 0xFF, (crc >> 8) & 0xFF];
  }

  static List<int> rgbOf(Color color) => <int>[
    (color.r * 255.0).round().clamp(0, 255),
    (color.g * 255.0).round().clamp(0, 255),
    (color.b * 255.0).round().clamp(0, 255),
  ];

  static List<int> u16(int value) => <int>[
    (value >> 8) & 0xFF,
    value & 0xFF,
  ];

  static bool isBlack(Color color) {
    final rgb = rgbOf(color);
    return rgb[0] == 0 && rgb[1] == 0 && rgb[2] == 0;
  }

  static Color dim(Color color, double brightness) {
    final b = brightness.clamp(0.0, 1.0);
    return Color.fromARGB(
      255,
      (color.r * 255 * b).round().clamp(0, 255),
      (color.g * 255 * b).round().clamp(0, 255),
      (color.b * 255 * b).round().clamp(0, 255),
    );
  }
}

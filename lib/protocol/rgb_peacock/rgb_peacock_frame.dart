import 'dart:typed_data';

import 'package:flutter/material.dart';

/// RGB 孔雀
///
/// 帧结构：
/// ```
/// 7B  FF  opLo  params...  [FF 占位补齐]  BF
/// ```
/// - 需要 8 字节体的指令（开关/亮度/速度/效果/方向）补到 8 字节
/// - 颜色类指令补到 7 字节
class RgbPeacockFrame {
  static const int frameHeader = 0x7B;
  static const int frameTail = 0xBF;
  static const int opHigh = 0xFF;

  static Uint8List _assemble({
    required int opLow8,
    List<int> params = const <int>[],
    bool needExtraFF = false,
  }) {
    final data = <int>[frameHeader, opHigh, opLow8, ...params];
    final target = needExtraFF ? 8 : 7;
    while (data.length < target) {
      data.add(0xFF);
    }
    data.add(frameTail);
    return Uint8List.fromList(data);
  }

  /// 开机 / 关机
  static Uint8List turnOn() =>
      _assemble(opLow8: 0x04, params: [0x01], needExtraFF: true);

  static Uint8List turnOff() =>
      _assemble(opLow8: 0x04, params: [0x00], needExtraFF: true);

  /// 灯珠数量 + RGB 顺序
  static Uint8List pixelCount(int count, RgbOrder order) {
    final value = count.clamp(0, 1024);
    return _assemble(
      opLow8: 0x05,
      params: [0x04, (value >> 8) & 0xFF, value & 0xFF, order.code],
    );
  }

  /// 单色
  static Uint8List color(Color color) => _assemble(
    opLow8: 0x07,
    params: rgbOf(color),
  );

  /// 自定义色库：添加某个 index 的颜色
  static Uint8List addCustomColor(int index, Color color) => _assemble(
    opLow8: 0x07,
    params: [...rgbOf(color), 0x01, (index.clamp(0, 0xFF) + 1) & 0xFF],
  );

  /// 自定义色库：删除某个 index
  static Uint8List deleteCustomColor(int index) => _assemble(
    opLow8: 0x07,
    params: [0x00, 0x00, 0x00, 0x02, (index.clamp(0, 0xFF) + 1) & 0xFF],
  );

  /// 亮度：1 ~ 8292
  static Uint8List brightness(int value) {
    final v = value.clamp(1, 8292);
    return _assemble(
      opLow8: 0x01,
      params: [(v >> 8) & 0xFF, v & 0xFF, 0x00],
      needExtraFF: true,
    );
  }

  /// 速度：1 ~ 100
  static Uint8List speed(int value) => _assemble(
    opLow8: 0x02,
    params: [value.clamp(1, 100), 0x00],
    needExtraFF: true,
  );

  /// 灯效
  static Uint8List effect(RgbPeacockEffect effect) => _assemble(
    opLow8: 0x13,
    params: [effect.code],
    needExtraFF: true,
  );

  /// 方向
  static Uint8List direction(bool forward) => _assemble(
    opLow8: 0x0D,
    params: [forward ? 0x00 : 0x01],
    needExtraFF: true,
  );

  static List<int> rgbOf(Color color) => <int>[
    (color.r * 255.0).round().clamp(0, 255),
    (color.g * 255.0).round().clamp(0, 255),
    (color.b * 255.0).round().clamp(0, 255),
  ];

  static String hex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ').toUpperCase();
}

/// 灯效码（0x00 ~ 0x07）
enum RgbPeacockEffect {
  gradient(0x00, '渐变'),
  trail(0x01, '拖尾'),
  flowing(0x02, '流水'),
  followLight(0x03, '追光'),
  stack(0x04, '堆积'),
  curtain(0x05, '拉幕'),
  breathe(0x06, '呼吸'),
  runningHorse(0x07, '跑马');

  const RgbPeacockEffect(this.code, this.label);

  final int code;
  final String label;
}

/// 颜色顺序（写入 0x05 指令的第四个参数）
enum RgbOrder {
  rgb(0x01, 'RGB'),
  rbg(0x02, 'RBG'),
  grb(0x03, 'GRB'),
  gbr(0x04, 'GBR'),
  brg(0x05, 'BRG'),
  bgr(0x06, 'BGR'),
  rgbw(0x07, 'RGBW'),
  rbgw(0x08, 'RBGW'),
  grbw(0x09, 'GRBW'),
  gbrw(0x0A, 'GBRW'),
  brgw(0x0B, 'BRGW'),
  bgrw(0x0C, 'BGRW');

  const RgbOrder(this.code, this.label);

  final int code;
  final String label;
}

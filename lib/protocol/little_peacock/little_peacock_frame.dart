import 'package:flutter/material.dart';
import 'package:peacock/controller/ble/write_engine.dart';

class LittlePeacockFrame {
  static const int header1 = 0x55;
  static const int header2 = 0xAA;

  // 写指令码
  static const int cmdBrightness = 0x0000; // 亮度 0~100
  static const int cmdSingleColor = 0x0010; // 单色
  static const int cmdDynamicColor = 0x0020; // 动态色
  static const int cmdVerticalColor = 0x0021; // 垂直动态色
  static const int cmdHorizontalColor = 0x0022; // 水平动态色
  static const int cmdCustomEffect = 0x002E; // 自定义效果
  static const int cmdStartBuffer = 0x002F; // 启动缓存区效果
  static const int cmdSaveEffect = 0x0070; // 保存当前光效
  static const int cmdSaveBrightness = 0x0071; // 保存亮度
  static const int cmdPowerOff = 0x0080; // 关机

  // 查询指令码
  static const int queryBattery = 0x8000; // 电池电压
  static const int queryCharge = 0x8001; // 充电状态
  static const int queryStatus = 0x8002; // 系统状态

  /// 组装一帧
  static List<int> build(int command, List<int> data) {
    final frame = <int>[
      header1,
      header2,
      (command >> 8) & 0xFF,
      command & 0xFF,
      data.length & 0xFF,
      ...data,
    ];
    final crc = crc16(frame);
    return <int>[...frame, crc & 0xFF, (crc >> 8) & 0xFF];
  }

  static List<int> singleColor(Color color) =>
      build(cmdSingleColor, rgb(color));

  static List<int> brightness(int percent) =>
      build(cmdBrightness, <int>[percent.clamp(0, 100)]);

  /// 动态色：`count | (R G B on off) * count`，时间单位 10ms，0~100
  static List<int> dynamicColor(
    List<Color> colors, {
    int onTimeMs = 1000,
    int offTimeMs = 1000,
  }) {
    final on = (onTimeMs / 10).floor().clamp(0, 100);
    final off = (offTimeMs / 10).floor().clamp(0, 100);
    final data = <int>[colors.length & 0xFF];
    for (final color in colors) {
      data
        ..addAll(rgb(color))
        ..add(on)
        ..add(off);
    }
    return build(cmdDynamicColor, data);
  }

  static List<int> powerOff() => build(cmdPowerOff, const <int>[0x00]);

  /// 分组色块（纵向 7 色一组 / 横向 12 色一组），不足补黑
  static List<int> groupedColor(
    List<Color> colors, {
    required int group,
    required int command,
    int onTimeMs = 1000,
    int offTimeMs = 1000,
  }) {
    final padded = <Color>[...colors];
    final pad = (group - padded.length % group) % group;
    padded.addAll(List<Color>.filled(pad, Colors.black));

    final on = (onTimeMs / 10).floor().clamp(0, 255);
    final off = (offTimeMs / 10).floor().clamp(0, 255);

    final data = <int>[padded.length ~/ group];
    for (var i = 0; i < padded.length; i += group) {
      for (final color in padded.sublist(i, i + group)) {
        data.addAll(rgb(color));
      }
      data
        ..add(on)
        ..add(off);
    }
    return build(command, data);
  }

  static List<int> verticalColor(
    List<Color> colors, {
    int onTimeMs = 1000,
    int offTimeMs = 1000,
  }) => groupedColor(
    colors,
    group: 7,
    command: cmdVerticalColor,
    onTimeMs: onTimeMs,
    offTimeMs: offTimeMs,
  );

  /// 多帧纵向色块：每帧 7 组颜色 + 亮/灭时间，设备按帧循环
  static List<int> verticalFrames(
    List<List<Color>> frames, {
    int onTimeMs = 1000,
    int offTimeMs = 1000,
  }) {
    final on = (onTimeMs / 10).floor().clamp(0, 255);
    final off = (offTimeMs / 10).floor().clamp(0, 255);
    final data = <int>[frames.length & 0xFF];
    for (final frame in frames) {
      final padded = <Color>[...frame];
      final pad = (7 - padded.length % 7) % 7;
      padded.addAll(List<Color>.filled(pad, Colors.black));
      for (final color in padded) {
        data.addAll(rgb(color));
      }
      data
        ..add(on)
        ..add(off);
    }
    return build(cmdVerticalColor, data);
  }

  static List<int> horizontalColor(
    List<Color> colors, {
    int onTimeMs = 1000,
    int offTimeMs = 1000,
  }) => groupedColor(
    colors,
    group: 12,
    command: cmdHorizontalColor,
    onTimeMs: onTimeMs,
    offTimeMs: offTimeMs,
  );

  static List<int> saveEffect(int index) =>
      build(cmdSaveEffect, <int>[index.clamp(0, 8)]);

  static List<int> saveBrightness() => build(cmdSaveBrightness, const <int>[0x00]);

  static List<int> query(int code) => build(code, const <int>[0x00]);

  // ---------------- 解析 ----------------

  /// 长度 + 帧头 + CRC 校验
  static bool isValid(List<int> frame) {
    if (frame.length < 7) return false;
    if (frame[0] != header1 || frame[1] != header2) return false;
    final len = frame[4];
    if (frame.length != 5 + len + 2) return false;
    final expect = crc16(frame.sublist(0, frame.length - 2));
    final got = (frame[frame.length - 1] << 8) | frame[frame.length - 2];
    return expect == got;
  }

  /// 返回 (command, data)；非法帧返回 null
  static (int command, List<int> data)? parse(List<int> frame) {
    if (!isValid(frame)) return null;
    final command = (frame[2] << 8) | frame[3];
    final len = frame[4];
    return (command, frame.sublist(5, 5 + len));
  }

  /// 分帧器：按帧头 + 长度切，CRC 由 [isValid] 再验
  static FrameParseResult tryParse(List<int> buffer) {
    if (buffer.length < 2) return FrameParseResult.none;

    var start = -1;
    for (var i = 0; i + 1 < buffer.length; i++) {
      if (buffer[i] == header1 && buffer[i + 1] == header2) {
        start = i;
        break;
      }
    }
    if (start < 0) return FrameParseResult.none;
    if (buffer.length < start + 5) return FrameParseResult.none;

    final len = buffer[start + 4];
    final total = 5 + len + 2;
    if (buffer.length < start + total) return FrameParseResult.none;

    final frame = List<int>.of(buffer.sublist(start, start + total));
    return FrameParseResult(<List<int>>[frame], start + total);
  }

  // ---------------- 工具 ----------------

  static List<int> rgb(Color color) => <int>[
    (color.r * 255.0).round().clamp(0, 255),
    (color.g * 255.0).round().clamp(0, 255),
    (color.b * 255.0).round().clamp(0, 255),
  ];

  /// CRC16-Modbus
  static int crc16(List<int> data) {
    var crc = 0xFFFF;
    for (final byte in data) {
      crc ^= byte;
      for (var i = 0; i < 8; i++) {
        crc = (crc & 0x0001) != 0 ? (crc >> 1) ^ 0xA001 : crc >> 1;
      }
    }
    return crc;
  }

  static String hex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ');
}

import 'dart:convert';

/// ESP32 测试设备的载荷工具（这台设备没有帧封装，写什么就回显什么）。
class Esp32EchoFrame {
  static List<int> encodeText(String text) => utf8.encode(text);

  static String decodeText(List<int> bytes) {
    try {
      return utf8.decode(bytes, allowMalformed: true);
    } catch (_) {
      return '';
    }
  }

  static String toHex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ').toUpperCase();

  /// "01 02 AA" / "0102aa" / "0x01,0x02" 都接受
  static List<int>? parseHex(String text) {
    final cleaned = text
        .replaceAll(RegExp(r'0x', caseSensitive: false), '')
        .replaceAll(RegExp(r'[\s,，]+'), '');
    if (cleaned.isEmpty || cleaned.length.isOdd) return null;
    if (!RegExp(r'^[0-9a-fA-F]+$').hasMatch(cleaned)) return null;

    return <int>[
      for (var i = 0; i < cleaned.length; i += 2)
        int.parse(cleaned.substring(i, i + 2), radix: 16),
    ];
  }
}

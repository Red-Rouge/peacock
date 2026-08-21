/// 字节/整数十六进制显示工具。
extension ListIntHexExtension on List<int> {
  /// 转十六进制字符串，如 [0x55, 0xAA] -> "55 aa"
  String toHexString({String separator = ' ', bool uppercase = false}) {
    return map((b) {
      final s = b.toRadixString(16).padLeft(2, '0');
      return uppercase ? s.toUpperCase() : s;
    }).join(separator);
  }
}

extension IntHexExtension on int {
  /// 单个字节转十六进制，如 85 -> "0x55"
  String toHex() {
    return '0x${toRadixString(16).padLeft(2, '0').toUpperCase()}';
  }
}

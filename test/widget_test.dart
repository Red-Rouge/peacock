import 'package:flutter_test/flutter_test.dart';
import 'package:peacock/utils/hex_tools.dart';

void main() {
  test('字节列表转十六进制字符串', () {
    expect(<int>[0x55, 0xAA].toHexString(), '55 aa');
    expect(
      <int>[0x55, 0xAA].toHexString(separator: '', uppercase: true),
      '55AA',
    );
  });

  test('单个字节转十六进制', () {
    expect(0x0A.toHex(), '0x0A');
    expect(0xFF.toHex(), '0xFF');
  });
}

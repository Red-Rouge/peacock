import 'package:get/get.dart';
import 'package:peacock/protocol/rgb_peacock/rgb_peacock_frame.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum RgbColorMode { single, multi }

enum RgbLightState { steady, breath }

/// RGB 孔雀控制台状态（按设备缓存）
class RgbPeacockConsole extends GetxController {
  RgbPeacockConsole._();

  static final Map<String, RgbPeacockConsole> _cache = {};

  static RgbPeacockConsole of(String deviceId) =>
      _cache[deviceId] ??= RgbPeacockConsole._();

  static const String _pixelKey = 'rgb_peacock_pixel_v1';
  static const String _orderKey = 'rgb_peacock_order_v1';

  final Rx<RgbColorMode> colorMode = RgbColorMode.single.obs;
  final Rx<RgbLightState> lightState = RgbLightState.steady.obs;

  /// 面板亮度 1~1000，下发时映射到设备 1~8292
  final RxInt brightness = RxInt(1000);
  final RxInt speed = RxInt(50);
  final RxInt pixelCount = RxInt(84);
  final Rx<RgbOrder> order = RgbOrder.grb.obs;
  final RxBool forward = true.obs;

  bool _loaded = false;

  int get deviceBrightness => brightness.value <= 1
      ? 1
      : ((brightness.value - 1) * 8291 / 999).round() + 1;

  void setBrightness(int value) => brightness.value = value.clamp(1, 1000);

  void setSpeed(int value) => speed.value = value.clamp(1, 100);

  void setPixelCount(int value) {
    pixelCount.value = value.clamp(0, 1024);
    _save();
  }

  void setOrder(RgbOrder value) {
    order.value = value;
    _save();
  }

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final pixel = prefs.getInt(_pixelKey);
      if (pixel != null) pixelCount.value = pixel.clamp(0, 1024);
      final orderIndex = prefs.getInt(_orderKey);
      if (orderIndex != null &&
          orderIndex >= 0 &&
          orderIndex < RgbOrder.values.length) {
        order.value = RgbOrder.values[orderIndex];
      }
    } catch (_) {
      // 读不到就用默认值
    }
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_pixelKey, pixelCount.value);
      await prefs.setInt(_orderKey, order.value.index);
    } catch (_) {
      // 忽略
    }
  }
}

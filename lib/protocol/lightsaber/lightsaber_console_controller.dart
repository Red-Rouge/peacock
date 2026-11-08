import 'package:get/get.dart';

enum LightsaberColorMode { single, multi }

enum LightsaberEffect { steady, flash, breath }

enum LightsaberBreathCurve { smooth, heartbeat, pulse, step, doublePeak }

class LightsaberConsoleController extends GetxController {
  LightsaberConsoleController._();

  static final Map<String, LightsaberConsoleController> _cache = {};

  static LightsaberConsoleController of(String deviceId) =>
      _cache[deviceId] ??= LightsaberConsoleController._();

  final RxBool mainLight = true.obs;
  final Rx<LightsaberColorMode> colorMode = LightsaberColorMode.single.obs;
  final Rx<LightsaberEffect> effect = LightsaberEffect.steady.obs;
  final Rx<LightsaberBreathCurve> breathCurve =
      LightsaberBreathCurve.smooth.obs;
  final RxInt onTime = RxInt(500);
  final RxInt offTime = RxInt(500);
  final RxInt breathPeriod = RxInt(1000);
  final RxDouble brightness = RxDouble(1.0);

  static const List<int> timePresets = [50, 100, 200, 500, 800, 1000];
  static const List<int> breathPresets = [300, 600, 1000, 1600, 2500];

  void setBrightness(double value) {
    brightness.value = double.parse(value.toStringAsFixed(2)).clamp(0.1, 1.0);
  }

  void setOnTime(int value) => onTime.value = value.clamp(1, 1000);

  void setOffTime(int value) => offTime.value = value.clamp(1, 1000);

  void setBreathPeriod(int value) => breathPeriod.value = value.clamp(250, 12000);
}

import 'package:get/get.dart';

class LittlePeacockConsoleController extends GetxController {
  LittlePeacockConsoleController._();

  static final Map<String, LittlePeacockConsoleController> _cache = {};

  static LittlePeacockConsoleController of(String deviceId) =>
      _cache[deviceId] ??= LittlePeacockConsoleController._();

  final RxInt brightness = RxInt(50);
  final RxInt onTimeMs = RxInt(1000);
  final RxInt offTimeMs = RxInt(1000);
  final RxInt batteryMv = RxInt(0);
  final RxInt charge = RxInt(-1);

  static const List<int> timePresets = [50, 100, 200, 500, 1000, 2000];

  void setBrightness(int value) => brightness.value = value.clamp(0, 100);

  void setOnTime(int value) => onTimeMs.value = value.clamp(10, 2550);

  void setOffTime(int value) => offTimeMs.value = value.clamp(10, 2550);
}

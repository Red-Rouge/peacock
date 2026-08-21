import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:get/get.dart';
import 'package:peacock/controller/ble/bluetooth_scan.dart';
import 'package:peacock/controller/ble/bluetooth_state.dart';
import 'package:peacock/controller/count/count.dart';
import 'package:peacock/controller/theme/theme_controller.dart';
import 'package:peacock/page/ble/bluetooth_off.dart';
import 'package:peacock/page/home_page.dart';
import 'package:peacock/utils/floating_tip.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  Get.put(ThemeController());
  Get.put(CountController());
  Get.put(BlueAdapterController());
  Get.put(BlueController());

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeController themeController = Get.find<ThemeController>();

    return Obx(
      () => GetMaterialApp(
        navigatorKey: navigatorKey,
        theme: themeController.currentTheme.data,
        home: const Page(),
      ),
    );
  }
}

class Page extends StatelessWidget {
  const Page({super.key});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final BlueAdapterController blueAdapterController =
          Get.find<BlueAdapterController>();
      if (blueAdapterController.adapterState == BluetoothAdapterState.on) {
        return HomePage();
      } else {
        return BluetoothOffScreen();
      }
    });
  }
}

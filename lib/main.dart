import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:get/get.dart';
import 'package:peacock/controller/ble/bluetooth_scan.dart';
import 'package:peacock/controller/ble/bluetooth_state.dart';
import 'package:peacock/controller/count/count.dart';
import 'package:peacock/controller/person/person_controller.dart';
import 'package:peacock/controller/theme/theme_controller.dart';
import 'package:peacock/page/ble/bluetooth_off.dart';
import 'package:peacock/page/main_page.dart';
import 'package:peacock/protocol/protocol_binding_store.dart';
import 'package:peacock/protocol/protocol_runtime.dart';
import 'package:peacock/utils/floating_tip.dart';
import 'package:peacock/widget/exit_guard.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // 多设备并发：设备之间可并行、单设备内部仍串行
  FlutterBluePlus.setOperationQueueMode(OperationQueueMode.perDevice);

  unawaited(ProtocolBindingStore.instance.ensureLoaded());

  Get.put(ThemeController());
  Get.put(CountController());
  Get.put(BlueAdapterController());
  Get.put(BlueController());
  Get.put(PersonController());
  Get.put(ProtocolRuntime());

  Get.find<BlueController>().onDeviceError = (error) {
    floatingTip(error.friendly, level: FloatingTipLevel.error);
  };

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
        home: const ExitGuard(child: Page()),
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

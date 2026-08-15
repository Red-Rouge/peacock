import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:get/get.dart';

/// ================================
///
/// 蓝牙适配器状态管理控制器
///
/// 功能：全局监听并管理手机蓝牙的开关状态
///
/// 用途：供所有页面获取当前蓝牙是否开启
///
/// ================================
class BlueAdapterController extends GetxController {
  /// 蓝牙适配器状态
  final Rx<BluetoothAdapterState> _adapterState =
      BluetoothAdapterState.unknown.obs;

  /// 蓝牙状态订阅流
  late StreamSubscription<BluetoothAdapterState> _adapterStateSubscription;

  /// 获取当前蓝牙状态
  BluetoothAdapterState get adapterState => _adapterState.value;

  @override
  void onInit() {
    super.onInit();
    // 监听蓝牙适配器状态变化
    _adapterStateSubscription = FlutterBluePlus.adapterState.listen((state) {
      _adapterState.value = state;
      debugPrint('蓝牙适配器状态: $state');
      update();
    });
  }

  @override
  void onClose() {
    _adapterStateSubscription.cancel();
    super.onClose();
  }
}

/// ================================
///
/// 蓝牙状态路由观察者
/// 功能：自动守卫蓝牙设备页面
///
/// ================================
class BluetoothAdapterStateObserver extends NavigatorObserver {
  StreamSubscription<BluetoothAdapterState>? _adapterStateSubscription;

  @override
  void didPush(Route route, Route? previousRoute) {
    super.didPush(route, previousRoute);
    if (route.settings.name == '/DeviceScreen') {
      // Start listening to Bluetooth state changes when a new route is pushed
      _adapterStateSubscription ??= FlutterBluePlus.adapterState.listen((
        state,
      ) {
        if (state != BluetoothAdapterState.on) {
          // Pop the current route if Bluetooth is off
          navigator?.pop();
        }
      });
    }
  }

  @override
  void didPop(Route route, Route? previousRoute) {
    super.didPop(route, previousRoute);
    // Cancel the subscription when the route is popped
    _adapterStateSubscription?.cancel();
    _adapterStateSubscription = null;
  }
}

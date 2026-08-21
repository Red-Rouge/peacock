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

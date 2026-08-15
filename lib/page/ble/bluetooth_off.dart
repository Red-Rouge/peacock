import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:peacock/utils/floating_tip.dart';

class BluetoothOffScreen extends StatelessWidget {
  const BluetoothOffScreen({super.key, this.adapterState});

  final BluetoothAdapterState? adapterState;

  Widget buildBluetoothOffIcon(BuildContext context) {
    return const Icon(
      Icons.bluetooth_disabled,
      size: 200.0,
      color: Colors.white54,
    );
  }

  Widget buildTitle(BuildContext context) {
    String? state = adapterState?.toString().split(".").last;
    return Text(
      '蓝牙适配器  ${state ?? '无法启用'}',
      style: Theme.of(
        context,
      ).primaryTextTheme.titleSmall?.copyWith(color: Colors.white),
    );
  }

  Widget buildTurnOnButton(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20.0),
      child: ElevatedButton(
        child: const Text('打开'),
        onPressed: () async {
          try {
            if (Platform.isAndroid) {
              await FlutterBluePlus.turnOn();
            }
          } catch (e) {
            if (e is PlatformException) {
              if (e.code == "turnOn" &&
                  e.message?.contains("BLUETOOTH_CONNECT") == true) {
                debugPrint("蓝牙打开失败：缺少蓝牙连接权限 BLUETOOTH_CONNECT");
                floatingTip("蓝牙打开失败：请开启蓝牙连接权限", level: FloatingTipLevel.error);
              } else {
                String errorInfo = "蓝牙打开失败：错误码=${e.code}，详情=${e.message}";
                debugPrint(errorInfo);
                floatingTip(errorInfo, level: FloatingTipLevel.error);
              }
            } else {
              String errorMsg = "";
              if (e is FlutterBluePlusException && e.code == 11) {
                errorMsg = "蓝牙开启失败：您拒绝了蓝牙授权/开启请求";
              } else if (e is PlatformException && e.code == "turnOn") {
                errorMsg = "蓝牙开启失败：缺少蓝牙连接权限，请检查配置";
              } else {
                errorMsg = "蓝牙打开出错: $e";
              }
              debugPrint(errorMsg);
              floatingTip(errorMsg, level: FloatingTipLevel.error);
            }
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ScaffoldMessenger(
      child: Scaffold(
        backgroundColor: Colors.lightBlue,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              buildBluetoothOffIcon(context),
              buildTitle(context),
              if (Platform.isAndroid) buildTurnOnButton(context),
            ],
          ),
        ),
      ),
    );
  }
}

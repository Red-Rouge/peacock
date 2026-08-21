import 'package:get/get.dart';
import 'package:peacock/controller/ble/bluetooth_device.dart';
import 'package:peacock/controller/ble/bluetooth_scan.dart';

/// 单个设备发送失败信息。
class BleSendError {
  const BleSendError({
    required this.device,
    required this.deviceName,
    required this.error,
  });

  final DeviceController device;
  final String deviceName;
  final Object error;

  @override
  String toString() => '[$deviceName] 发送失败: $error';
}

/// 批量发送结果。
class BleSendResult {
  const BleSendResult({
    required this.successDevices,
    required this.errors,
  });

  final List<DeviceController> successDevices;
  final List<BleSendError> errors;

  bool get hasError => errors.isNotEmpty;
}

/// 批量发送工具：给所有已连接设备并发发送。
class BleSender {
  BleSender._();

  /// 给所有已连接设备并发执行 [action]，
  /// 返回成功设备与失败列表，不会因单个设备失败而中断。
  static Future<BleSendResult> sendConcurrently(
    Future<void> Function(DeviceController device) action,
  ) async {
    final controller = Get.find<BlueController>();
    final devices = controller.connectedDevices;
    if (devices.isEmpty) {
      return const BleSendResult(successDevices: [], errors: []);
    }

    final success = <DeviceController>[];
    final errors = <BleSendError>[];

    await Future.wait(devices.map((d) async {
      try {
        await action(d);
        success.add(d);
      } catch (e) {
        errors.add(BleSendError(device: d, deviceName: d.deviceName, error: e));
      }
    }));

    return BleSendResult(successDevices: success, errors: errors);
  }
}

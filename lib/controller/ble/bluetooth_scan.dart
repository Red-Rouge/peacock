import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:get/get.dart';
import 'package:peacock/controller/ble/bluetooth_device.dart';
import 'package:peacock/utils/ble_log.dart';
import 'package:permission_handler/permission_handler.dart';

/// 蓝牙扫描控制器。
///
/// 优化点：
/// - 扫描前自动申请运行时权限（Android 12+ 的 BLUETOOTH_SCAN/CONNECT）；
/// - 权限只弹窗申请一次，之后仅检查状态；
/// - 扫描流挂 onError，错误主动上抛到界面与日志；
/// - RSSI 写入缓存、列表刷新合并到 400ms 一次，避免高频广播刷爆 UI；
/// - 按 remoteId 去重复用控制器，过滤空名称设备（保留日志）；
/// - 断开的设备自动移除并释放控制器。
class BlueController extends GetxController {
  final RxBool isScanning = false.obs;
  final RxList<DeviceController> devices = <DeviceController>[].obs;
  final RxString message = ''.obs;

  /// 当前选中的设备（详情面板；全局状态，不随页面生命周期丢弃）
  final Rx<DeviceController?> selectedDevice = Rx<DeviceController?>(null);

  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<bool>? _scanningSub;

  /// 去重缓存：remoteId -> 控制器
  final Map<String, DeviceController> _cache = {};

  /// 是否已弹过权限申请
  bool _permissionsRequested = false;

  /// 列表刷新合并定时器
  Timer? _refreshTimer;

  static void _log(String msg) => BleLog.log('蓝牙扫描', msg);

  /// 已连接设备
  List<DeviceController> get connectedDevices =>
      devices.where((d) => d.isConnected).toList();

  @override
  void onInit() {
    super.onInit();
    _log('开始监听扫描结果流 / 扫描状态流');
    _scanSub = FlutterBluePlus.scanResults.listen(
      _onScanResults,
      onError: (Object e) => _onScanError(e),
    );
    _scanningSub = FlutterBluePlus.isScanning.listen(
      (v) {
        isScanning.value = v;
        _log(v ? '扫描状态: 扫描中' : '扫描状态: 已停止');
      },
      onError: (Object e) => _onScanError(e),
    );
  }

  Future<void> startScan() async {
    message.value = '';
    _log('请求开始扫描，适配器状态: ${FlutterBluePlus.adapterStateNow}');

    // 1. 运行时权限：首次弹窗，之后只检查状态
    if (!_permissionsRequested) {
      final statuses = await [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.locationWhenInUse,
      ].request();
      _permissionsRequested = true;
      for (final e in statuses.entries) {
        _log('权限 ${e.key}: ${e.value}');
      }
    } else {
      final scanStatus = await Permission.bluetoothScan.status;
      _log('权限 bluetoothScan: $scanStatus');
      // 永久拒绝：引导去系统设置
      if (scanStatus == PermissionStatus.permanentlyDenied) {
        final msg = '蓝牙扫描权限被永久拒绝，请在系统设置中授予「附近设备」权限';
        _log('❌ $msg');
        message.value = msg;
        return;
      }
      if (!scanStatus.isGranted) {
        // 未授权（可能是首次拒绝）→ 再次弹一次
        await Permission.bluetoothScan.request();
      }
    }

    // 2. 开始扫描
    try {
      _log('调用 FlutterBluePlus.startScan(timeout: 8s) ...');
      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 8),
        // Android 12+ 用 neverForLocation 的 BLUETOOTH_SCAN 即可，无需定位权限；
        // Android 11- 由插件无条件要求 FINE_LOCATION，已在 manifest 声明。
        androidUsesFineLocation: false,
      );
      _log('startScan 调用成功，等待扫描结果...');
    } catch (e) {
      _log('❌ startScan 异常: $e');
      message.value = '扫描失败: $e';
    }
  }

  Future<void> stopScan() async {
    _log('请求停止扫描');
    try {
      await FlutterBluePlus.stopScan();
      _log('stopScan 调用成功');
    } catch (e) {
      _log('❌ stopScan 异常: $e');
    }
  }

  void _onScanResults(List<ScanResult> results) {
    _log('收到扫描更新: ${results.length} 个结果');

    for (final r in results) {
      final id = r.device.remoteId.str;
      final name = _deviceName(r);
      // 过滤无名称设备（保留日志，便于排查）
      if (name.isEmpty) {
        _log('忽略无名称设备: $id | ${r.rssi} dBm');
        continue;
      }
      final exist = _cache[id];
      if (exist != null) {
        // RSSI 只写缓存，等合并刷新时一次性通知 UI
        exist.rssiCache = r.rssi;
        if (!devices.contains(exist)) {
          devices.add(exist);
        }
      } else {
        _log('发现新设备: $name | $id | ${r.rssi} dBm');
        final controller = Get.put(
          DeviceController(device: r.device, rssiValue: r.rssi),
          tag: id,
        );
        _cache[id] = controller;
        devices.add(controller);
      }
    }

    _scheduleRefresh();
  }

  /// 合并刷新：RSSI / 清理 / 排序 每 400ms 做一次
  void _scheduleRefresh() {
    _refreshTimer ??= Timer(const Duration(milliseconds: 400), () {
      _refreshTimer = null;
      _flushListRefresh();
    });
  }

  void _flushListRefresh() {
    // 批量刷新 RSSI
    for (final d in devices) {
      d.flushRssi();
    }

    // 清理「曾连接过、现已断开」的设备（从未连接过的设备保留在列表中）
    final stale = devices
        .where((d) => d.wasConnected && d.isDisconnected)
        .toList();
    for (final d in stale) {
      _log('清理已断开设备: ${d.deviceName}');
      _cache.remove(d.device.remoteId.str);
      devices.remove(d);
      Get.delete<DeviceController>(tag: d.device.remoteId.str);
    }

    devices.sort((a, b) => b.rssi.value.compareTo(a.rssi.value));
  }

  void _onScanError(Object e) {
    _log('❌ 扫描错误: $e');
    message.value = '扫描错误: $e';
    isScanning.value = false;
  }

  static String _deviceName(ScanResult r) {
    final adv = r.device.advName;
    final platform = r.device.platformName;
    if (adv.isNotEmpty) return adv;
    return platform;
  }

  /// 断开所有已连接设备
  Future<void> disconnectAll() async {
    for (final d in connectedDevices) {
      await d.disconnect();
    }
  }

  @override
  void onClose() {
    _scanSub?.cancel();
    _scanningSub?.cancel();
    _refreshTimer?.cancel();
    for (final d in _cache.values) {
      Get.delete<DeviceController>(tag: d.device.remoteId.str);
    }
    _cache.clear();
    devices.clear();
    super.onClose();
  }
}

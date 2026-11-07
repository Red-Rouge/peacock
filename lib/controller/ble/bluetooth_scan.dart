import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:get/get.dart';
import 'package:peacock/controller/ble/ble_exception.dart';
import 'package:peacock/controller/ble/ble_store.dart';
import 'package:peacock/controller/ble/bluetooth_device.dart';
import 'package:peacock/utils/ble_log.dart';
import 'package:permission_handler/permission_handler.dart';

/// 蓝牙扫描控制器。
///
/// 职责：
/// - 扫描与权限（Android 12+ 的 BLUETOOTH_SCAN/CONNECT）；
/// - 设备去重、RSSI 合并刷新、断开清理；
/// - 冷启动恢复已知设备并自动连接。
class BlueController extends GetxController {
  final RxBool isScanning = false.obs;
  final RxList<DeviceController> devices = <DeviceController>[].obs;
  final RxString message = ''.obs;

  /// 权限被永久拒绝（UI 可据此给"去设置"按钮）
  final RxBool permissionBlocked = false.obs;

  /// 当前选中的设备（详情面板；全局状态，不随页面生命周期丢弃）
  final Rx<DeviceController?> selectedDevice = Rx<DeviceController?>(null);

  /// 每台设备的「无人等待的失败」都汇总到这里，由 UI 决定怎么提示
  void Function(BleException error)? onDeviceError;

  void _wireDevice(DeviceController device) {
    device.onError = (error) => onDeviceError?.call(error);
  }

  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<bool>? _scanningSub;
  StreamSubscription<BluetoothAdapterState>? _adapterSub;

  /// 去重缓存：remoteId -> 控制器
  final Map<String, DeviceController> _cache = {};

  /// 列表刷新合并定时器
  Timer? _refreshTimer;

  /// 已知设备是否已尝试恢复（每次进程只做一次）
  bool _restoreStarted = false;

  static void _log(String msg) => BleLog.log('蓝牙扫描', msg);

  /// 已连接设备
  List<DeviceController> get connectedDevices =>
      devices.where((d) => d.isConnected).toList();

  @override
  void onInit() {
    super.onInit();
    _log('开始监听扫描结果流 / 扫描状态流 / 适配器状态');
    _scanSub = FlutterBluePlus.scanResults.listen(
      _onScanResults,
      onError: (Object e) => _onScanError(e),
    );
    _scanningSub = FlutterBluePlus.isScanning.listen((v) {
      isScanning.value = v;
      _log(v ? '扫描状态: 扫描中' : '扫描状态: 已停止');
    }, onError: (Object e) => _onScanError(e));
    // 蓝牙一打开就恢复已知设备（冷启动/重启后自动重连）
    _adapterSub = FlutterBluePlus.adapterState.listen((state) {
      if (state == BluetoothAdapterState.on) {
        unawaited(restoreKnownDevices());
      }
    });
  }

  /// 申请/检查扫描所需权限，返回是否放行。
  Future<bool> ensurePermissions() async {
    final statuses = await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
    ].request();
    for (final e in statuses.entries) {
      _log('权限 ${e.key}: ${e.value}');
    }

    final denied = statuses.entries.where((e) => !e.value.isGranted).toList();
    if (denied.isNotEmpty) {
      final permanent = denied.any((e) => e.value.isPermanentlyDenied);
      permissionBlocked.value = permanent;
      final names = denied
          .map((e) => e.key.toString().split('.').last)
          .join('、');
      message.value = permanent
          ? '蓝牙权限被永久拒绝（$names），请在系统设置里手动开启'
          : '蓝牙权限未授予（$names），无法扫描';
      _log('❌ ${message.value}');
      return false;
    }

    permissionBlocked.value = false;

    // Android 11 及以下扫描 BLE 需要定位权限；12+ 请求会被系统直接忽略
    final location = await Permission.locationWhenInUse.request();
    if (location.isGranted) {
      _log('定位权限: granted（Android 11- 需要）');
    } else {
      _log('定位权限: $location（Android 12+ 不需要，忽略）');
    }
    return true;
  }

  /// 跳系统设置页（权限被永久拒绝时给用户用）
  Future<void> openPermissionSettings() async {
    final opened = await openAppSettings();
    if (!opened) {
      message.value = '无法打开系统设置，请手动前往「应用-权限」开启';
      _log('❌ 打开系统设置失败');
    }
  }

  /// 恢复已知设备并尝试自动连接（蓝牙就绪后调用；默认每次进程只做一次）
  Future<void> restoreKnownDevices({bool force = false}) async {
    if (_restoreStarted && !force) return;
    _restoreStarted = true;

    await BleStore.instance.load();
    final saved = BleStore.instance.devices;
    if (saved.isEmpty) {
      _log('没有已知设备，跳过自动重连');
      return;
    }
    _log('发现 ${saved.length} 台已知设备，开始自动重连');

    for (final known in saved) {
      if (!force && !known.autoConnect) {
        _log('跳过（用户手动断开过）: ${known.name}');
        continue;
      }
      final id = known.remoteId;
      DeviceController? controller = _cache[id];
      if (controller == null) {
        final created = Get.put<DeviceController>(
          DeviceController(device: BluetoothDevice.fromId(id), known: known),
          tag: id,
        );
        _wireDevice(created);
        _cache[id] = created;
        controller = created;
      }
      final target = controller;
      if (!devices.contains(target)) devices.add(target);
      if (target.isConnected || target.isConnecting.value) continue;

      unawaited(() async {
        try {
          await target.connect();
        } catch (e) {
          _log('自动重连失败 $id: $e');
        }
      }());
      // 串行尝试，避免同时发起多个连接抢占控制器资源
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
  }

  /// 开始扫描。权限不足时直接返回 false（UI 有横幅提示）；扫描启动失败则抛异常。
  Future<bool> startScan() async {
    message.value = '';
    _log('请求开始扫描，适配器状态: ${FlutterBluePlus.adapterStateNow}');

    if (!await ensurePermissions()) return false;

    _log('调用 FlutterBluePlus.startScan(timeout: 8s) ...');
    try {
      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 8),
        // Android 12+ 用 neverForLocation 的 BLUETOOTH_SCAN 即可，无需定位权限；
        // Android 11- 由插件无条件要求 FINE_LOCATION，已在 manifest 声明。
        androidUsesFineLocation: false,
      );
      _log('startScan 调用成功，等待扫描结果...');
      return true;
    } catch (e) {
      _log('❌ startScan 异常: $e');
      final text = e.toString().toLowerCase();
      throw BleException(
        BleErrorCode.notConnected,
        text.contains('location') || text.contains('permission')
            // Android 11 及以下才有这条路径
            ? '扫描失败：系统版本较低，需要授予「定位」权限'
            : '扫描失败: $e',
        cause: e,
      );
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
        _wireDevice(controller);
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
    _adapterSub?.cancel();
    _refreshTimer?.cancel();
    for (final d in _cache.values) {
      Get.delete<DeviceController>(tag: d.device.remoteId.str);
    }
    _cache.clear();
    devices.clear();
    super.onClose();
  }
}

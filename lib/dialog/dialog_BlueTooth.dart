import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:peacock/controller/ble/bluetooth_device.dart';
import 'package:peacock/controller/ble/bluetooth_scan.dart';
import 'package:peacock/utils/ble_guard.dart';
import 'package:peacock/utils/floating_tip.dart';

class BluetoothView extends StatelessWidget {
  const BluetoothView({super.key});

  static const Duration _connectTimeout = Duration(seconds: 20);
  static const Duration _disconnectTimeout = Duration(seconds: 15);

  BlueController get _blue => Get.find<BlueController>();

  Future<void> _startScan() async {
    if (_blue.isScanning.value) return;
    await guardBle(
      () => _blue.startScan(),
      failurePrefix: '开始扫描失败',
      failureLevel: FloatingTipLevel.warning,
    );
  }

  Future<void> _toggleScan() async {
    if (_blue.isScanning.value) {
      await _blue.stopScan();
    } else {
      await _startScan();
    }
  }

  Future<void> _toggleConnection(DeviceController device) async {
    if (_blue.isScanning.value) await _blue.stopScan();

    final wasConnected = device.isConnected;
    final ok = await guardBle(
      () => wasConnected
          ? device.disconnect().timeout(_disconnectTimeout)
          : device.connect().timeout(_connectTimeout),
      failurePrefix: wasConnected ? '断开失败' : '连接失败',
    );
    if (!ok) return;

    if (wasConnected) {
      floatingTip('已断开 ${device.deviceName}', level: FloatingTipLevel.success);
    } else {
      floatingTip(
        device.channelsReady
            ? '已连接 ${device.deviceName}'
            : '已连接 ${device.deviceName}（通道待绑定）',
        level: FloatingTipLevel.success,
      );
    }
  }

  Future<void> _forget(BuildContext context, DeviceController device) async {
    final name = device.deviceName;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('忘记这台设备？'),
        content: Text('会删除「$name」的本地记录，下次启动不再自动重连。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('忘记'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await guardBle(
      () => device.forget(),
      success: '已忘记 $name',
      failurePrefix: '忘记失败',
    );
  }

  // ---------------- UI ----------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      titlePadding: const EdgeInsets.fromLTRB(20, 16, 12, 0),
      title: Row(
        children: [
          Text('蓝牙设备', style: theme.textTheme.titleLarge),
          // 已连接数量：只显示数字
          Obx(() {
            final count = _blue.connectedDevices.length;
            if (count <= 0) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Text(
                '$count',
                style: theme.textTheme.titleLarge?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            );
          }),
          const Spacer(),
          Obx(() {
            final scanning = _blue.isScanning.value;
            return IconButton(
              tooltip: scanning ? '停止扫描' : '开始扫描',
              onPressed: _toggleScan,
              icon: Icon(scanning ? Icons.stop : Icons.bluetooth_searching),
              style: IconButton.styleFrom(
                backgroundColor: scanning ? Colors.red : Colors.transparent,
                foregroundColor: scanning
                    ? Colors.white
                    : theme.colorScheme.primary,
              ),
            );
          }),
        ],
      ),
      contentPadding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      content: SizedBox(
        width: double.maxFinite,
        height: MediaQuery.of(context).size.height * 0.6,
        child: Obx(() {
          final devices = _blue.devices;
          final scanning = _blue.isScanning.value;
          final blocked = _blue.permissionBlocked.value;
          final message = _blue.message.value;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (blocked) _permissionBanner(theme),
              if (scanning) const LinearProgressIndicator(minHeight: 2),
              if (scanning)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    '扫描中…（约 8 秒后自动停止，可再次点击继续）',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              if (message.isNotEmpty && !scanning)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    message,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.orange,
                    ),
                  ),
                ),
              Expanded(
                child: devices.isEmpty
                    ? _emptyState(theme, scanning)
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: devices.length,
                        itemBuilder: (context, index) {
                          final device = devices[index];
                          return DeviceTitle(
                            key: ValueKey(device.device.remoteId.str),
                            deviceCtrl: device,
                            onToggleConnection: () => _toggleConnection(device),
                            onForget: () => _forget(context, device),
                          );
                        },
                      ),
              ),
            ],
          );
        }),
      ),
    );
  }

  Widget _permissionBanner(ThemeData theme) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber, color: Colors.orange, size: 18),
          const SizedBox(width: 8),
          const Expanded(
            child: Text('缺少蓝牙权限，无法扫描设备', style: TextStyle(fontSize: 12)),
          ),
          TextButton(
            onPressed: _blue.openPermissionSettings,
            child: const Text('去设置'),
          ),
        ],
      ),
    );
  }

  Widget _emptyState(ThemeData theme, bool scanning) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            scanning ? Icons.bluetooth_searching : Icons.bluetooth_disabled,
            size: 48,
            color: theme.hintColor,
          ),
          const SizedBox(height: 12),
          Text(
            scanning ? '正在搜索附近的设备…' : '没有发现设备',
            style: theme.textTheme.bodyLarge,
          ),
          const SizedBox(height: 6),
          Text(
            scanning ? '请确认设备已上电并处于广播状态' : '点右上角按钮开始扫描',
            style: theme.textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// 单个设备条目。
class DeviceTitle extends StatelessWidget {
  const DeviceTitle({
    super.key,
    required this.deviceCtrl,
    required this.onToggleConnection,
    required this.onForget,
  });

  final DeviceController deviceCtrl;
  final Future<void> Function() onToggleConnection;
  final Future<void> Function() onForget;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Obx(() {
      final device = deviceCtrl;
      final rssi = device.rssi.value;
      final connected = device.isConnected;
      final busy = device.isConnecting.value || device.isDisconnecting.value;

      return Card(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: ExpansionTile(
          shape: const Border(),
          collapsedShape: const Border(),
          tilePadding: const EdgeInsets.symmetric(horizontal: 12),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          title: Row(
            children: [
              Icon(_rssiIcon(rssi), color: _rssiColor(rssi), size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      device.deviceName,
                      style: theme.textTheme.bodyLarge,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      _statusText(device, rssi),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (busy)
                const SizedBox(
                  width: 40,
                  height: 40,
                  child: Padding(
                    padding: EdgeInsets.all(10),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              else
                IconButton(
                  tooltip: connected ? '断开' : '连接',
                  onPressed: onToggleConnection,
                  icon: Icon(connected ? Icons.link_off : Icons.link, size: 20),
                  style: IconButton.styleFrom(
                    foregroundColor: connected
                        ? Colors.white
                        : theme.colorScheme.primary,
                    backgroundColor: connected
                        ? theme.colorScheme.primary
                        : Colors.transparent,
                    side: connected
                        ? BorderSide.none
                        : BorderSide(color: theme.colorScheme.primary),
                  ),
                ),
            ],
          ),
          children: [
            _detailRow(theme, 'MAC 地址', device.device.remoteId.str),
            _detailRow(theme, '信号强度', '$rssi dBm'),
            _detailRow(
              theme,
              'MTU / 分片',
              '${device.mtu.value} / ${device.chunkSize} B',
            ),
            _detailRow(theme, '通道', device.channelsReady ? '已就绪' : '未就绪'),
            _detailRow(
              theme,
              '发送',
              device.isSending ? '发送中（队列 ${device.pendingSendCount}）' : '空闲',
            ),
            _detailRow(theme, '失败次数', '${device.writeFailures}'),
            if (device.lastDisconnectReason.value.isNotEmpty)
              _detailRow(theme, '上次断开', device.lastDisconnectReason.value),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onForget,
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('忘记此设备'),
              ),
            ),
          ],
        ),
      );
    });
  }

  static String _statusText(DeviceController device, int rssi) {
    if (device.isConnected) {
      return device.channelsReady ? '已连接 · $rssi dBm' : '已连接（通道未绑定）· $rssi dBm';
    }
    if (device.isConnecting.value) return '连接中…';
    if (device.isDisconnecting.value) return '断开中…';
    if (device.reconnecting.value) {
      return '重连中（第 ${device.reconnectAttempts.value} 次）';
    }
    if (device.wasConnected) return '已断开 · $rssi dBm';
    return '$rssi dBm';
  }

  static Widget _detailRow(ThemeData theme, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 84,
            child: Text(label, style: theme.textTheme.bodySmall),
          ),
          Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }

  static IconData _rssiIcon(int rssi) {
    if (rssi >= -50) return Icons.signal_cellular_alt_outlined;
    if (rssi >= -70) return Icons.signal_cellular_alt_2_bar_outlined;
    return Icons.signal_cellular_alt_1_bar_outlined;
  }

  static Color _rssiColor(int rssi) {
    if (rssi >= -50) return Colors.green;
    if (rssi >= -70) return Colors.orange;
    return Colors.red;
  }
}

import 'package:flutter/material.dart';
import 'package:peacock/controller/ble/bluetooth_device.dart';

/// 小孔雀灯棒的专属控制面板（占位：目前只显示名字）。
///
/// 以后单色 / 亮度 / 动态色 / 电池等控件都放这个文件里。
class LittlePeacockPanel extends StatelessWidget {
  const LittlePeacockPanel({super.key, required this.device});

  final DeviceController device;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.wb_incandescent_outlined,
            size: 28,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(height: 8),
          Text(
            device.deviceName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            '小孔雀灯棒',
            style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
          ),
        ],
      ),
    );
  }
}

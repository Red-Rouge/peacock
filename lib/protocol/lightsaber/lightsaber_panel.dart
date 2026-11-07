import 'package:flutter/material.dart';
import 'package:peacock/controller/ble/bluetooth_device.dart';

/// 光剑的专属控制面板。
///
/// 目前是占位测试版：显示 0~10 的列表，用来验证面板内的垂直滚动
/// 和「左右滑动切换设备」不会互相打架。
/// 以后颜色 / 亮度 / 校准等控件都放这个文件里。
class LightsaberPanel extends StatelessWidget {
  const LightsaberPanel({super.key, required this.device});

  final DeviceController device;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 固定头：设备名
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
          child: Row(
            children: [
              Icon(
                Icons.flashlight_on_outlined,
                size: 18,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  device.deviceName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              Text(
                '光剑',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.hintColor,
                ),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: theme.dividerColor),

        // 测试列表：0 ~ 10
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: 4),
            itemCount: 11,
            itemBuilder: (context, index) {
              return ListTile(
                dense: true,
                visualDensity: VisualDensity.compact,
                leading: CircleAvatar(
                  radius: 12,
                  backgroundColor: theme.colorScheme.primary.withValues(
                    alpha: 0.15,
                  ),
                  child: Text(
                    '$index',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
                title: Text('列表项 $index', style: theme.textTheme.bodyMedium),
                trailing: index.isEven
                    ? Icon(Icons.chevron_right, size: 16, color: theme.hintColor)
                    : null,
              );
            },
          ),
        ),
      ],
    );
  }
}

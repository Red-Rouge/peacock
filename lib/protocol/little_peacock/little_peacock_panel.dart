import 'package:flutter/material.dart';
import 'package:peacock/controller/ble/bluetooth_device.dart';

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
            color: theme.hintColor,
          ),
          const SizedBox(height: 8),
          Text(
            '控制面板待建设',
            style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
          ),
        ],
      ),
    );
  }
}

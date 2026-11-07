import 'package:flutter/material.dart';
import 'package:peacock/controller/ble/bluetooth_device.dart';

class LightsaberPanel extends StatelessWidget {
  const LightsaberPanel({super.key, required this.device});

  final DeviceController device;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: 11,
      itemBuilder: (context, index) {
        return ListTile(
          dense: true,
          visualDensity: VisualDensity.compact,
          leading: CircleAvatar(
            radius: 12,
            backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.15),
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
    );
  }
}

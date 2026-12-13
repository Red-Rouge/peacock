import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:peacock/controller/ble/bluetooth_device.dart';
import 'package:peacock/controller/ble/bluetooth_scan.dart';
import 'package:peacock/controller/person/person_controller.dart';
import 'package:peacock/data/person.dart';
import 'package:peacock/protocol/esp32_echo/esp32_echo_protocol.dart';
import 'package:peacock/protocol/esp32_echo/esp32_echo_test_page.dart';
import 'package:peacock/protocol/protocol_binding_store.dart';
import 'package:peacock/protocol/protocol_registry.dart';
import 'package:peacock/protocol/protocol_runtime.dart';
import 'package:peacock/utils/floating_tip.dart';
import 'package:peacock/widget/circular.dart';
import 'package:peacock/widget/panel_switcher.dart';

class HomeView extends StatelessWidget {
  const HomeView({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final person = Get.find<PersonController>();
    final blue = Get.find<BlueController>();

    return Obx(() {
      final members = List<Member>.of(person.members);
      final current = person.curIndex.value;
      final connected = blue.connectedDevices;

      final columns = members.length < 3
          ? 3
          : (members.length > 5 ? 5 : members.length);

      final panelWidgets = <String, Widget>{
        for (final device in connected)
          device.device.remoteId.str: _panelFor(device, context),
      };

      final runtime = ProtocolRuntime.to;
      final headerDevice =
          runtime.currentDevice ?? (connected.isEmpty ? null : connected.first);

      return LayoutBuilder(
        builder: (context, constraints) {
          final hasPanel = connected.isNotEmpty;

          const double sidePadding = 12;
          const double gridSpacing = 12;
          final double cell =
              (constraints.maxWidth -
                  sidePadding * 2 -
                  (columns - 1) * gridSpacing) /
              columns;
          final int rows = members.isEmpty
              ? 1
              : (members.length / columns).ceil();
          final double gridNatural =
              4 + rows * cell + (rows - 1) * gridSpacing + 12;

          const double gap = 10;
          const double headerHeight = 46;
          final double panelMin =
              (connected.length > 1 ? 170 : 150) + headerHeight;

          final double maxGrid = hasPanel
              ? (constraints.maxHeight - gap - panelMin)
              : constraints.maxHeight;
          final double gridHeight = gridNatural.clamp(
            0,
            maxGrid < 0 ? 0 : maxGrid,
          );
          final double panelHeight = hasPanel
              ? (constraints.maxHeight - gridHeight - gap) < panelMin
                    ? panelMin
                    : constraints.maxHeight - gridHeight - gap
              : 0;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: gridHeight,
                child: members.isEmpty
                    ? _EmptyQueue(theme: theme)
                    : GridView.builder(
                        physics: gridNatural > maxGrid
                            ? null
                            : const NeverScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(
                          sidePadding,
                          4,
                          sidePadding,
                          12,
                        ),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          crossAxisSpacing: gridSpacing,
                          mainAxisSpacing: gridSpacing,
                          childAspectRatio: 1,
                        ),
                        itemCount: members.length,
                        itemBuilder: (context, index) {
                          return _QueueItem(
                            member: members[index],
                            isCurrent: index == current,
                            onTap: () {
                              person.jumpTo(index);
                              sendMemberColor(members[index].color);
                            },
                            onLongPress: () => _remove(person, members[index]),
                          );
                        },
                      ),
              ),

              if (hasPanel) ...[
                const SizedBox(height: gap),
                SizedBox(
                  height: panelHeight,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: headerHeight,
                        child: headerDevice == null
                            ? const SizedBox.shrink()
                            : _DeviceHeader(device: headerDevice),
                      ),
                      Expanded(
                        child: PanelSwitcher(
                          panels: <PanelItem>[
                            for (final device in connected)
                              PanelItem(
                                icon: Icons.bluetooth,
                                label: _deviceLabel(device, connected),
                                child:
                                    panelWidgets[device.device.remoteId.str] ??
                                    _DevicePanel(device: device),
                              ),
                          ],
                          onChanged: (index) {
                            if (index < 0 || index >= connected.length) return;
                            ProtocolRuntime.to.setCurrentDevice(
                              connected[index],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      );
    });
  }

  static String _deviceLabel(
    DeviceController device,
    List<DeviceController> all,
  ) {
    final name = device.deviceName;
    final sameName = all.where((d) => d.deviceName == name).length;
    if (sameName <= 1) return name;
    final id = device.device.remoteId.str;
    return id.length >= 4 ? '$name·${id.substring(id.length - 4)}' : name;
  }

  static Widget _panelFor(DeviceController device, BuildContext context) {
    final runtime = ProtocolRuntime.to;
    final state = runtime.stateOf(device);
    final protocol = state.isBound ? runtime.protocolOf(device) : null;
    final panel = protocol?.buildPanel(context);
    if (panel != null) return panel;
    if (protocol is Esp32EchoProtocol) return _Esp32Panel(device: device);
    return _DevicePanel(device: device);
  }

  void _remove(PersonController person, Member member) {
    try {
      person.removeMember(member);
      floatingTip('已移除 ${member.name}', level: FloatingTipLevel.success);
    } on PersonException catch (e) {
      floatingTip(e.friendly, level: FloatingTipLevel.error);
    }
  }
}

/// 发应援色（主界面点头像、网页 cue 共用）
Future<void> sendMemberColor(Color color) async {
  final error = await ProtocolRuntime.to.applyColorByMode(color);
  if (error != null) {
    floatingTip(error, level: FloatingTipLevel.warning);
  }
}

class _QueueItem extends StatelessWidget {
  const _QueueItem({
    required this.member,
    required this.isCurrent,
    required this.onTap,
    required this.onLongPress,
  });

  final Member member;
  final bool isCurrent;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return GestureDetector(
      onLongPress: onLongPress,
      child: MemberCircle(
        key: ValueKey('queue-${member.name}'),
        member: member,
        ringColor: isCurrent ? theme.colorScheme.primary : Colors.transparent,
        onTap: onTap,
      ),
    );
  }
}

class _EmptyQueue extends StatelessWidget {
  const _EmptyQueue({required this.theme});

  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.groups_outlined, size: 56, color: theme.hintColor),
          const SizedBox(height: 12),
          Text('还没有选择成员', style: theme.textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(
            '点右上角「选择成员」加入，或从「队伍」载入一整队',
            style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
          ),
        ],
      ),
    );
  }
}

class _DeviceHeader extends StatelessWidget {
  const _DeviceHeader({required this.device});

  final DeviceController device;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Obx(() {
      final state = ProtocolRuntime.to.stateOf(device);
      final connected = device.isConnected;
      final reconnecting = device.reconnecting.value;

      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 2, 8, 2),
        child: Row(
          children: [
            Icon(
              connected ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
              size: 16,
              color: connected ? theme.colorScheme.primary : theme.hintColor,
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
            if (reconnecting)
              Text(
                '重连中…',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: Colors.orange,
                ),
              ),
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => _pickProtocolFor(context, device),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _deviceTypeText(state),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: state.isBound
                            ? theme.colorScheme.primary
                            : (state.isError ? Colors.red : theme.hintColor),
                      ),
                    ),
                    Icon(
                      Icons.arrow_drop_down,
                      size: 18,
                      color: theme.hintColor,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    });
  }
}

class _Esp32Panel extends StatelessWidget {
  const _Esp32Panel({required this.device});

  final DeviceController device;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(child: _DevicePanel(device: device)),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => Esp32EchoTestPage(device: device),
                ),
              ),
              icon: const Icon(Icons.science_outlined, size: 18),
              label: const Text('前往测试界面'),
            ),
          ),
        ),
      ],
    );
  }
}

class _DevicePanel extends StatelessWidget {
  const _DevicePanel({required this.device});

  final DeviceController device;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Obx(() {
      final state = ProtocolRuntime.to.stateOf(device);

      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: 24,
              runSpacing: 10,
              children: [
                _info(theme, '状态', device.isConnected ? '已连接' : '未连接'),
                _info(theme, '信号', '${device.rssi.value} dBm'),
                _info(theme, 'MTU', '${device.mtu.value}B'),
                _info(theme, '已发', _formatBytes(device.sentBytes.value)),
                _info(theme, '已收', _formatBytes(device.receivedBytes.value)),
              ],
            ),
            if (state.isError && state.message != null) ...[
              const SizedBox(height: 8),
              Text(
                state.message!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(color: Colors.red),
              ),
            ],
          ],
        ),
      );
    });
  }
}

String _deviceTypeText(ProtocolState state) {
  switch (state.status) {
    case ProtocolStatus.idle:
      return '未识别';
    case ProtocolStatus.identifying:
      return '识别中…';
    case ProtocolStatus.bound:
      return '${state.name}（${state.manual ? '手动' : '自动'}）';
    case ProtocolStatus.unknown:
      return '未知设备';
    case ProtocolStatus.mismatch:
      return '类型不匹配';
    case ProtocolStatus.failed:
      return '识别失败';
  }
}

Future<void> _pickProtocolFor(
  BuildContext context,
  DeviceController device,
) async {
  final remoteId = device.device.remoteId.str;
  await ProtocolBindingStore.instance.ensureLoaded();
  if (!context.mounted) return;

  final manualId = ProtocolBindingStore.instance.protocolIdOf(remoteId);
  final runtime = ProtocolRuntime.to;

  final choice = await showDialog<String>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: const Text('设备类型'),
      children: [
        SimpleDialogOption(
          onPressed: () => Navigator.pop(ctx, ''),
          child: _option(manualId == null, '自动识别（按服务 UUID）'),
        ),
        for (final entry in ProtocolRegistry.entries)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, entry.id),
            child: _option(manualId == entry.id, entry.name),
          ),
      ],
    ),
  );
  if (choice == null) return;

  final error = await runtime.assignProtocol(device, choice);
  if (error != null) {
    floatingTip(error, level: FloatingTipLevel.error);
    return;
  }

  if (choice.isEmpty) {
    floatingTip('已恢复自动识别', level: FloatingTipLevel.info);
  } else {
    final name = ProtocolRegistry.entryById(choice)?.name ?? choice;
    floatingTip('已指定为「$name」', level: FloatingTipLevel.success);
  }
}

Widget _option(bool selected, String label) {
  return Row(
    children: [
      Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
        size: 18,
      ),
      const SizedBox(width: 10),
      Text(label),
    ],
  );
}

Widget _info(ThemeData theme, String label, String value) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(color: theme.hintColor),
      ),
      Text(value, style: theme.textTheme.bodyMedium),
    ],
  );
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  return '${kb.toStringAsFixed(kb >= 100 ? 0 : 1)} KB';
}

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:peacock/controller/ble/bluetooth_device.dart';
import 'package:peacock/controller/ble/bluetooth_scan.dart';
import 'package:peacock/controller/person/person_controller.dart';
import 'package:peacock/data/person.dart';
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
          final double panelMin = connected.length > 1 ? 170 : 150;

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
                            onTap: () =>
                                _selectMember(person, index, members[index]),
                            onLongPress: () => _remove(person, members[index]),
                          );
                        },
                      ),
              ),

              if (hasPanel) ...[
                const SizedBox(height: gap),
                SizedBox(
                  height: panelHeight,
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
                      ProtocolRuntime.to.setCurrentDevice(connected[index]);
                    },
                  ),
                ),
              ],
            ],
          );
        },
      );
    });
  }

  /// 底部标签：同型号两台设备同名时补上 id 后 4 位，避免分不清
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
    if (!state.isBound) return _DevicePanel(device: device);
    final protocol = runtime.protocolOf(device);
    return protocol?.buildPanel(context) ?? _DevicePanel(device: device);
  }

  Future<void> _selectMember(
    PersonController person,
    int index,
    Member member,
  ) async {
    person.jumpTo(index);
    final error = await ProtocolRuntime.to.applyColorToCurrent(member.color);
    if (error != null) {
      floatingTip(error, level: FloatingTipLevel.warning);
    }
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

class _DevicePanel extends StatelessWidget {
  const _DevicePanel({required this.device});

  final DeviceController device;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Obx(() {
      final connected = device.isConnected;
      final reconnecting = device.reconnecting.value;
      final rssi = device.rssi.value;
      final mtu = device.mtu.value;
      // 自动识别 / 手动指定的结果（RxMap，变化会重建这一块）
      final state = ProtocolRuntime.to.stateOf(device);
      // 是不是当前正在控制的那台
      final isCurrent =
          ProtocolRuntime.to.currentDeviceId.value ==
          device.device.remoteId.str;

      // 面板高度有限（多设备时只有 142px），内容超出时可滚动，避免溢出
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(
                  connected
                      ? Icons.bluetooth_connected
                      : Icons.bluetooth_disabled,
                  size: 18,
                  color: connected
                      ? theme.colorScheme.primary
                      : theme.hintColor,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    device.deviceName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (isCurrent)
                  Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '控制中',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                if (reconnecting)
                  Text(
                    '重连中…',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: Colors.orange,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 24,
              runSpacing: 10,
              children: [
                _info(theme, '状态', connected ? '已连接' : '未连接'),
                _info(theme, '信号', '$rssi dBm'),
                _info(theme, 'MTU', '${mtu}B'),
                _info(theme, '已发', _formatBytes(device.sentBytes.value)),
                _info(theme, '已收', _formatBytes(device.receivedBytes.value)),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  '类型',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.hintColor,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _typeText(state),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: state.isBound
                          ? null
                          : (state.isError ? Colors.red : theme.hintColor),
                    ),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: () => _pickProtocol(context),
                  child: const Text('选择'),
                ),
              ],
            ),
            if (state.isError && state.message != null)
              Text(
                state.message!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(color: Colors.red),
              ),
          ],
        ),
      );
    });
  }

  static String _typeText(ProtocolState state) {
    switch (state.status) {
      case ProtocolStatus.idle:
        return '未识别';
      case ProtocolStatus.identifying:
        return '识别中…';
      case ProtocolStatus.bound:
        return '${state.name}（${state.manual ? '手动' : '自动'}）';
      case ProtocolStatus.unknown:
        return '未知设备（没有匹配的协议）';
      case ProtocolStatus.mismatch:
        return '指定类型不匹配';
      case ProtocolStatus.failed:
        return '识别失败';
    }
  }

  /// 手动指定这台设备的协议类型（先校验，再保存）
  Future<void> _pickProtocol(BuildContext context) async {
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

    // 失败会返回原因，直接提示，不写绑定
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

  static Widget _option(bool selected, String label) {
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

  static String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    return '${kb.toStringAsFixed(kb >= 100 ? 0 : 1)} KB';
  }
}

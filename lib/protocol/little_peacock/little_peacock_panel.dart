import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:peacock/controller/ble/bluetooth_device.dart';
import 'package:peacock/controller/person/person_controller.dart';
import 'package:peacock/protocol/little_peacock/little_peacock_console.dart';
import 'package:peacock/protocol/little_peacock/little_peacock_protocol.dart';
import 'package:peacock/protocol/protocol_runtime.dart';
import 'package:peacock/utils/floating_tip.dart';

class LittlePeacockPanel extends StatefulWidget {
  const LittlePeacockPanel({super.key, required this.device});

  final DeviceController device;

  @override
  State<LittlePeacockPanel> createState() => _LittlePeacockPanelState();
}

class _LittlePeacockPanelState extends State<LittlePeacockPanel> {
  LittlePeacockProtocol? get _protocol {
    final protocol = ProtocolRuntime.to.protocolOf(widget.device);
    return protocol is LittlePeacockProtocol ? protocol : null;
  }

  LittlePeacockConsoleController get _console =>
      LittlePeacockConsoleController.of(widget.device.device.remoteId.str);

  PersonController get _person => Get.find<PersonController>();

  Color get _currentColor =>
      _person.curMember?.color ?? Theme.of(context).colorScheme.primary;

  List<Color> get _teamColors => _person.members.map((m) => m.color).toList();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _queryStatus(silent: true),
    );
  }

  Future<bool> _run(
    Future<void> Function(LittlePeacockProtocol protocol) action,
    String success,
  ) async {
    final protocol = _protocol;
    if (protocol == null) {
      floatingTip('协议未就绪', level: FloatingTipLevel.warning);
      return false;
    }
    try {
      await action(protocol);
      floatingTip(success, level: FloatingTipLevel.success);
      return true;
    } catch (e) {
      floatingTip('发送失败：$e', level: FloatingTipLevel.error);
      return false;
    }
  }

  Future<void> _queryStatus({bool silent = false}) async {
    final protocol = _protocol;
    if (protocol == null) return;
    try {
      final mv = await protocol.readBatteryMillivolts();
      final charge = await protocol.readChargeStatus();
      if (!mounted) return;
      if (mv != null) _console.batteryMv.value = mv;
      if (charge != null) _console.charge.value = charge;
      if (!silent) {
        floatingTip('状态已刷新', level: FloatingTipLevel.success);
      }
    } catch (e) {
      if (!silent) floatingTip('查询失败：$e', level: FloatingTipLevel.error);
    }
  }

  String _chargeText(int value) => switch (value) {
    -1 => '未知',
    0 => '未充电',
    1 => '充电中',
    2 => '已充满',
    _ => '状态 $value',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final console = _console;

    return Obx(() {
      final battery = console.batteryMv.value;

      return ListView(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
        children: [
          Row(
            children: [
              _statusChip(
                theme,
                Icons.battery_full,
                battery <= 0
                    ? '电量 -'
                    : '电量 ${(battery / 10000).toStringAsFixed(2)}V',
              ),
              const SizedBox(width: 8),
              _statusChip(theme, Icons.bolt, _chargeText(console.charge.value)),
              const Spacer(),
              TextButton(onPressed: _queryStatus, child: const Text('刷新')),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              SizedBox(
                width: 76,
                child: Text(
                  '亮度 ${console.brightness.value}',
                  style: theme.textTheme.labelSmall,
                ),
              ),
              Expanded(
                child: Slider(
                  value: console.brightness.value.toDouble(),
                  min: 0,
                  max: 100,
                  divisions: 100,
                  label: '${console.brightness.value}%',
                  onChanged: (v) => console.setBrightness(v.round()),
                  onChangeEnd: (_) => _run(
                    (p) => p.setBrightness(console.brightness.value),
                    '亮度已发送',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _action(
                theme,
                label: '单色',
                icon: Icons.circle,
                color: _currentColor,
                onTap: () =>
                    _run((p) => p.setSingleColor(_currentColor), '单色已发送'),
              ),
              _action(
                theme,
                label: '动态单色',
                icon: Icons.flash_on,
                onTap: () => _run(
                  (p) => p.setDynamicColor(
                    [_currentColor],
                    onTimeMs: console.onTimeMs.value,
                    offTimeMs: console.offTimeMs.value,
                  ),
                  '动态单色已发送',
                ),
              ),
              _action(
                theme,
                label: '动态多色',
                icon: Icons.auto_awesome,
                onTap: () => _run(
                  (p) => p.setDynamicColor(
                    _teamColors,
                    onTimeMs: console.onTimeMs.value,
                    offTimeMs: console.offTimeMs.value,
                  ),
                  '动态多色已发送',
                ),
              ),
              _action(
                theme,
                label: '纵向色块',
                icon: Icons.align_vertical_bottom,
                onTap: () => _run(
                  (p) => p.setVerticalColors(
                    _teamColors,
                    onTimeMs: console.onTimeMs.value,
                    offTimeMs: console.offTimeMs.value,
                  ),
                  '纵向色块已发送',
                ),
              ),
              _action(
                theme,
                label: '横向色块',
                icon: Icons.align_horizontal_left,
                onTap: () => _run(
                  (p) => p.setHorizontalColors(
                    _teamColors,
                    onTimeMs: console.onTimeMs.value,
                    offTimeMs: console.offTimeMs.value,
                  ),
                  '横向色块已发送',
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _timeSlider(
            theme,
            label: '亮起 ${console.onTimeMs.value}ms',
            value: console.onTimeMs.value,
            onChanged: console.setOnTime,
            onChangeEnd: (_) => _run(
              (p) => p.setDynamicColor(
                [_currentColor],
                onTimeMs: console.onTimeMs.value,
                offTimeMs: console.offTimeMs.value,
              ),
              '持续时间已发送',
            ),
          ),
          _timeSlider(
            theme,
            label: '熄灭 ${console.offTimeMs.value}ms',
            value: console.offTimeMs.value,
            onChanged: console.setOffTime,
            onChangeEnd: (_) => _run(
              (p) => p.setDynamicColor(
                [_currentColor],
                onTimeMs: console.onTimeMs.value,
                offTimeMs: console.offTimeMs.value,
              ),
              '持续时间已发送',
            ),
          ),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final preset in LittlePeacockConsoleController.timePresets)
                ActionChip(
                  label: Text('$preset'),
                  onPressed: () {
                    console.setOnTime(preset);
                    console.setOffTime(preset);
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                onPressed: () => _run((p) async {
                  await p.saveEffect(0);
                }, '已保存到第 0 档'),
                icon: const Icon(Icons.save_outlined, size: 18),
                label: const Text('保存光效'),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: () => _run((p) => p.powerOff(), '关机指令已发送'),
                icon: const Icon(Icons.power_settings_new, size: 18),
                label: const Text('关机'),
              ),
            ],
          ),
        ],
      );
    });
  }

  Widget _statusChip(ThemeData theme, IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: theme.hintColor),
          const SizedBox(width: 4),
          Text(text, style: theme.textTheme.labelSmall),
        ],
      ),
    );
  }

  Widget _action(
    ThemeData theme, {
    required String label,
    required IconData icon,
    required VoidCallback onTap,
    Color? color,
  }) {
    return FilledButton.tonalIcon(
      onPressed: onTap,
      icon: Icon(icon, size: 16, color: color),
      label: Text(label),
    );
  }

  Widget _timeSlider(
    ThemeData theme, {
    required String label,
    required int value,
    required ValueChanged<int> onChanged,
    required ValueChanged<double> onChangeEnd,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 108,
          child: Text(label, style: theme.textTheme.labelSmall),
        ),
        Expanded(
          child: Slider(
            value: value.toDouble(),
            min: 10,
            max: 2550,
            divisions: 254,
            label: '$value',
            onChanged: (v) => onChanged((v / 10).round() * 10),
            onChangeEnd: onChangeEnd,
          ),
        ),
      ],
    );
  }
}

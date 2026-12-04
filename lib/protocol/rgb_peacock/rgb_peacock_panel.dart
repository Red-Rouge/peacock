import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:peacock/controller/ble/bluetooth_device.dart';
import 'package:peacock/controller/person/person_controller.dart';
import 'package:peacock/protocol/protocol_runtime.dart';
import 'package:peacock/protocol/rgb_peacock/rgb_peacock_console.dart';
import 'package:peacock/protocol/rgb_peacock/rgb_peacock_frame.dart';
import 'package:peacock/protocol/rgb_peacock/rgb_peacock_protocol.dart';
import 'package:peacock/utils/floating_tip.dart';

class RgbPeacockPanel extends StatelessWidget {
  const RgbPeacockPanel({super.key, required this.device});

  final DeviceController device;

  RgbPeacockProtocol? get _protocol {
    final protocol = ProtocolRuntime.to.protocolOf(device);
    return protocol is RgbPeacockProtocol ? protocol : null;
  }

  RgbPeacockConsole get _console =>
      RgbPeacockConsole.of(device.device.remoteId.str);

  PersonController get _person => Get.find<PersonController>();

  List<Color> _colorsFor(RgbPeacockConsole console, ThemeData theme) {
    if (console.colorMode.value == RgbColorMode.multi) {
      return _person.members.map((m) => m.color).toList();
    }
    return <Color>[_person.curMember?.color ?? theme.colorScheme.primary];
  }

  Future<void> _apply(BuildContext context, ThemeData theme) async {
    final protocol = _protocol;
    if (protocol == null) {
      floatingTip('协议未就绪', level: FloatingTipLevel.warning);
      return;
    }
    final console = _console;
    final colors = _colorsFor(console, theme);
    if (colors.isEmpty) {
      floatingTip('当前队伍没有成员', level: FloatingTipLevel.warning);
      return;
    }

    try {
      final multi = console.colorMode.value == RgbColorMode.multi;
      final breath = console.lightState.value == RgbLightState.breath;

      if (!multi && !breath) {
        await protocol.applySingle(
          colors.first,
          brightness: console.deviceBrightness,
        );
        return;
      }

      // 多色常亮也走渐变效果（设备端渲染整条渐变）
      await protocol.applyGradient(
        colors,
        brightness: console.deviceBrightness,
        speed: console.speed.value,
        pixelCount: console.pixelCount.value,
      );
    } catch (e) {
      floatingTip('发送失败：$e', level: FloatingTipLevel.error);
    }
  }

  Future<void> _run(
    Future<void> Function(RgbPeacockProtocol protocol) action,
    String success,
  ) async {
    final protocol = _protocol;
    if (protocol == null) {
      floatingTip('协议未就绪', level: FloatingTipLevel.warning);
      return;
    }
    try {
      await action(protocol);
      floatingTip(success, level: FloatingTipLevel.success);
    } catch (e) {
      floatingTip('发送失败：$e', level: FloatingTipLevel.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final console = _console;

    return Obx(() {
      return ListView(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
        children: [
          _choiceRow<RgbColorMode>(
            values: RgbColorMode.values,
            selected: console.colorMode.value,
            label: (v) => v == RgbColorMode.single ? '单色' : '多色',
            onSelected: (v) {
              console.colorMode.value = v;
              _apply(context, theme);
            },
          ),
          const SizedBox(height: 6),
          _choiceRow<RgbLightState>(
            values: RgbLightState.values,
            selected: console.lightState.value,
            label: (v) => v == RgbLightState.steady ? '常亮' : '呼吸',
            onSelected: (v) {
              console.lightState.value = v;
              _apply(context, theme);
            },
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              SizedBox(
                width: 96,
                child: Text(
                  '亮度 ${console.brightness.value}',
                  style: theme.textTheme.labelSmall,
                ),
              ),
              Expanded(
                child: Slider(
                  value: console.brightness.value.toDouble(),
                  min: 1,
                  max: 1000,
                  divisions: 999,
                  label: '${console.brightness.value}',
                  onChanged: (v) => console.setBrightness(v.round()),
                  onChangeEnd: (_) => _apply(context, theme),
                ),
              ),
            ],
          ),
          Row(
            children: [
              SizedBox(
                width: 96,
                child: Text(
                  '速度 ${console.speed.value}',
                  style: theme.textTheme.labelSmall,
                ),
              ),
              Expanded(
                child: Slider(
                  value: console.speed.value.toDouble(),
                  min: 1,
                  max: 100,
                  divisions: 99,
                  label: '${console.speed.value}',
                  onChanged: (v) => console.setSpeed(v.round()),
                  onChangeEnd: (_) => _apply(context, theme),
                ),
              ),
            ],
          ),
          Row(
            children: [
              SizedBox(
                width: 96,
                child: Text(
                  '方向 ${console.forward.value ? '正向' : '反向'}',
                  style: theme.textTheme.labelSmall,
                ),
              ),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('正向')),
                  ButtonSegment(value: false, label: Text('反向')),
                ],
                selected: {console.forward.value},
                onSelectionChanged: (values) {
                  console.forward.value = values.first;
                  _run(
                    (p) => p.setDirection(console.forward.value),
                    '方向已设置',
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              SizedBox(
                width: 96,
                child: Text('灯珠 ${console.pixelCount.value}', style: theme.textTheme.labelSmall),
              ),
              SizedBox(
                width: 84,
                child: TextFormField(
                  initialValue: '${console.pixelCount.value}',
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    isDense: true,
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                  ),
                  onFieldSubmitted: (text) {
                    final value = int.tryParse(text);
                    if (value == null) return;
                    console.setPixelCount(value);
                    _run(
                      (p) => p.setPixelCount(
                        console.pixelCount.value,
                        console.order.value,
                      ),
                      '灯珠数已设置',
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButton<RgbOrder>(
                  value: console.order.value,
                  isExpanded: true,
                  isDense: true,
                  items: RgbOrder.values
                      .map(
                        (o) => DropdownMenuItem(
                          value: o,
                          child: Text(
                            o.label,
                            style: theme.textTheme.labelSmall,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value == null) return;
                    console.setOrder(value);
                    _run(
                      (p) => p.setPixelCount(
                        console.pixelCount.value,
                        value,
                      ),
                      '颜色顺序已设置',
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                onPressed: () => _run((p) => p.turnOn(), '已开机'),
                icon: const Icon(Icons.light_mode_outlined, size: 18),
                label: const Text('开机'),
              ),
              const SizedBox(width: 4),
              TextButton.icon(
                onPressed: () => _run((p) => p.clear(), '已关灯'),
                icon: const Icon(Icons.lightbulb_outline, size: 18),
                label: const Text('关灯'),
              ),
              const SizedBox(width: 4),
              TextButton.icon(
                onPressed: () => _run((p) => p.turnOff(), '已关机'),
                icon: const Icon(Icons.power_settings_new, size: 18),
                label: const Text('关机'),
              ),
            ],
          ),
        ],
      );
    });
  }

  Widget _choiceRow<T>({
    required List<T> values,
    required T selected,
    required String Function(T) label,
    required ValueChanged<T> onSelected,
  }) {
    return Row(
      children: [
        for (final value in values)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: 4),
              child: ChoiceChip(
                label: SizedBox(
                  width: double.infinity,
                  child: Text(label(value), textAlign: TextAlign.center),
                ),
                selected: value == selected,
                onSelected: (_) => onSelected(value),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
              ),
            ),
          ),
      ],
    );
  }
}

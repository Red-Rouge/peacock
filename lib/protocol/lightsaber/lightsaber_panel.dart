import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:peacock/controller/ble/bluetooth_device.dart';
import 'package:peacock/controller/person/person_controller.dart';
import 'package:peacock/protocol/lightsaber/lightsaber_calibrate_dialog.dart';
import 'package:peacock/protocol/lightsaber/lightsaber_console_controller.dart';
import 'package:peacock/protocol/lightsaber/lightsaber_frame.dart';
import 'package:peacock/protocol/lightsaber/lightsaber_protocol.dart';
import 'package:peacock/protocol/protocol_runtime.dart';
import 'package:peacock/utils/floating_tip.dart';

class LightsaberPanel extends StatelessWidget {
  const LightsaberPanel({super.key, required this.device});

  final DeviceController device;

  LightsaberProtocol? get _protocol {
    final protocol = ProtocolRuntime.to.protocolOf(device);
    return protocol is LightsaberProtocol ? protocol : null;
  }

  LightsaberConsoleController get _console =>
      LightsaberConsoleController.of(device.device.remoteId.str);

  Future<void> _apply(BuildContext context) async {
    final protocol = _protocol;
    if (protocol == null) {
      floatingTip('协议未就绪', level: FloatingTipLevel.warning);
      return;
    }

    final console = _console;
    final person = Get.find<PersonController>();
    final main = console.mainLight.value;
    final effect = console.effect.value;
    final brightness = console.brightness.value;
    final baseColor =
        person.curMember?.color ?? Theme.of(context).colorScheme.primary;
    final color = LightsaberFrame.dim(baseColor, brightness);

    try {
      if (effect == LightsaberEffect.breath) {
        final colors = console.colorMode.value == LightsaberColorMode.multi
            ? person.members
                  .map((m) => LightsaberFrame.dim(m.color, brightness))
                  .toList()
            : <Color>[color];
        if (colors.isEmpty) {
          floatingTip('当前队伍没有成员', level: FloatingTipLevel.warning);
          return;
        }
        // 呼吸只用一个周期参数
        protocol.breathe(
          colors,
          main: main,
          periodMs: console.breathPeriod.value,
          curve: console.breathCurve.value,
        );
        return;
      }

      protocol.stopGradient();

      if (console.colorMode.value == LightsaberColorMode.multi) {
        final colors = person.members
            .map((m) => LightsaberFrame.dim(m.color, brightness))
            .toList();
        if (colors.isEmpty) {
          floatingTip('当前队伍没有成员', level: FloatingTipLevel.warning);
          return;
        }
        await protocol.setColors(
          colors,
          main: main,
          onTime: effect == LightsaberEffect.steady ? 0 : console.onTime.value,
          offTime: effect == LightsaberEffect.steady
              ? 0
              : console.offTime.value,
        );
      } else {
        await protocol.setColor(
          color,
          main: main,
          onTime: effect == LightsaberEffect.steady ? 0 : console.onTime.value,
          offTime: effect == LightsaberEffect.steady
              ? 0
              : console.offTime.value,
        );
      }
    } catch (e) {
      floatingTip('发送失败：$e', level: FloatingTipLevel.error);
    }
  }

  Future<void> _powerOff() async {
    final protocol = _protocol;
    if (protocol == null) return;
    protocol.stopGradient();
    try {
      await protocol.clear();
    } catch (e) {
      floatingTip('关灯失败：$e', level: FloatingTipLevel.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final console = _console;

    return Obx(() {
      final showTiming = console.effect.value != LightsaberEffect.steady;

      return ListView(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
        children: [
          Row(
            children: [
              Expanded(
                child: _choiceRow<LightsaberColorMode>(
                  values: LightsaberColorMode.values,
                  selected: console.colorMode.value,
                  label: (v) => v == LightsaberColorMode.single ? '单色' : '多色',
                  onSelected: (v) {
                    console.colorMode.value = v;
                    _apply(context);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _choiceRow<bool>(
                  values: const [true, false],
                  selected: console.mainLight.value,
                  label: (v) => v ? '主灯' : '预览灯',
                  onSelected: (v) {
                    console.mainLight.value = v;
                    _apply(context);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _choiceRow<LightsaberEffect>(
            values: LightsaberEffect.values,
            selected: console.effect.value,
            label: (v) => switch (v) {
              LightsaberEffect.steady => '常亮',
              LightsaberEffect.flash => '闪烁',
              LightsaberEffect.breath => '呼吸',
            },
            onSelected: (v) {
              console.effect.value = v;
              _apply(context);
            },
          ),
          if (console.effect.value == LightsaberEffect.breath) ...[
            const SizedBox(height: 6),
            _choiceRow<LightsaberBreathCurve>(
              values: LightsaberBreathCurve.values,
              selected: console.breathCurve.value,
              label: (v) => switch (v) {
                LightsaberBreathCurve.smooth => '平滑',
                LightsaberBreathCurve.heartbeat => '心跳',
                LightsaberBreathCurve.pulse => '脉冲',
                LightsaberBreathCurve.step => '阶梯',
                LightsaberBreathCurve.doublePeak => '双峰',
              },
              onSelected: (v) {
                console.breathCurve.value = v;
                _apply(context);
              },
            ),
          ],
          if (showTiming) ...[
            if (console.effect.value == LightsaberEffect.flash) ...[
              _timeSlider(
                theme,
                label: '亮灯',
                value: console.onTime.value,
                onChanged: console.setOnTime,
                onChangeEnd: (_) => _apply(context),
              ),
              _presetRow(
                presets: LightsaberConsoleController.timePresets,
                selected: console.onTime.value,
                onPick: (v) {
                  console.setOnTime(v);
                  _apply(context);
                },
              ),
              _timeSlider(
                theme,
                label: '灭灯',
                value: console.offTime.value,
                onChanged: console.setOffTime,
                onChangeEnd: (_) => _apply(context),
              ),
              _presetRow(
                presets: LightsaberConsoleController.timePresets,
                selected: console.offTime.value,
                onPick: (v) {
                  console.setOffTime(v);
                  _apply(context);
                },
              ),
            ] else ...[
              Row(
                children: [
                  SizedBox(
                    width: 92,
                    child: Text(
                      '周期 ${console.breathPeriod.value}ms',
                      style: theme.textTheme.labelSmall,
                    ),
                  ),
                  Expanded(
                    child: Slider(
                      value: console.breathPeriod.value.toDouble(),
                      min: 250,
                      max: 4000,
                      divisions: 150,
                      label: '${console.breathPeriod.value}',
                      onChanged: (v) => console.setBreathPeriod(v.round()),
                      onChangeEnd: (_) => _apply(context),
                    ),
                  ),
                ],
              ),
              _presetRow(
                presets: LightsaberConsoleController.breathPresets,
                selected: console.breathPeriod.value,
                onPick: (v) {
                  console.setBreathPeriod(v);
                  _apply(context);
                },
              ),
            ],
          ],
          Row(
            children: [
              SizedBox(
                width: 82,
                child: Text(
                  '亮度 ${console.brightness.value.toStringAsFixed(2)}',
                  style: theme.textTheme.labelSmall,
                ),
              ),
              Expanded(
                child: Slider(
                  value: console.brightness.value,
                  min: 0.1,
                  max: 1.0,
                  divisions: 90,
                  onChanged: console.setBrightness,
                  onChangeEnd: (_) => _apply(context),
                ),
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                onPressed: _powerOff,
                icon: const Icon(Icons.power_settings_new, size: 18),
                label: const Text('关灯'),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: _protocol == null
                    ? null
                    : () => showLightsaberCalibrate(
                        context,
                        _protocol!,
                        main: console.mainLight.value,
                      ),
                icon: const Icon(Icons.tune, size: 18),
                label: const Text('校准'),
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

  Widget _presetRow({
    required List<int> presets,
    required int selected,
    required ValueChanged<int> onPick,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          for (final preset in presets)
            ChoiceChip(
              label: Text('$preset'),
              selected: selected == preset,
              showCheckmark: true,
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              onSelected: (_) => onPick(preset),
            ),
        ],
      ),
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
          width: 62,
          child: Text('$label $value', style: theme.textTheme.labelSmall),
        ),
        Expanded(
          child: Slider(
            value: value.toDouble(),
            min: 1,
            max: 1000,
            divisions: 999,
            label: '$value',
            onChanged: (v) => onChanged(v.round()),
            onChangeEnd: onChangeEnd,
          ),
        ),
      ],
    );
  }
}

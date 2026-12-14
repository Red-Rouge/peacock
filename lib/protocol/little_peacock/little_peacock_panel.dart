import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals, setEquals;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:peacock/controller/ble/bluetooth_device.dart';
import 'package:peacock/controller/person/person_controller.dart';
import 'package:peacock/protocol/little_peacock/little_peacock_console.dart';
import 'package:peacock/protocol/little_peacock/little_peacock_presets.dart';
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

  final Set<int> _selectedArms = <int>{};
  final List<Color?> _armColors = List<Color?>.filled(
    _PeacockFanPainter.arms,
    null,
    growable: true,
  );

  void _syncArmSlots() {
    while (_armColors.length < _PeacockFanPainter.arms) {
      _armColors.add(null);
    }
    if (_armColors.length > _PeacockFanPainter.arms) {
      _armColors.removeRange(_PeacockFanPainter.arms, _armColors.length);
    }
  }
  StreamSubscription<Color>? _colorSub;
  Timer? _longPressTimer;
  Offset? _pointerDownPos;
  DateTime? _lastTapAt;
  Offset? _lastTapPos;
  int _lastToggledIndex = -1;
  bool _lastToggledAdded = false;
  bool _sendOnUp = false;
  bool _pendingSend = false;
  Timer? _sendTimer;

  @override
  void initState() {
    super.initState();
    _colorSub = ProtocolRuntime.to.colorSent.listen(_paintSelectedArms);
    unawaited(LittlePeacockPresetStore.instance.ensureLoaded());
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _queryStatus(silent: true),
    );
  }

  @override
  void dispose() {
    _longPressTimer?.cancel();
    _sendTimer?.cancel();
    _colorSub?.cancel();
    super.dispose();
  }

  void _cancelLongPress() {
    _longPressTimer?.cancel();
    _longPressTimer = null;
  }

  void _cancelPendingSend() {
    _pendingSend = false;
    _sendTimer?.cancel();
    _sendTimer = null;
  }

  void _onPointerDown(Size size, Offset point) {
    _pointerDownPos = point;
    _sendOnUp = false;
    _cancelLongPress();
    _longPressTimer = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      _sendOnUp = false;
      _cancelPendingSend();
      setState(() {
        final index = _lastToggledIndex;
        if (index >= 0) {
          if (_lastToggledAdded) {
            _selectedArms.remove(index);
          } else {
            _selectedArms.add(index);
          }
        }
        _lastToggledIndex = -1;
        _armColors.fillRange(0, _armColors.length, null);
      });
    });

    final now = DateTime.now();
    final lastAt = _lastTapAt;
    final lastPos = _lastTapPos;
    if (lastAt != null &&
        lastPos != null &&
        now.difference(lastAt) <= const Duration(milliseconds: 300) &&
        (point - lastPos).distance <= 40) {
      _lastTapAt = null;
      _lastTapPos = null;
      _lastToggledIndex = -1;
      _cancelPendingSend();
      setState(_selectedArms.clear);
      return;
    }

    _lastTapAt = now;
    _lastTapPos = point;

    final center = _PeacockFanPainter.centerOf(size).translate(0, 8);
    if ((point - center).distance <= 28) {
      _lastToggledIndex = -1;
      _sendOnUp = true;
      return;
    }

    _toggleAt(size, point);
  }

  void _toggleAt(Size size, Offset point) {
    final dots = _PeacockFanPainter.dotsOf(size);
    var target = -1;
    for (var i = 0; i < dots.length; i++) {
      if ((dots[i] - point).distance <= 14) {
        target = i;
        break;
      }
    }
    if (target < 0) {
      target = _PeacockFanPainter.barIndexAt(size, point);
    }
    if (target < 0) {
      _lastToggledIndex = -1;
      return;
    }
    setState(() {
      _lastToggledIndex = target;
      if (_selectedArms.remove(target)) {
        _lastToggledAdded = false;
      } else {
        _selectedArms.add(target);
        _lastToggledAdded = true;
      }
    });
  }

  void _paintSelectedArms(Color color) {
    if (_selectedArms.isEmpty || !mounted) return;
    setState(() {
      for (final index in _selectedArms) {
        if (index >= 0 && index < _armColors.length) {
          _armColors[index] = color;
        }
      }
    });
  }

  Future<void> _sendSimulatedDynamic() {
    final base = [for (final c in _armColors) c ?? Colors.black];
    if (base.every((c) => c.toARGB32() == Colors.black.toARGB32())) {
      floatingTip('还没有灯柱颜色', level: FloatingTipLevel.warning);
      return Future<void>.value();
    }

    return _run(
      (p) => p.setVerticalFrames(
        [base],
        onTimeMs: _console.onTimeMs.value,
        offTimeMs: _console.offTimeMs.value,
      ),
      '动态模拟已发送',
    );
  }

  Future<void> _sendArms() async {
    if (_armColors.every((c) => c == null)) {
      floatingTip('还没有灯柱颜色', level: FloatingTipLevel.warning);
      return;
    }
    final colors = [for (final c in _armColors) c ?? Colors.black];
    final protocol = _protocol;
    if (protocol == null) {
      floatingTip('协议未就绪', level: FloatingTipLevel.warning);
      return;
    }
    try {
      await protocol.setVerticalColors(colors, onTimeMs: 0, offTimeMs: 0);
    } catch (e) {
      floatingTip('发送失败：$e', level: FloatingTipLevel.error);
    }
  }

  Future<void> _openPresets() {
    return showDialog<void>(
      context: context,
      builder: (_) => LittlePeacockPresetDialog(
        currentColors: List<Color?>.of(_armColors),
        onApply: _applyPreset,
      ),
    );
  }

  void _applyPreset(LittlePeacockPreset preset) {
    setState(() {
      for (var i = 0; i < _armColors.length; i++) {
        _armColors[i] = i < preset.colors.length ? preset.colors[i] : null;
      }
    });
  }

  Color get _currentColor =>
      _person.curMember?.color ?? Theme.of(context).colorScheme.primary;

  List<Color> get _teamColors => _person.members.map((m) => m.color).toList();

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
    1 => '预充电',
    2 => '快速充电',
    3 => '充电完成',
    _ => 'IO 异常',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final console = _console;
    _syncArmSlots();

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
                    : '电量 ${(battery / 1000).toStringAsFixed(2)}V',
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
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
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
                      label: '动态模拟',
                      icon: Icons.gradient,
                      onTap: _sendSimulatedDynamic,
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: _openPresets,
                icon: const Icon(Icons.palette_outlined, size: 16),
                label: const Text('颜色方案'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            height: 200,
            width: double.infinity,
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.35,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = Size(
                  constraints.maxWidth,
                  constraints.maxHeight,
                );
                return Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (event) =>
                      _onPointerDown(size, event.localPosition),
                  onPointerMove: (event) {
                    final start = _pointerDownPos;
                    if (start != null &&
                        (event.localPosition - start).distance > 12) {
                      _cancelLongPress();
                      _sendOnUp = false;
                      _cancelPendingSend();
                    }
                  },
                  onPointerUp: (_) {
                    _cancelLongPress();
                    if (_sendOnUp) {
                      _sendOnUp = false;
                      _pendingSend = true;
                      _sendTimer?.cancel();
                      _sendTimer = Timer(const Duration(milliseconds: 300), () {
                        if (!mounted || !_pendingSend) return;
                        _pendingSend = false;
                        _sendArms();
                      });
                    }
                  },
                  onPointerCancel: (_) {
                    _cancelLongPress();
                    _sendOnUp = false;
                    _cancelPendingSend();
                  },
                  child: CustomPaint(
                    painter: _PeacockFanPainter(
                      barColor: Colors.grey.shade500,
                      armColors: List<Color?>.of(_armColors),
                      selected: _selectedArms.toSet(),
                      selectedColor: theme.colorScheme.primary,
                      centerColor: _armColors.any((c) => c != null)
                          ? theme.colorScheme.primary
                          : Colors.grey.shade400,
                    ),
                  ),
                );
              },
            ),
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
                onPressed: () => _run((p) => p.clear(), '已关灯'),
                icon: const Icon(Icons.lightbulb_outline, size: 18),
                label: const Text('关灯'),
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

/// 小孔雀造型预览：7 条圆角灯柱从中心向外呈扇形散开
class _PeacockFanPainter extends CustomPainter {
  _PeacockFanPainter({
    required this.barColor,
    required this.armColors,
    required this.selected,
    required this.selectedColor,
    required this.centerColor,
  });

  final Color barColor;
  final List<Color?> armColors;
  final Set<int> selected;
  final Color selectedColor;
  final Color centerColor;

  static const int arms = 7;
  static const double inner = 60.0;
  static const double thickness = 12.0;
  static const double dotRadius = 46.0;

  static Offset centerOf(Size size) =>
      Offset(size.width / 2, size.height * 0.92);

  static List<Offset> dotsOf(Size size) {
    final center = centerOf(size);
    return [
      for (var a = 0; a < arms; a++)
        center +
            Offset(
              math.cos(math.pi * a / (arms - 1)) * dotRadius,
              -math.sin(math.pi * a / (arms - 1)) * dotRadius,
            ),
    ];
  }

  /// 点击位置命中的灯柱下标，未命中返回 -1
  static int barIndexAt(Size size, Offset point) {
    final center = centerOf(size);
    final maxRadius = math.min(size.width * 0.49, center.dy - 6);
    final v = point - center;

    for (var a = 0; a < arms; a++) {
      final angle = math.pi * a / (arms - 1);
      final dir = Offset(math.cos(angle), -math.sin(angle));
      final along = v.dx * dir.dx + v.dy * dir.dy;
      final across = (v.dx * dir.dy - v.dy * dir.dx).abs();
      if (along >= inner &&
          along <= maxRadius + thickness / 2 &&
          across <= thickness / 2 + 8) {
        return a;
      }
    }
    return -1;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = centerOf(size);
    final maxRadius = math.min(size.width * 0.49, center.dy - 6);
    final length = maxRadius - inner;
    final mid = (inner + maxRadius) / 2;

    for (var a = 0; a < arms; a++) {
      final angle = math.pi * a / (arms - 1);
      final pos =
          center + Offset(math.cos(angle) * mid, -math.sin(angle) * mid);
      final bar = Paint()
        ..color = (a < armColors.length ? armColors[a] : null) ?? barColor;

      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(-angle);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: length, height: thickness),
          const Radius.circular(thickness / 2),
        ),
        bar,
      );
      canvas.restore();
    }

    canvas.drawArc(
      Rect.fromCircle(center: center.translate(0, 8), radius: 22),
      math.pi,
      math.pi,
      true,
      Paint()..color = centerColor,
    );

    final dots = dotsOf(size);
    for (var i = 0; i < dots.length; i++) {
      final isOn = selected.contains(i);
      canvas.drawCircle(
        dots[i],
        7,
        Paint()..color = isOn ? selectedColor : Colors.grey.shade400,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PeacockFanPainter oldDelegate) =>
      oldDelegate.barColor != barColor ||
      oldDelegate.selectedColor != selectedColor ||
      oldDelegate.centerColor != centerColor ||
      !listEquals(oldDelegate.armColors, armColors) ||
      !setEquals(oldDelegate.selected, selected);
}

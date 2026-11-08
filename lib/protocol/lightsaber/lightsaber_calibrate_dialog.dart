import 'package:flutter/material.dart';
import 'package:peacock/protocol/lightsaber/lightsaber_protocol.dart';

Future<void> showLightsaberCalibrate(
  BuildContext context,
  LightsaberProtocol protocol, {
  required bool main,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _CalibrateDialog(protocol: protocol, main: main),
  );
}

class _CalibrateDialog extends StatefulWidget {
  const _CalibrateDialog({required this.protocol, required this.main});

  final LightsaberProtocol protocol;
  final bool main;

  @override
  State<_CalibrateDialog> createState() => _CalibrateDialogState();
}

class _CalibrateDialogState extends State<_CalibrateDialog> {
  double gammaR = 2.5;
  double gammaG = 2.5;
  double gammaB = 2.2;
  double ratioR = 1.0;
  double ratioG = 0.85;
  double ratioB = 1.0;
  double offset = 0;
  bool sending = false;

  Future<void> _send() async {
    setState(() => sending = true);
    try {
      await widget.protocol.calibrate(
        main: widget.main,
        gammaR: gammaR,
        gammaG: gammaG,
        gammaB: gammaB,
        ratioR: ratioR,
        ratioG: ratioG,
        ratioB: ratioB,
        offset: offset,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('校准失败：$e')));
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('校准'),
      content: SizedBox(
        width: double.maxFinite,
        child: ListView(
          shrinkWrap: true,
          children: [
            _slider('Gamma R', gammaR, 1, 5, (v) => setState(() => gammaR = v)),
            _slider('Gamma G', gammaG, 1, 5, (v) => setState(() => gammaG = v)),
            _slider('Gamma B', gammaB, 1, 5, (v) => setState(() => gammaB = v)),
            _slider('Ratio R', ratioR, 0, 2, (v) => setState(() => ratioR = v)),
            _slider('Ratio G', ratioG, 0, 2, (v) => setState(() => ratioG = v)),
            _slider('Ratio B', ratioB, 0, 2, (v) => setState(() => ratioB = v)),
            _slider(
              'Offset',
              offset,
              -8192,
              8192,
              (v) => setState(() => offset = v.roundToDouble()),
              divisions: 64,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: sending ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: sending ? null : _send,
          child: Text(sending ? '发送中…' : '发送'),
        ),
      ],
    );
  }

  Widget _slider(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged, {
    int? divisions,
  }) {
    return Row(
      children: [
        SizedBox(width: 72, child: Text(label, style: const TextStyle(fontSize: 12))),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions ?? 40,
            label: value.toStringAsFixed(2),
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

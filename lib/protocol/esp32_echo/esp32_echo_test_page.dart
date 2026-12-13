import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:get/get.dart';
import 'package:peacock/controller/ble/ble_exception.dart';
import 'package:peacock/controller/ble/bluetooth_device.dart';
import 'package:peacock/protocol/esp32_echo/esp32_echo_protocol.dart';
import 'package:peacock/protocol/protocol_runtime.dart';
import 'package:peacock/utils/floating_tip.dart';

/// ESP32 测试设备的专用测试界面：
/// 顶部选服务/特征并手动绑定，中间看接收，底部发送。
class Esp32EchoTestPage extends StatefulWidget {
  const Esp32EchoTestPage({super.key, required this.device});

  final DeviceController device;

  @override
  State<Esp32EchoTestPage> createState() => _Esp32EchoTestPageState();
}

class _LogEntry {
  _LogEntry(this.kind, this.bytes) : time = DateTime.now();

  final String kind;
  final List<int> bytes;
  final DateTime time;

  String get hex => bytes
      .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
      .join(' ');

  String get text {
    final printable = bytes.every(
      (b) => b == 0x0A || b == 0x0D || (b >= 0x20 && b < 0x7F),
    );
    return printable ? utf8.decode(bytes, allowMalformed: true) : '';
  }

  String get clock =>
      '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}:'
      '${time.second.toString().padLeft(2, '0')}';
}

class _Esp32EchoTestPageState extends State<Esp32EchoTestPage> {
  Esp32EchoProtocol? _protocol;
  StreamSubscription<List<int>>? _sub;

  final List<_LogEntry> _logs = [];
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();

  List<BluetoothService> _services = const [];
  BluetoothService? _service;
  BluetoothCharacteristic? _write;
  BluetoothCharacteristic? _notify;

  bool _bound = false;
  bool _hexMode = true;
  bool _waitReply = false;
  bool _sending = false;

  // 高速发送状态
  bool _stressRunning = false;
  bool _stressStop = false;
  int _stressSentPackets = 0;
  int _stressSentBytes = 0;
  int _stressRecvPackets = 0;
  int _stressRecvBytes = 0;
  int _stressFailures = 0;
  DateTime? _stressStart;
  Timer? _stressUiTimer;

  @override
  void initState() {
    super.initState();
    final protocol = ProtocolRuntime.to.protocolOf(widget.device);
    if (protocol is Esp32EchoProtocol) {
      _protocol = protocol;
      _sub = protocol.received.listen((frame) {
        if (_stressRunning) {
          _stressRecvPackets++;
          _stressRecvBytes += frame.length;
          return;
        }
        _addLog('接收', frame);
      });
    }
    _services = _protocol?.services ?? const [];
    _pickDefaults();
    _bound = widget.device.channelsReady;
  }

  @override
  void dispose() {
    _stressUiTimer?.cancel();
    _sub?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _pickDefaults() {
    if (_services.isEmpty) return;
    BluetoothService? chosen;
    for (final service in _services) {
      if (service.characteristics.any(_writable)) {
        chosen = service;
        break;
      }
    }
    chosen ??= _services.first;
    _service = chosen;
    _write = chosen.characteristics.where(_writable).firstOrNull;
    _notify = chosen.characteristics.where(_notifiable).firstOrNull;
  }

  static bool _writable(BluetoothCharacteristic c) =>
      c.properties.write || c.properties.writeWithoutResponse;

  static bool _notifiable(BluetoothCharacteristic c) =>
      c.properties.notify || c.properties.indicate;

  void _addLog(String kind, List<int> bytes) {
    if (!mounted) return;
    setState(() => _logs.add(_LogEntry(kind, bytes)));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _refreshServices() async {
    try {
      await _protocol?.bootstrap();
      if (!mounted) return;
      setState(() {
        _services = _protocol?.services ?? const [];
        _pickDefaults();
      });
      floatingTip('服务列表已刷新', level: FloatingTipLevel.success);
    } catch (e) {
      floatingTip('刷新失败：$e', level: FloatingTipLevel.error);
    }
  }

  Future<void> _bind() async {
    final write = _write;
    if (write == null) return;
    try {
      await widget.device.attachChannels(
        write: write,
        notify: _notify,
        remember: true,
      );
      if (!mounted) return;
      setState(() => _bound = widget.device.channelsReady);
      floatingTip(
        _bound ? '通道已绑定' : '绑定未生效，检查特征属性',
        level: _bound ? FloatingTipLevel.success : FloatingTipLevel.warning,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _bound = false);
      floatingTip('绑定失败：$e', level: FloatingTipLevel.error);
    }
  }

  List<int>? _parseInput() {
    final raw = _input.text.trim();
    if (raw.isEmpty) return null;
    if (!_hexMode) return utf8.encode(raw);

    final cleaned = raw
        .replaceAll(RegExp(r'0x', caseSensitive: false), '')
        .replaceAll(RegExp(r'[,;\s]'), '');
    if (cleaned.isEmpty || cleaned.length.isOdd) return null;
    final result = <int>[];
    for (var i = 0; i < cleaned.length; i += 2) {
      final value = int.tryParse(cleaned.substring(i, i + 2), radix: 16);
      if (value == null) return null;
      result.add(value);
    }
    return result;
  }

  Future<void> _send() async {
    final protocol = _protocol;
    if (protocol == null) {
      floatingTip('协议未就绪', level: FloatingTipLevel.warning);
      return;
    }
    if (!_bound) {
      floatingTip('先选择特征并绑定通道', level: FloatingTipLevel.warning);
      return;
    }
    final bytes = _parseInput();
    if (bytes == null || bytes.isEmpty) {
      floatingTip(
        _hexMode ? '十六进制格式不对（示例：AA 55 01）' : '输入为空',
        level: FloatingTipLevel.warning,
      );
      return;
    }

    setState(() => _sending = true);
    _addLog('发送', bytes);
    try {
      if (_waitReply) {
        final reply = await protocol.echo(bytes, timeoutSeconds: 3);
        _addLog('接收', reply);
      } else {
        await protocol.send(bytes);
      }
    } on BleException catch (e) {
      if (e.code == BleErrorCode.responseTimeout) {
        floatingTip(
          '等待回显超时：3 秒内没有收到通知，检查通知特征是否已绑定',
          level: FloatingTipLevel.warning,
        );
      } else {
        floatingTip('发送失败：${e.message}', level: FloatingTipLevel.error);
      }
    } catch (e) {
      floatingTip('发送失败：$e', level: FloatingTipLevel.error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  // ---------------- 高速发送 ----------------

  Future<void> _openStressDialog() async {
    if (_protocol == null) {
      floatingTip('协议未就绪', level: FloatingTipLevel.warning);
      return;
    }
    if (!_bound) {
      floatingTip('先选择特征并绑定通道', level: FloatingTipLevel.warning);
      return;
    }
    final config = await showDialog<_StressConfig>(
      context: context,
      builder: (_) => _StressDialog(
        initialText: _input.text,
        hexMode: _hexMode,
      ),
    );
    if (config == null || !mounted) return;
    await _runStress(config);
  }

  Future<void> _runStress(_StressConfig config) async {
    final protocol = _protocol;
    if (protocol == null) return;

    setState(() {
      _stressRunning = true;
      _stressStop = false;
      _stressSentPackets = 0;
      _stressSentBytes = 0;
      _stressRecvPackets = 0;
      _stressRecvBytes = 0;
      _stressFailures = 0;
      _stressStart = DateTime.now();
    });

    _stressUiTimer?.cancel();
    _stressUiTimer = Timer.periodic(const Duration(milliseconds: 120), (_) {
      if (mounted) setState(() {});
    });

    final interval = config.pps > 0
        ? Duration(microseconds: (1000000 / config.pps).round())
        : Duration.zero;

    try {
      for (var i = 0; i < config.count && !_stressStop; i++) {
        final watch = Stopwatch()..start();
        if (config.waitReply) {
          try {
            final reply = await protocol.echo(
              config.bytes,
              timeoutSeconds: 2,
            );
            _stressRecvPackets++;
            _stressRecvBytes += reply.length;
          } catch (_) {
            _stressFailures++;
          }
        } else {
          try {
            await protocol.send(config.bytes);
          } catch (_) {
            _stressFailures++;
          }
        }
        _stressSentPackets++;
        _stressSentBytes += config.bytes.length;

        final remaining = interval - watch.elapsed;
        if (remaining > Duration.zero) {
          await Future<void>.delayed(remaining);
        }
      }
    } finally {
      _stressUiTimer?.cancel();
      _stressUiTimer = null;
      final elapsed = DateTime.now().difference(
        _stressStart ?? DateTime.now(),
      );
      if (mounted) setState(() => _stressRunning = false);
      if (mounted) _showStressResult(elapsed, config);
    }
  }

  void _showStressResult(Duration elapsed, _StressConfig config) {
    final seconds = elapsed.inMilliseconds / 1000.0;
    final safe = seconds <= 0 ? 1.0 : seconds;
    final sentPps = _stressSentPackets / safe;
    final recvPps = _stressRecvPackets / safe;
    final sentBps = _stressSentBytes / safe;
    final recvBps = _stressRecvBytes / safe;

    showDialog<void>(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return AlertDialog(
          title: const Text('高速发送结果'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _resultRow(theme, '模式', config.waitReply ? '等回显' : '无回显'),
              _resultRow(theme, '包长', '${config.bytes.length} 字节'),
              _resultRow(
                theme,
                '发送',
                '$_stressSentPackets 包 / ${_fmtBytes(_stressSentBytes)}',
              ),
              _resultRow(
                theme,
                '接收',
                '$_stressRecvPackets 包 / ${_fmtBytes(_stressRecvBytes)}',
              ),
              _resultRow(theme, '失败/超时', '$_stressFailures'),
              _resultRow(theme, '耗时', '${seconds.toStringAsFixed(2)} s'),
              const Divider(),
              _resultRow(
                theme,
                '发送速率',
                '${sentPps.toStringAsFixed(1)} 包/s · '
                    '${(_fmtRate(sentBps))}',
              ),
              _resultRow(
                theme,
                '接收速率',
                '${recvPps.toStringAsFixed(1)} 包/s · '
                    '${(_fmtRate(recvBps))}',
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('关闭'),
            ),
          ],
        );
      },
    );
  }

  Widget _resultRow(ThemeData theme, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.hintColor,
              ),
            ),
          ),
          Expanded(child: Text(value, style: theme.textTheme.bodySmall)),
        ],
      ),
    );
  }

  static String _fmtBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(2)} MB';
  }

  static String _fmtRate(double bytesPerSecond) {
    if (bytesPerSecond < 1024) return '${bytesPerSecond.toStringAsFixed(0)} B/s';
    if (bytesPerSecond < 1024 * 1024) {
      return '${(bytesPerSecond / 1024).toStringAsFixed(1)} KB/s';
    }
    return '${(bytesPerSecond / 1024 / 1024).toStringAsFixed(2)} MB/s';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Obx(() {
          final (label, color) = _status();
          return Row(
            children: [
              Flexible(
                child: Text(device.deviceName, overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(width: 8),
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(color: color),
              ),
            ],
          );
        }),
      ),
      body: Column(
        children: [
          _buildSelector(theme),
          const Divider(height: 1),
          if (_stressRunning) _buildStressBanner(theme),
          Expanded(child: _buildLog(theme)),
          _buildComposer(theme),
        ],
      ),
    );
  }

  DeviceController get device => widget.device;

  (String, Color) _status() {
    if (device.reconnecting.value) return ('重连中…', Colors.orange);
    if (device.isConnecting.value) return ('连接中…', Colors.orange);
    if (device.isConnected) return ('已连接', Colors.green);
    if (device.isDisconnected) return ('未连接', Colors.grey);
    return ('断开中…', Colors.orange);
  }

  Widget _buildSelector(ThemeData theme) {
    final services = _services;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (services.isEmpty)
            Text(
              '没有拿到服务列表，点「刷新」重新发现',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.hintColor,
              ),
            )
          else ...[
            _dropdown<BluetoothService>(
              label: '服务',
              value: _service,
              items: services
                  .map(
                    (s) => DropdownMenuItem(
                      value: s,
                      child: Text(
                        s.serviceUuid.str,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (s) {
                if (s == null) return;
                setState(() {
                  _service = s;
                  _write = s.characteristics.where(_writable).firstOrNull;
                  _notify = s.characteristics.where(_notifiable).firstOrNull;
                });
              },
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _dropdown<BluetoothCharacteristic>(
                    label: '写入特征',
                    value: _write,
                    items: (_service?.characteristics ?? const [])
                        .where(_writable)
                        .map(
                          (c) => DropdownMenuItem(
                            value: c,
                            child: Text(
                              '${c.characteristicUuid.str} ${_props(c)}',
                              style: theme.textTheme.labelSmall,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (c) => setState(() => _write = c),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _dropdown<BluetoothCharacteristic?>(
                    label: '通知特征（可选）',
                    value: _notify,
                    items: [
                      const DropdownMenuItem<BluetoothCharacteristic?>(
                        value: null,
                        child: Text('不绑定', style: TextStyle(fontSize: 12)),
                      ),
                      ...(_service?.characteristics ?? const [])
                          .where(_notifiable)
                          .map(
                            (c) => DropdownMenuItem<BluetoothCharacteristic?>(
                              value: c,
                              child: Text(
                                '${c.characteristicUuid.str} ${_props(c)}',
                                style: theme.textTheme.labelSmall,
                              ),
                            ),
                          ),
                    ],
                    onChanged: (c) => setState(() => _notify = c),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${_bound ? '已绑定' : '未绑定'} · MTU ${device.mtu.value}B',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: _bound ? Colors.green : theme.hintColor,
                  ),
                ),
              ),
              TextButton(onPressed: _refreshServices, child: const Text('刷新')),
              const SizedBox(width: 4),
              FilledButton(
                onPressed: _write == null ? null : _bind,
                child: const Text('绑定'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _dropdown<T>({
    required String label,
    required T? value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          isDense: true,
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }

  static String _props(BluetoothCharacteristic c) {
    final p = c.properties;
    return [
      if (p.write) 'w',
      if (p.writeWithoutResponse) 'wnr',
      if (p.notify) 'n',
      if (p.indicate) 'i',
    ].join(',');
  }

  Widget _buildLog(ThemeData theme) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
          child: Row(
            children: [
              Text(
                '收发记录 ${_logs.length} 条',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.hintColor,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: _logs.isEmpty ? null : () => setState(_logs.clear),
                icon: const Icon(Icons.clear_all, size: 18),
                label: const Text('清空'),
              ),
            ],
          ),
        ),
        Expanded(
          child: _logs.isEmpty
              ? Center(
                  child: Text(
                    '还没有收发数据',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.hintColor,
                    ),
                  ),
                )
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  itemCount: _logs.length,
                  itemBuilder: (context, index) =>
                      _logTile(theme, _logs[index]),
                ),
        ),
      ],
    );
  }

  Widget _logTile(ThemeData theme, _LogEntry entry) {
    final isSend = entry.kind == '发送';
    final color = isSend ? theme.colorScheme.primary : Colors.green;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            entry.clock,
            style: theme.textTheme.labelSmall?.copyWith(color: theme.hintColor),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              entry.kind,
              style: theme.textTheme.labelSmall?.copyWith(color: color),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: SelectableText(
              entry.hex,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStressBanner(ThemeData theme) {
    final elapsed = DateTime.now().difference(_stressStart ?? DateTime.now());
    return Container(
      width: double.infinity,
      color: theme.colorScheme.primaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        children: [
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '高速发送中 · 已发 $_stressSentPackets / 已收 $_stressRecvPackets'
              ' · ${elapsed.inSeconds}s',
              style: theme.textTheme.labelSmall,
            ),
          ),
          TextButton(
            onPressed: () => setState(() => _stressStop = true),
            child: const Text('停止'),
          ),
        ],
      ),
    );
  }

  Widget _buildComposer(ThemeData theme) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('HEX')),
                    ButtonSegment(value: false, label: Text('文本')),
                  ],
                  selected: {_hexMode},
                  onSelectionChanged: (values) {
                    setState(() => _hexMode = values.first);
                  },
                ),
                const Spacer(),
                Row(
                  children: [
                    Checkbox(
                      value: _waitReply,
                      visualDensity: VisualDensity.compact,
                      onChanged: (value) {
                        setState(() => _waitReply = value ?? false);
                      },
                    ),
                    Text('等待回显', style: theme.textTheme.labelSmall),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    minLines: 1,
                    maxLines: 3,
                    style: theme.textTheme.bodySmall,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: _hexMode ? '例如 AA 55 01 02' : '输入要发送的文本',
                      border: const OutlineInputBorder(),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      suffixIcon: IconButton(
                        tooltip: '清空输入',
                        onPressed: () => _input.clear(),
                        icon: const Icon(Icons.backspace_outlined, size: 18),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  onPressed: _stressRunning ? null : _openStressDialog,
                  icon: const Icon(Icons.speed),
                  tooltip: '高速发送',
                ),
                const SizedBox(width: 6),
                IconButton.filled(
                  onPressed: (_sending || _stressRunning) ? null : _send,
                  icon: Icon(_sending ? Icons.hourglass_top : Icons.send),
                  tooltip: '发送',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StressConfig {
  const _StressConfig({
    required this.bytes,
    required this.count,
    required this.pps,
    required this.waitReply,
  });

  final List<int> bytes;
  final int count;
  final int pps;
  final bool waitReply;
}

class _StressDialog extends StatefulWidget {
  const _StressDialog({required this.initialText, required this.hexMode});

  final String initialText;
  final bool hexMode;

  @override
  State<_StressDialog> createState() => _StressDialogState();
}

class _StressDialogState extends State<_StressDialog> {
  late final TextEditingController _data;
  late final TextEditingController _count;
  late final TextEditingController _pps;
  late bool _hex;
  bool _waitReply = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _data = TextEditingController(text: widget.initialText);
    _count = TextEditingController(text: '200');
    _pps = TextEditingController(text: '50');
    _hex = widget.hexMode;
  }

  @override
  void dispose() {
    _data.dispose();
    _count.dispose();
    _pps.dispose();
    super.dispose();
  }

  List<int>? _parseData() {
    final raw = _data.text.trim();
    if (raw.isEmpty) return null;
    if (!_hex) return utf8.encode(raw);

    final cleaned = raw
        .replaceAll(RegExp(r'0x', caseSensitive: false), '')
        .replaceAll(RegExp(r'[,;\s]'), '');
    if (cleaned.isEmpty || cleaned.length.isOdd) return null;
    final result = <int>[];
    for (var i = 0; i < cleaned.length; i += 2) {
      final value = int.tryParse(cleaned.substring(i, i + 2), radix: 16);
      if (value == null) return null;
      result.add(value);
    }
    return result;
  }

  void _start() {
    final bytes = _parseData();
    if (bytes == null || bytes.isEmpty) {
      setState(() => _error = '数据格式不对');
      return;
    }
    final count = int.tryParse(_count.text.trim());
    if (count == null || count < 1 || count > 100000) {
      setState(() => _error = '包数需要在 1 ~ 100000 之间');
      return;
    }
    final pps = int.tryParse(_pps.text.trim());
    if (pps == null || pps < 1 || pps > 2000) {
      setState(() => _error = '速率需要在 1 ~ 2000 包/秒之间');
      return;
    }
    Navigator.of(context).pop(
      _StressConfig(
        bytes: bytes,
        count: count,
        pps: pps,
        waitReply: _waitReply,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AlertDialog(
      title: const Text('高速发送'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('HEX')),
                ButtonSegment(value: false, label: Text('文本')),
              ],
              selected: {_hex},
              onSelectionChanged: (values) {
                setState(() => _hex = values.first);
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _data,
              minLines: 1,
              maxLines: 3,
              style: theme.textTheme.bodySmall,
              decoration: InputDecoration(
                labelText: '数据内容',
                isDense: true,
                hintText: _hex ? '例如 AA 55 01 02' : '输入要重复发送的文本',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _count,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '包数',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _pps,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '速率（包/秒）',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text('回显模式', style: theme.textTheme.labelMedium),
            const SizedBox(height: 6),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('无回显')),
                ButtonSegment(value: true, label: Text('等回显')),
              ],
              selected: {_waitReply},
              onSelectionChanged: (values) {
                setState(() => _waitReply = values.first);
              },
            ),
            const SizedBox(height: 6),
            Text(
              '等回显：收到设备数据后才发下一包，实际速率受往返延迟限制；'
              '无回显：按设定速率连续写入。',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.hintColor,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _start, child: const Text('开始')),
      ],
    );
  }
}

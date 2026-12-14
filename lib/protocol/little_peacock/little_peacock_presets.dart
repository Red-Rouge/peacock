import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:peacock/data/json_store.dart';
import 'package:peacock/utils/floating_tip.dart';

class LittlePeacockPreset {
  LittlePeacockPreset({
    required this.id,
    required this.name,
    required this.colors,
  });

  final int id;
  final String name;
  final List<Color?> colors;
}

class LittlePeacockPresetStore {
  LittlePeacockPresetStore._();

  static final LittlePeacockPresetStore instance =
      LittlePeacockPresetStore._();

  final JsonStore _store = JsonStore(key: 'little_peacock_presets_v1');
  final RxList<LittlePeacockPreset> presets = <LittlePeacockPreset>[].obs;
  bool _loaded = false;

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    final doc = await _store.load();
    final raw = doc['presets'];
    final loaded = <LittlePeacockPreset>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is! Map) continue;
        final id = item['id'];
        final name = item['name'];
        final colors = item['colors'];
        if (id is! int || name is! String) continue;
        final parsed = <Color?>[];
        if (colors is List) {
          for (final value in colors) {
            parsed.add(value is int ? Color(value) : null);
          }
        }
        loaded.add(
          LittlePeacockPreset(id: id, name: name, colors: parsed),
        );
      }
    }
    presets.assignAll(loaded);
  }

  Future<LittlePeacockPreset> save(
    List<Color?> colors, {
    required String name,
    bool overwrite = false,
  }) async {
    await ensureLoaded();
    final trimmed = name.trim();

    LittlePeacockPreset? existing;
    for (final preset in presets) {
      if (preset.name == trimmed) {
        existing = preset;
        break;
      }
    }

    final next = <LittlePeacockPreset>[];
    if (existing != null && overwrite) {
      for (final preset in presets) {
        next.add(
          preset.id == existing.id
              ? LittlePeacockPreset(
                  id: preset.id,
                  name: trimmed,
                  colors: List<Color?>.of(colors),
                )
              : preset,
        );
      }
      final updated = next.firstWhere((p) => p.id == existing!.id);
      await _persist(next);
      presets.assignAll(next);
      return updated;
    }

    final id = presets.isEmpty
        ? 1
        : presets.map((p) => p.id).reduce(math.max) + 1;
    final preset = LittlePeacockPreset(
      id: id,
      name: trimmed,
      colors: List<Color?>.of(colors),
    );
    next
      ..addAll(presets)
      ..add(preset);
    await _persist(next);
    presets.assignAll(next);
    return preset;
  }

  bool hasName(String name) =>
      presets.any((preset) => preset.name == name.trim());

  Future<void> remove(int id) async {
    await ensureLoaded();
    final next = presets.where((p) => p.id != id).toList();
    await _persist(next);
    presets.assignAll(next);
  }

  Future<void> _persist(List<LittlePeacockPreset> list) {
    return _store.update((doc) {
      doc['presets'] = [
        for (final preset in list)
          {
            'id': preset.id,
            'name': preset.name,
            'colors': [for (final color in preset.colors) color?.toARGB32()],
          },
      ];
      return doc;
    });
  }
}

class LittlePeacockPresetDialog extends StatelessWidget {
  const LittlePeacockPresetDialog({
    super.key,
    required this.currentColors,
    required this.onApply,
  });

  final List<Color?> currentColors;
  final ValueChanged<LittlePeacockPreset> onApply;

  Future<void> _save(BuildContext context) async {
    if (currentColors.every((c) => c == null)) {
      floatingTip('当前没有灯柱颜色', level: FloatingTipLevel.warning);
      return;
    }
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const SavePresetDialog(),
    );
    if (name == null) return;
    if (name.isEmpty) {
      floatingTip('方案名称不能为空', level: FloatingTipLevel.warning);
      return;
    }

    final store = LittlePeacockPresetStore.instance;
    var overwrite = false;
    if (store.hasName(name)) {
      if (!context.mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('覆盖同名方案？'),
          content: Text('已经有一个叫「$name」的方案，继续保存会替换掉原来的颜色。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('覆盖'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      overwrite = true;
    }

    try {
      await store.save(
        List<Color?>.of(currentColors),
        name: name,
        overwrite: overwrite,
      );
      floatingTip('已保存「$name」', level: FloatingTipLevel.success);
    } catch (e) {
      floatingTip('保存失败：$e', level: FloatingTipLevel.error);
    }
  }

  Future<void> _delete(BuildContext context, LittlePeacockPreset preset) async {
    try {
      await LittlePeacockPresetStore.instance.remove(preset.id);
      floatingTip('已删除「${preset.name}」', level: FloatingTipLevel.success);
    } catch (e) {
      floatingTip('删除失败：$e', level: FloatingTipLevel.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final store = LittlePeacockPresetStore.instance;

    return AlertDialog(
      title: const Text('颜色方案'),
      contentPadding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      content: SizedBox(
        width: double.maxFinite,
        height: 240,
        child: Obx(() {
          final presets = store.presets;
          if (presets.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.palette_outlined, size: 40, color: theme.hintColor),
                  const SizedBox(height: 8),
                  Text('还没有保存的颜色方案', style: theme.textTheme.bodySmall),
                ],
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: 4),
            itemCount: presets.length,
            itemBuilder: (context, index) {
              final preset = presets[index];
              return ListTile(
                dense: true,
                leading: Icon(
                  Icons.palette_outlined,
                  color: theme.colorScheme.primary,
                ),
                title: Text(preset.name),
                trailing: IconButton(
                  tooltip: '删除',
                  icon: const Icon(Icons.delete_outline, size: 20),
                  onPressed: () => _delete(context, preset),
                ),
                onTap: () {
                  onApply(preset);
                  Navigator.of(context).pop();
                },
              );
            },
          );
        }),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
        TextButton.icon(
          onPressed: () => _save(context),
          icon: const Icon(Icons.save_outlined, size: 18),
          label: const Text('保存当前'),
        ),
      ],
    );
  }
}

class SavePresetDialog extends StatefulWidget {
  const SavePresetDialog({super.key});

  @override
  State<SavePresetDialog> createState() => _SavePresetDialogState();
}

class _SavePresetDialogState extends State<SavePresetDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AlertDialog(
      title: const Text('保存颜色方案'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: const InputDecoration(
          hintText: '请输入方案名称（同名覆盖）',
          border: OutlineInputBorder(),
          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
        textInputAction: TextInputAction.done,
        onSubmitted: (value) => Navigator.pop(context, value.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          child: Text(
            '保存',
            style: TextStyle(color: theme.colorScheme.primary),
          ),
        ),
      ],
    );
  }
}

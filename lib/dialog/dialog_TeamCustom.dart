import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:peacock/controller/person/person_controller.dart';
import 'package:peacock/data/person.dart';
import 'package:peacock/utils/floating_tip.dart';

class CustomTeam extends StatelessWidget {
  const CustomTeam({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<PersonController>();
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Obx(() {
            if (controller.savedNames.isEmpty) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.inbox, size: 40, color: theme.hintColor),
                    const SizedBox(height: 8),
                    Text('还没有保存的队伍', style: theme.textTheme.bodySmall),
                  ],
                ),
              );
            }
            return ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 4),
              itemCount: controller.savedNames.length,
              itemBuilder: (context, index) {
                return CustomTeamItem(
                  listName: controller.savedNames[index],
                  controller: controller,
                );
              },
            );
          }),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: SaveListButton(controller: controller),
        ),
      ],
    );
  }
}

class CustomTeamItem extends StatelessWidget {
  const CustomTeamItem({
    super.key,
    required this.listName,
    required this.controller,
  });

  final String listName;
  final PersonController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: ListTile(
        dense: true,
        leading: Icon(Icons.folder_open, color: theme.colorScheme.primary),
        title: Text(listName),
        trailing: IconButton(
          tooltip: '删除',
          icon: const Icon(Icons.delete_outline, size: 20),
          onPressed: () => _confirmDelete(context),
        ),
        onTap: () => _load(context),
      ),
    );
  }

  Future<void> _load(BuildContext context) async {
    try {
      await controller.loadList(listName);
      floatingTip(
        '已读取「$listName」（${controller.memberCount} 人）',
        level: FloatingTipLevel.success,
      );
      if (context.mounted) Navigator.of(context).pop();
    } on PersonException catch (e) {
      floatingTip(e.friendly, level: FloatingTipLevel.error);
    } catch (e) {
      floatingTip('读取失败：$e', level: FloatingTipLevel.error);
    }
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) =>
          ListMemberDialog(listName: listName, controller: controller),
    );
    if (confirm != true || !context.mounted) return;

    try {
      await controller.deleteList(listName);
      floatingTip('已删除「$listName」', level: FloatingTipLevel.success);
    } on PersonException catch (e) {
      floatingTip(e.friendly, level: FloatingTipLevel.error);
    } catch (e) {
      floatingTip('删除失败：$e', level: FloatingTipLevel.error);
    }
  }
}

/// 删除前的预览：把该存档的成员摊开看一眼。
class ListMemberDialog extends StatefulWidget {
  const ListMemberDialog({
    super.key,
    required this.listName,
    required this.controller,
  });

  final String listName;
  final PersonController controller;

  @override
  State<ListMemberDialog> createState() => _ListMemberDialogState();
}

class _ListMemberDialogState extends State<ListMemberDialog> {
  List<Member>? _members;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      // peekList 只预览，不会覆盖当前正在编辑的队伍
      final list = await widget.controller.peekList(widget.listName);
      if (mounted) setState(() => _members = list);
    } on PersonException catch (e) {
      floatingTip(e.friendly, level: FloatingTipLevel.error);
    } catch (e) {
      floatingTip('加载成员失败：$e', level: FloatingTipLevel.error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final members = _members;
    final width = MediaQuery.of(context).size.width - 40;

    return AlertDialog(
      title: Text('「${widget.listName}」成员'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (members == null || members.isEmpty)
            Text('无成员数据', style: theme.textTheme.bodySmall)
          else
            SizedBox(
              width: width,
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const ClampingScrollPhysics(),
                itemCount: members.length,
                separatorBuilder: (context, index) => const SizedBox(width: 8),
                itemBuilder: (context, index) =>
                    CircularDisplayItem(member: members[index], size: 44),
              ),
            ),
          const SizedBox(height: 12),
          Text('是否确认删除该队伍？', style: TextStyle(color: Colors.red[600])),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text('取消', style: TextStyle(color: theme.colorScheme.primary)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('删除', style: TextStyle(color: Colors.red)),
        ),
      ],
    );
  }
}

class SaveListButton extends StatelessWidget {
  const SaveListButton({super.key, required this.controller});

  final PersonController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return TextButton.icon(
      onPressed: () => _onSaveList(context),
      icon: const Icon(Icons.save_outlined, size: 18),
      label: Text('保存当前队伍', style: TextStyle(color: theme.colorScheme.primary)),
    );
  }

  Future<void> _onSaveList(BuildContext context) async {
    final inputName = await showDialog<String>(
      context: context,
      builder: (ctx) => const SaveListInputDialog(),
    );
    if (inputName == null) return;

    if (inputName.isEmpty) {
      floatingTip('队伍名称不能为空', level: FloatingTipLevel.warning);
      return;
    }

    // 同名先确认，避免手滑覆盖别人的存档
    var overwrite = false;
    if (controller.hasList(inputName)) {
      if (!context.mounted) return;
      final confirmed = await _confirmOverwrite(context, inputName);
      if (confirmed != true) return;
      overwrite = true;
    }

    try {
      await controller.saveList(inputName, overwrite: overwrite);
      floatingTip('已保存「$inputName」', level: FloatingTipLevel.success);
    } on PersonException catch (e) {
      floatingTip(e.friendly, level: FloatingTipLevel.error);
    } catch (e) {
      floatingTip('保存失败：$e', level: FloatingTipLevel.error);
    }
  }

  Future<bool?> _confirmOverwrite(BuildContext context, String name) {
    final theme = Theme.of(context);
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('覆盖同名队伍？'),
        content: Text('已经有一个叫「$name」的队伍，继续保存会替换掉原来的成员。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              '取消',
              style: TextStyle(color: theme.colorScheme.primary),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('覆盖'),
          ),
        ],
      ),
    );
  }
}

class SaveListInputDialog extends StatefulWidget {
  const SaveListInputDialog({super.key});

  @override
  State<SaveListInputDialog> createState() => _SaveListInputDialogState();
}

class _SaveListInputDialogState extends State<SaveListInputDialog> {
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
      title: const Text('保存队伍'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: const InputDecoration(
          hintText: '请输入队伍名称（同名覆盖）',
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
          child: Text('保存', style: TextStyle(color: theme.colorScheme.primary)),
        ),
      ],
    );
  }
}

/// 只读的圆形头像（列表里预览成员用）。
class CircularDisplayItem extends StatelessWidget {
  const CircularDisplayItem({
    super.key,
    required this.member,
    required this.size,
  });

  final Member member;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: member.name,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, color: member.color),
        clipBehavior: Clip.antiAlias,
        child: member.avatarUrl.isEmpty
            ? null
            : Image.asset(
                member.avatarUrl,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => const SizedBox(),
              ),
      ),
    );
  }
}

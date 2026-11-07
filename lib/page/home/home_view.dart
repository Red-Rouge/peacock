import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:peacock/controller/person/person_controller.dart';
import 'package:peacock/data/person.dart';
import 'package:peacock/utils/floating_tip.dart';
import 'package:peacock/widget/circular.dart';

class HomeView extends StatelessWidget {
  const HomeView({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final person = Get.find<PersonController>();

    return Obx(() {
      final members = List<Member>.of(person.members);
      final current = person.curIndex.value;

      if (members.isEmpty) {
        return _EmptyQueue(theme: theme);
      }

      final columns = members.length < 3
          ? 3
          : (members.length > 5 ? 5 : members.length);

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                // 格子做成正方形：头像才能铺满且不被拉伸裁剪
                childAspectRatio: 1,
              ),
              itemCount: members.length,
              itemBuilder: (context, index) {
                return _QueueItem(
                  member: members[index],
                  isCurrent: index == current,
                  onTap: () => person.jumpTo(index),
                  onLongPress: () => _remove(person, members[index]),
                );
              },
            ),
          ),
        ],
      );
    });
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

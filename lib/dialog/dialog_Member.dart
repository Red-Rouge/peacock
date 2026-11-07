import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:peacock/controller/person/member_picker_controller.dart';
import 'package:peacock/data/lovelive.dart';
import 'package:peacock/utils/floating_tip.dart';

final MemberPickerController _picker = MemberPickerController();

class MemberDialogView extends StatelessWidget {
  const MemberDialogView({super.key});

  void _toggle(Member member) {
    try {
      _picker.toggle(member);
    } on PersonException catch (e) {
      floatingTip(e.friendly, level: FloatingTipLevel.warning);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      titlePadding: EdgeInsets.zero,
      contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      content: SizedBox(
        width: double.maxFinite,
        height: MediaQuery.of(context).size.height * 0.6,
        child: Obx(() {
          // 在这个闭包里把所有 Rx 一次读出来：子 widget 的 build 不在 Obx
          // 的追踪范围内，进不去这里读的 Rx 不会被订阅（点人不会刷新）。
          final teams = _picker.teams;
          final team = _picker.team;
          final selected = List<Member>.of(_picker.person.members);
          final selectedSet = selected.toSet();

          return Column(
            children: [
              _TeamBar(
                teams: teams,
                selectedIndex: teams.indexOf(team),
                onPick: _picker.pickTeam,
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Card(
                  clipBehavior: Clip.antiAlias,
                  margin: EdgeInsets.zero,
                  child: _TeamGrid(
                    team: team,
                    isSelected: selectedSet.contains,
                    onTapMember: _toggle,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              _SelectedBar(selected: selected, onTapMember: _toggle),
            ],
          );
        }),
      ),
    );
  }
}

/// 顶部团队图标横滑（图标小一点，格子横向宽一点）
class _TeamBar extends StatelessWidget {
  const _TeamBar({
    required this.teams,
    required this.selectedIndex,
    required this.onPick,
  });

  final List<BaseTeam> teams;
  final int selectedIndex;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SizedBox(
      height: 44,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: teams.length,
        itemBuilder: (context, index) {
          final selected = index == selectedIndex;
          return InkWell(
            key: ValueKey('team-$index'),
            borderRadius: BorderRadius.circular(8),
            onTap: () => onPick(index),
            child: Container(
              width: 96,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 2,
                      ),
                      child: Image.asset(
                        teams[index].url,
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stackTrace) =>
                            Icon(Icons.image, size: 20, color: theme.hintColor),
                      ),
                    ),
                  ),
                  Container(
                    height: 2,
                    width: 44,
                    margin: const EdgeInsets.only(top: 2),
                    color: selected
                        ? theme.colorScheme.primary
                        : Colors.transparent,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// 当前团队的成员网格（3 列）
class _TeamGrid extends StatelessWidget {
  const _TeamGrid({
    required this.team,
    required this.isSelected,
    required this.onTapMember,
  });

  final BaseTeam team;
  final bool Function(Member) isSelected;
  final ValueChanged<Member> onTapMember;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (team.memberCount == 0) {
      return Center(child: Text('该团队没有成员', style: theme.textTheme.bodySmall));
    }

    return GridView.builder(
      padding: const EdgeInsets.all(8),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: team.memberCount,
      itemBuilder: (context, index) {
        final member = team.getIndex(index);
        return LayoutBuilder(
          builder: (context, constraints) {
            final side = math.min(constraints.maxWidth, constraints.maxHeight);
            return Center(
              child: SizedBox(
                width: side,
                height: side,
                child: MemberCircle(
                  key: ValueKey('grid-${member.name}'),
                  member: member,
                  ringColor: isSelected(member)
                      ? darkenColor(member.color, 0.18)
                      : null,
                  onTap: () => onTapMember(member),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

/// 底部：已选成员（每行最多 6 个，不横向滚动）
class _SelectedBar extends StatelessWidget {
  const _SelectedBar({required this.selected, required this.onTapMember});

  final List<Member> selected;
  final ValueChanged<Member> onTapMember;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SizedBox(
      // 6 个/行 → 16 人正好 3 行，高度按 3 行留足
      height: 168,
      child: Card(
        clipBehavior: Clip.antiAlias,
        margin: EdgeInsets.zero,
        child: selected.isEmpty
            ? Center(
                child: Text('点上面的头像加入队伍', style: theme.textTheme.bodySmall),
              )
            : GridView.builder(
                padding: const EdgeInsets.all(6),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 6,
                  crossAxisSpacing: 6,
                  mainAxisSpacing: 6,
                ),
                itemCount: selected.length,
                itemBuilder: (context, index) {
                  final member = selected[index];
                  return Tooltip(
                    message: '${member.name}（点击移除）',
                    child: MemberCircle(
                      key: ValueKey('sel-${member.name}'),
                      member: member,
                      ringColor: null,
                      onTap: () => onTapMember(member),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

/// 圆形头像
class MemberCircle extends StatelessWidget {
  const MemberCircle({
    super.key,
    required this.member,
    required this.ringColor,
    required this.onTap,
  });

  final Member member;

  /// 选中时的圆环颜色；为空表示不画环
  final Color? ringColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: member.color,
            ),
            clipBehavior: Clip.antiAlias,
            child: member.avatarUrl.isEmpty
                ? null
                : Image.asset(
                    member.avatarUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) =>
                        const SizedBox(),
                  ),
          ),
          // 圆环画在头像之上：不吃掉尺寸，选中也不会变小
          if (ringColor != null)
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: ringColor!, width: 3),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 颜色加深（源项目的 `darkenColor`）
Color darkenColor(Color color, double amount) {
  final hsl = HSLColor.fromColor(color);
  return hsl
      .withLightness((hsl.lightness * (1 - amount)).clamp(0.0, 1.0))
      .toColor();
}

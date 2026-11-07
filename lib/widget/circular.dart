import 'package:flutter/material.dart';
import 'package:peacock/data/person.dart';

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
      // 强制正方形：父容器是竖长方形时，cover 会把方图放大裁掉上下，
      // 看上去就是「头像没显示全」。套一层 1:1 后圆永远是正圆、图不缩放变形。
      child: Center(
        child: AspectRatio(
          aspectRatio: 1,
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
        ),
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

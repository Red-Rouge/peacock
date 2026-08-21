// ignore: file_names
import 'dart:math';

import 'package:flutter/material.dart';

class AnimatedBackground extends StatefulWidget {
  const AnimatedBackground({
    super.key,
    this.child,
    this.floatingImage,
    this.backdrop,
    this.autoPlay = true,
  });

  /// 主内容
  final Widget? child;

  /// 浮动旋转的图片
  final Widget? floatingImage;

  /// 背景层
  final Widget? backdrop;

  /// 是否自动运行动画
  final bool autoPlay;

  @override
  AnimatedBackgroundState createState() => AnimatedBackgroundState();
}

class AnimatedBackgroundState extends State<AnimatedBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animationController;
  late final Animation<double> _rotationAnimation;

  /// 实际可用区域尺寸（由 LayoutBuilder 提供，即组件自身的可见范围）
  Size _areaSize = Size.zero;

  /// 浮动图片的实测尺寸（用于计算活动边界）
  Size _floatingSize = const Size(140, 140);

  /// 浮动图片当前位置
  Offset _floatingPosition = Offset.zero;

  /// 浮动图片移动速度向量（像素/帧）
  Offset _velocity = Offset.zero;

  /// 活动边界到边缘的留白
  static const double _edgePadding = 5.0;

  final GlobalKey _floatingKey = GlobalKey();
  bool _sizeMeasured = false;
  bool _positionInitialized = false;

  @override
  void initState() {
    super.initState();
    _velocity = _randomVelocity();
    _animationController = AnimationController(
      duration: const Duration(seconds: 11),
      vsync: this,
    )..addListener(_onAnimationTick);
    _rotationAnimation = Tween<double>(begin: 0, end: 2 * pi).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.linear),
    );
    if (widget.autoPlay && widget.floatingImage != null) {
      _animationController.repeat();
    }
  }

  @override
  void didUpdateWidget(AnimatedBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) {
      if (widget.autoPlay && widget.floatingImage != null) {
        _animationController.repeat();
      } else {
        _animationController.stop();
      }
    }
  }

  /// 动画每帧回调：更新浮动图片位置
  void _onAnimationTick() {
    if (widget.floatingImage == null) return;
    setState(_moveFloatingImage);
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _areaSize = Size(constraints.maxWidth, constraints.maxHeight);
        if (!_sizeMeasured && widget.floatingImage != null) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _measureFloatingSize(),
          );
        }
        return Stack(
          fit: StackFit.expand,
          children: [
            // 底层装饰（可放静态背景图）
            if (widget.backdrop != null)
              SizedBox.expand(child: widget.backdrop),
            // 中间层：浮动旋转图片
            if (widget.floatingImage != null)
              Positioned(
                left: _floatingPosition.dx,
                top: _floatingPosition.dy,
                child: Transform.rotate(
                  key: _floatingKey,
                  angle: _rotationAnimation.value,
                  child: widget.floatingImage,
                ),
              ),
            // 最上层：主内容
            Center(child: widget.child),
          ],
        );
      },
    );
  }

  /// 测量浮动图片的真实尺寸（首帧布局完成后）
  void _measureFloatingSize() {
    final renderObject = _floatingKey.currentContext?.findRenderObject();
    if (renderObject is RenderBox && renderObject.hasSize) {
      _floatingSize = renderObject.size;
      _sizeMeasured = true;
    }
  }

  /// 生成随机的移动速度向量
  Offset _randomVelocity({Offset? baseVelocity, double jitter = 0.2}) {
    final random = Random();
    final double angle = baseVelocity != null
        ? atan2(baseVelocity.dy, baseVelocity.dx) +
              (random.nextDouble() - 0.5) * pi * jitter
        : random.nextDouble() * 2 * pi;

    const double baseSpeed = 30.0;
    final double speed = baseSpeed * (0.9 + random.nextDouble() * 0.2);

    double dx = cos(angle) * speed;
    double dy = sin(angle) * speed;

    // 避免速度过小导致图片几乎不动
    dx = dx.abs() < 1 ? (dx >= 0 ? 1 : -1) : dx;
    dy = dy.abs() < 1 ? (dy >= 0 ? 1 : -1) : dy;

    return Offset(dx, dy);
  }

  /// 更新浮动图片位置：平滑移动 + 边界反弹
  void _moveFloatingImage() {
    if (_areaSize.isEmpty) return;

    // 首次运行：把图片放到可用区域中央
    if (!_positionInitialized) {
      _positionInitialized = true;
      _floatingPosition = Offset(
        (_areaSize.width - _floatingSize.width) / 2,
        (_areaSize.height - _floatingSize.height) / 2,
      );
      return;
    }

    final double minX = _edgePadding;
    final double minY = _edgePadding;
    // 保证 max >= min，避免区域过小时 clamp 抛错
    final double maxX = max(
      minX,
      _areaSize.width - _floatingSize.width - _edgePadding,
    );
    final double maxY = max(
      minY,
      _areaSize.height - _floatingSize.height - _edgePadding,
    );

    // 朝目标方向平滑移动
    _floatingPosition = Offset.lerp(
      _floatingPosition,
      _floatingPosition + _velocity,
      0.1,
    )!;

    // 左右边界反弹
    if (_floatingPosition.dx >= maxX || _floatingPosition.dx <= minX) {
      _velocity = Offset(
        -_velocity.dx * (0.9 + Random().nextDouble() * 0.2),
        _velocity.dy,
      );
      _floatingPosition = Offset(
        _floatingPosition.dx.clamp(minX, maxX),
        _floatingPosition.dy,
      );
    }

    // 上下边界反弹
    if (_floatingPosition.dy >= maxY || _floatingPosition.dy <= minY) {
      _velocity = Offset(
        _velocity.dx,
        -_velocity.dy * (0.9 + Random().nextDouble() * 0.2),
      );
      _floatingPosition = Offset(
        _floatingPosition.dx,
        _floatingPosition.dy.clamp(minY, maxY),
      );
    }
  }
}

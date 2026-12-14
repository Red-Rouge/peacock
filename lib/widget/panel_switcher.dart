import 'package:flutter/material.dart';

/// 一块可切换的小面板。
class PanelItem {
  const PanelItem({
    required this.icon,
    required this.label,
    required this.child,
  });

  final IconData icon;
  final String label;
  final Widget child;
}

/// 小面板切换器：只切换自己这一块区域，不影响页面其它部分。
///
/// 通过 [onChanged] 把「当前选中的是第几块」抛给外面，
/// 这样上层才知道现在正在操作哪台设备。
class PanelSwitcher extends StatefulWidget {
  const PanelSwitcher({
    super.key,
    required this.panels,
    this.onChanged,
    this.initialIndex = 0,
  });

  final List<PanelItem> panels;

  /// 切换后回调（首帧也会回调一次，方便上层同步初始状态）
  final ValueChanged<int>? onChanged;

  final int initialIndex;

  @override
  State<PanelSwitcher> createState() => _PanelSwitcherState();
}

class _PanelSwitcherState extends State<PanelSwitcher> {
  final PageController _controller = PageController();
  late int _index = widget.initialIndex;

  @override
  void initState() {
    super.initState();
    // 首帧后同步一次，避免上层不知道当前是哪块
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _notify();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _notify() {
    final panels = widget.panels;
    if (panels.isEmpty) return;
    final index = _index.clamp(0, panels.length - 1);
    widget.onChanged?.call(index);
  }

  void _select(int index) {
    if (index == _index) return;
    setState(() => _index = index);
    _notify();
    _controller.animateToPage(
      index,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  void didUpdateWidget(PanelSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 设备变化时面板列表会变；不管下标有没有变，都在帧后同步一次当前设备
    final last = widget.panels.length - 1;
    if (last < 0) return;
    final clamped = _index > last;
    if (clamped) _index = last;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (clamped && _controller.hasClients) {
        _controller.jumpToPage(_index);
      }
      _notify();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final panels = widget.panels;

    // 只有一块面板时没有可切换的东西，连底部图标栏一起省掉
    if (panels.isEmpty) return const SizedBox.shrink();
    if (panels.length == 1) return panels.first.child;

    return Column(
      children: [
        Expanded(
          child: PageView(
            controller: _controller,
            onPageChanged: (index) {
              setState(() => _index = index);
              _notify();
            },
            children: <Widget>[for (final panel in panels) panel.child],
          ),
        ),
        SizedBox(
          height: 48,
          child: Row(
            children: <Widget>[
              for (var i = 0; i < panels.length; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => _select(i),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Icon(
                          panels[i].icon,
                          size: 20,
                          color: i == _index
                              ? theme.colorScheme.primary
                              : theme.hintColor,
                        ),
                        Text(
                          panels[i].label,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: i == _index
                                ? theme.colorScheme.primary
                                : theme.hintColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

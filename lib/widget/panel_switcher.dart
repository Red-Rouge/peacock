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

class PanelSwitcher extends StatefulWidget {
  const PanelSwitcher({super.key, required this.panels});

  final List<PanelItem> panels;

  @override
  State<PanelSwitcher> createState() => _PanelSwitcherState();
}

class _PanelSwitcherState extends State<PanelSwitcher> {
  final PageController _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _select(int index) {
    if (index == _index) return;
    setState(() => _index = index);
    _controller.animateToPage(
      index,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  void didUpdateWidget(PanelSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 设备断开导致面板变少时，把下标拉回有效范围
    final last = widget.panels.length - 1;
    if (last < 0) return;
    if (_index > last) {
      _index = last;
      if (_controller.hasClients) {
        _controller.jumpToPage(_index);
      }
    }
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
            onPageChanged: (index) => setState(() => _index = index),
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

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:peacock/controller/ble/bluetooth_scan.dart';
import 'package:peacock/controller/navigation/navigation.dart';
import 'package:peacock/controller/person/person_controller.dart';
import 'package:peacock/dialog/dialog.dart';
import 'package:peacock/page/home/home_view.dart';
import 'package:peacock/page/theme/theme_page.dart';
import 'package:peacock/page/web/web_page.dart';
import 'package:peacock/protocol/protocol_runtime.dart';
import 'package:peacock/utils/floating_tip.dart';
import 'package:peacock/widget/backanimation.dart';

class HomePage extends StatelessWidget {
  HomePage({super.key});

  final NavController navController = Get.put(NavController());

  late final List<Map<String, dynamic>> pageItems = [
    {'icon': Icons.home, 'name': '主界面', 'target': const HomeView()},
    {
      'icon': Icons.public,
      'name': 'llcall',
      'target': WebPage(
        isActive: () => navController.currentIndex == 1,
        onPen: sendMemberColor,
      ),
    },
    {'icon': Icons.color_lens, 'name': '主题', 'target': const ThemePage()},
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: Obx(() {
          final runtime = ProtocolRuntime.to;
          final showSwitch =
              Get.find<BlueController>().connectedDevices.length > 1;
          final on = runtime.broadcastColor.value;
          final scheme = Theme.of(context).colorScheme;

          return AppBar(
            leadingWidth: showSwitch ? 76 : 0,
            leading: showSwitch
                ? Tooltip(
                    message: on ? '开启联控' : '关闭联控',
                    child: Center(
                      child: Transform.scale(
                        scale: 0.8,
                        child: Switch(
                          value: on,
                          onChanged: (value) {
                            runtime.setBroadcastColor(value);
                            floatingTip(
                              value ? '开启联控' : '关闭联控',
                              level: FloatingTipLevel.info,
                            );
                          },
                          thumbColor: WidgetStateProperty.resolveWith((states) {
                            return states.contains(WidgetState.selected)
                                ? scheme.primary
                                : scheme.onPrimary.withValues(alpha: 0.75);
                          }),
                          trackColor: WidgetStateProperty.resolveWith((states) {
                            return states.contains(WidgetState.selected)
                                ? scheme.onPrimary
                                : scheme.onPrimary.withValues(alpha: 0.28);
                          }),
                          trackOutlineColor: WidgetStateProperty.resolveWith((
                            states,
                          ) {
                            return states.contains(WidgetState.selected)
                                ? scheme.onPrimary
                                : scheme.onPrimary.withValues(alpha: 0.55);
                          }),
                        ),
                      ),
                    ),
                  )
                : null,
            actions: [
              IconButton(
                icon: const Icon(Icons.delete),
                tooltip: '清空队伍并关灯',
                onPressed: () => _clearAll(context),
              ),
              IconButton(
                icon: const Icon(Icons.person_add_alt),
                tooltip: '选择成员',
                onPressed: () {
                  showMyDialog(context, const MemberDialogView());
                },
              ),
              IconButton(
                icon: const Icon(Icons.groups),
                tooltip: '队伍',
                onPressed: () {
                  showMyDialog(context, const MemberTeamView());
                },
              ),
              IconButton(
                icon: const Icon(Icons.bluetooth),
                tooltip: '蓝牙设备',
                onPressed: () {
                  showMyDialog(context, const BluetoothView());
                },
              ),
            ],
          );
        }),
      ),
      body: Obx(() {
        final theme = Theme.of(context);
        final member = Get.find<PersonController>().curMember;
        final color = member?.color ?? theme.colorScheme.primary;
        final styleUrl = member?.styleUrl ?? '';

        return AnimatedBackground(
          autoPlay: styleUrl.isNotEmpty,
          backdrop: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                stops: List<double>.generate(11, (i) => i / 10),
                colors: List<Color>.generate(11, (i) {
                  final t = (i <= 5 ? i : 10 - i) / 5;
                  return Color.lerp(color, theme.scaffoldBackgroundColor, t)!;
                }),
              ),
            ),
          ),
          floatingImage: styleUrl.isEmpty
              ? null
              : Opacity(
                  opacity: 0.35,
                  child: Image.asset(
                    styleUrl,
                    width: 130,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) =>
                        const SizedBox(),
                  ),
                ),
          child: IndexedStack(
            index: navController.currentIndex,
            children: pageItems
                .map((item) => item['target'] as Widget)
                .toList(),
          ),
        );
      }),
      bottomNavigationBar: Obx(() {
        return BottomNavigationBar(
          currentIndex: navController.currentIndex,
          unselectedItemColor: Theme.of(context).hintColor,
          selectedItemColor: Theme.of(context).primaryColor,
          onTap: (index) {
            navController.changePage(index);
          },
          items: pageItems.map((item) {
            return BottomNavigationBarItem(
              icon: Icon(item['icon'] as IconData),
              label: item['name'] as String,
            );
          }).toList(),
        );
      }),
    );
  }

  /// 清空队伍，并让所有支持颜色的设备置黑
  Future<void> _clearAll(BuildContext context) async {
    Get.find<PersonController>().clearMembers();

    final result = await ProtocolRuntime.to.clearAllDevices();
    if (result.available == 0) {
      floatingTip('已清空队伍（没有可控颜色的设备）', level: FloatingTipLevel.info);
      return;
    }
    if (result.allOk) {
      floatingTip(
        '已清空队伍，${result.succeeded} 台设备已置黑',
        level: FloatingTipLevel.success,
      );
      return;
    }
    floatingTip(
      '置黑 ${result.succeeded}/${result.available} 台：${result.failed.first}',
      level: FloatingTipLevel.error,
    );
  }
}

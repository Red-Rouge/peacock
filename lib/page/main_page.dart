import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:peacock/controller/navigation/navigation.dart';
import 'package:peacock/controller/person/person_controller.dart';
import 'package:peacock/dialog/dialog.dart';
import 'package:peacock/page/home/home_view.dart';
import 'package:peacock/page/theme/theme_page.dart';
import 'package:peacock/widget/backanimation.dart';

class HomePage extends StatelessWidget {
  HomePage({super.key});

  final NavController navController = Get.put(NavController());
  final PageController pageController = PageController();

  final List<Map<String, dynamic>> pageItems = [
    {'icon': Icons.home, 'name': '主界面', 'target': const HomeView()},
    {'icon': Icons.color_lens, 'name': '主题', 'target': const ThemePage()},
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            icon: Icon(Icons.delete),
            tooltip: "删除全部",
            onPressed: () {
              Get.find<PersonController>().clearMembers();
            },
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
          child: PageView(
            controller: pageController,
            onPageChanged: (index) => navController.changePage(index),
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
            pageController.jumpToPage(index);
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
}

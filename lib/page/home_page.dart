import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:peacock/controller/navigation/navigation.dart';
import 'package:peacock/dialog/dialog.dart';
import 'package:peacock/page/test/count_page.dart';
import 'package:peacock/page/theme/theme_page.dart';

class HomePage extends StatelessWidget {
  HomePage({super.key});

  final NavController navController = Get.put(NavController());
  final PageController pageController = PageController();

  final List<Map<String, dynamic>> pageItems = [
    {'icon': Icons.home, 'name': '主界面', 'target': const CountPage()},
    {'icon': Icons.color_lens, 'name': '主题', 'target': const ThemePage()},
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        actions: [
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
      body: PageView(
        controller: pageController,
        onPageChanged: (index) => navController.changePage(index),
        children: pageItems.map((item) => item['target'] as Widget).toList(),
      ),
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

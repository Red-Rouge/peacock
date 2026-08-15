import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:peacock/controller/theme/theme_controller.dart';
import 'package:peacock/theme/app_theme.dart';

class ThemePage extends StatelessWidget {
  const ThemePage({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeController controller = ThemeController.to;

    return Obx(
      () => Column(
        children: List.generate(AppThemes.all.length, (index) {
          final AppTheme theme = AppThemes.all[index];
          final bool selected = controller.themeIndex.value == index;
          return Card(
            margin: const EdgeInsets.symmetric(vertical: 6),
            child: ListTile(
              leading: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: theme.data.colorScheme.primary,
                  shape: BoxShape.circle,
                ),
              ),
              title: Text(theme.name),
              trailing: selected
                  ? Icon(
                      Icons.check_circle,
                      color: theme.data.colorScheme.primary,
                    )
                  : null,
              selected: selected,
              onTap: () => controller.selectTheme(index),
            ),
          );
        }),
      ),
    );
  }
}

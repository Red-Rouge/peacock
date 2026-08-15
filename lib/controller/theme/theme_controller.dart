import 'package:get/get.dart';
import 'package:peacock/theme/app_theme.dart';

/// 主题控制器：管理当前主题，负责全局主题切换（控制器与界面分离）。
class ThemeController extends GetxController {
  static ThemeController get to => Get.find();

  /// 当前主题在 [AppThemes.all] 中的下标
  final RxInt themeIndex = 0.obs;

  /// 当前主题
  AppTheme get currentTheme => AppThemes.all[themeIndex.value];

  /// 选择某个主题作为当前主题（全局生效）
  void selectTheme(int index) {
    if (index < 0 || index >= AppThemes.all.length) return;
    themeIndex.value = index;
  }
}

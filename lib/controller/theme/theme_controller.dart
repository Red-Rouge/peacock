import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:peacock/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 主题控制器：管理当前主题，负责全局主题切换（控制器与界面分离）。
class ThemeController extends GetxController {
  static ThemeController get to => Get.find();

  static const String prefsKey = 'theme_index_v1';

  /// 当前主题在 [AppThemes.all] 中的下标
  final RxInt themeIndex = 0.obs;

  final RxBool restored = false.obs;

  SharedPreferences? _prefs;

  /// 当前主题
  AppTheme get currentTheme => AppThemes.all[themeIndex.value];

  @override
  void onInit() {
    super.onInit();
    _restore();
  }

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _prefs = prefs;
      final saved = prefs.getInt(prefsKey);
      if (saved != null && saved >= 0 && saved < AppThemes.all.length) {
        themeIndex.value = saved;
        debugPrint('[主题] 恢复为 ${AppThemes.all[saved].name}');
      }
    } catch (e) {
      debugPrint('[主题] 读取失败: $e');
    } finally {
      restored.value = true;
    }
  }

  /// 选择某个主题作为当前主题（全局生效，并落盘）
  Future<void> selectTheme(int index) async {
    if (index < 0 || index >= AppThemes.all.length) return;
    if (themeIndex.value == index) return;

    themeIndex.value = index;
    try {
      final prefs = _prefs ??= await SharedPreferences.getInstance();
      await prefs.setInt(prefsKey, index);
      debugPrint('[主题] 已保存 ${AppThemes.all[index].name}');
    } catch (e) {
      debugPrint('[主题] 保存失败: $e');
    }
  }
}

import 'package:flutter/material.dart';

class AppTheme {
  const AppTheme({required this.name, required this.data});

  final String name;

  final ThemeData data;
}

/// 全局主题集合：多个可选主题，选中其中一个作为当前主题。
class AppThemes {
  AppThemes._();

  /// 蓝色主题
  static final AppTheme blue = AppTheme(
    name: '蓝',
    data: _buildTheme(color: Colors.blue),
  );

  /// 绿色主题
  static final AppTheme green = AppTheme(
    name: '绿',
    data: _buildTheme(color: Colors.green),
  );

  /// 粉色主题
  static final AppTheme pink = AppTheme(
    name: '粉',
    data: _buildTheme(color: Colors.pink),
  );

  /// 紫色主题
  static final AppTheme purple = AppTheme(
    name: '紫',
    data: _buildTheme(color: Colors.purple),
  );

  /// 橙色主题
  static final AppTheme orange = AppTheme(
    name: '橙',
    data: _buildTheme(color: Colors.orange),
  );

  /// 黄色主题
  static final AppTheme yellow = AppTheme(
    name: '黄',
    data: _buildTheme(color: Colors.yellow),
  );

  /// 所有可选主题
  static final List<AppTheme> all = [blue, green, pink, purple, orange, yellow];

  static ThemeData _buildTheme({required MaterialColor color}) {
    final ColorScheme colorScheme = ColorScheme.fromSeed(
      seedColor: color,
      primary: color.shade600,
      secondary: color.shade200,
    );

    return ThemeData(
      colorScheme: colorScheme,
      appBarTheme: AppBarTheme(
        backgroundColor: colorScheme.primary,
        foregroundColor: colorScheme.onPrimary,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colorScheme.primary,
        foregroundColor: colorScheme.onPrimary,
      ),
    );
  }
}

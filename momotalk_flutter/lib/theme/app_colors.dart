import 'package:flutter/material.dart';

/// MoMoTalk 主题颜色系统
/// 定义亮色/暗色模式的所有颜色常量
/// 
/// 设计理念：
/// - 亮色模式：沙勒粉（蔚蓝档案风格）#FF96AB
/// - 暗色模式：蓝色 #60ADE6（FruLink 风格）
/// - 跟随系统深色/浅色模式自动切换
/// 
/// 颜色分类：
/// - 主色：primary, primaryLight, primaryDark
/// - 功能色：error, success, warning
/// - 背景色：background, surface, surfaceVariant
/// - 文本色：onBackground, onSurface, onSurfaceVariant, subtitle
/// - 边框色：divider, border
/// - 聊天气泡：bubbleMe, bubbleOther
/// - 侧边栏：sidebarBg, sidebarHeader
/// 
/// 使用方式：
/// ```dart
/// // 获取当前主题色
/// Color bgColor = AppColors.bg(context);
/// Color primaryColor = AppColors.primary(context);
/// 
/// // 直接使用常量（不推荐，无法自动切换主题）
/// Color lightBg = AppColors.lightBackground;
/// ```
class AppColors {
  // 亮色模式: 沙勒粉
  static const cPrimary = Color(0xFFFF96AB);
  static const cPrimaryLight = Color(0xFFFFB1C1);
  static const cPrimaryDark = Color(0xFFE08599);

  // 暗色模式: 蓝色
  static const primaryDarkMode = Color(0xFF60ADE6);
  static const primaryDarkModeLight = Color(0xFF7EC0F0);
  static const primaryDarkModeDark = Color(0xFF4A90C0);

  static const cAccent = Color(0xFF3F93D1);

  // 功能色
  static const cError = Color(0xFFFF4D4F);
  static const cSuccess = Color(0xFF52C41A);
  static const cWarning = Color(0xFFFAAD14);

  // --- 亮色模式 ---
  static const lightBackground = Color(0xFFF1F7F8);
  static const lightSurface = Colors.white;
  static const lightSurfaceVariant = Color(0xFFF5F5F5);
  static const lightOnBackground = Color(0xFF222222);
  static const lightOnSurface = Color(0xFF333333);
  static const lightOnSurfaceVariant = Color(0xFF666666);
  static const lightSubtitle = Color(0xFF999999);
  static const lightDivider = Color(0xFFE0E0E0);
  static const lightBorder = Color(0xFFDDDDDD);

  // --- 暗色模式 ---
  static const darkBackground = Color(0xFF0A0A0A);
  static const darkSurface = Color(0xFF1A1A1A);
  static const darkSurfaceVariant = Color(0xFF252525);
  static const darkOnBackground = Color(0xFFE8E8E8);
  static const darkOnSurface = Color(0xFFEEEEEE);
  static const darkOnSurfaceVariant = Color(0xFFB0B0B0);
  static const darkSubtitle = Color(0xFF777777);
  static const darkDivider = Color(0xFF2A2A2A);
  static const darkBorder = Color(0xFF333333);

  // 聊天气泡 - 沙勒粉 (亮色), 橙红 (暗色)
  static const lightBubbleMe = Color(0xFFFF96AB);
  static const lightBubbleOther = Colors.white;
  static const darkBubbleMe = Color(0xFFE08599);
  static const darkBubbleOther = Color(0xFF3A3A3A);

  // 侧边栏
  static const lightSidebarBg = Color(0xFF44596B);
  static const lightSidebarHeader = Color(0xFF5F7387);
  static const darkSidebarBg = Color(0xFF0F0F0F);
  static const darkSidebarHeader = Color(0xFF151515);

  // 辅助方法：根据亮度获取颜色
  static Color bg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkBackground
          : lightBackground;

  static Color primary(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? primaryDarkMode
          : cPrimary;

  static Color primaryLight(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? primaryDarkModeLight
          : cPrimaryLight;

  static Color primaryDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? primaryDarkModeDark
          : cPrimaryDark;

  static Color accent(BuildContext context) => cAccent;

  static Color error(BuildContext context) => cError;

  static Color surface(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkSurface
          : lightSurface;

  static Color surfaceVariant(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkSurfaceVariant
          : lightSurfaceVariant;

  static Color onBackground(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkOnBackground
          : lightOnBackground;

  static Color onSurface(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkOnSurface
          : lightOnSurface;

  static Color onSurfaceVariant(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkOnSurfaceVariant
          : lightOnSurfaceVariant;

  static Color subtitle(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkSubtitle
          : lightSubtitle;

  static Color divider(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkDivider
          : lightDivider;

  static Color border(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkBorder
          : lightBorder;

  static Color bubbleMe(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkBubbleMe
          : lightBubbleMe;

  static Color bubbleOther(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkBubbleOther
          : lightBubbleOther;

  static Color sidebarBg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkSidebarBg
          : lightSidebarBg;

  static Color sidebarHeader(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkSidebarHeader
          : lightSidebarHeader;
}

/// 主题配置类
/// 定义 MaterialApp 的 light() 和 dark() 主题
/// 包含：颜色方案、文本样式、卡片/分割线颜色等
class AppTheme {
  static ThemeData light() {
    return ThemeData(
      brightness: Brightness.light,
      primaryColor: AppColors.cPrimary,
      scaffoldBackgroundColor: AppColors.lightBackground,
      colorScheme: const ColorScheme.light(
        primary: AppColors.cPrimary,
        secondary: AppColors.cAccent,
        surface: AppColors.lightSurface,
        error: AppColors.cError,
        onPrimary: Colors.white,
        onSecondary: Colors.white,
        onSurface: AppColors.lightOnSurface,
      ),
      cardColor: AppColors.lightSurface,
      dividerColor: AppColors.lightDivider,
      textTheme: const TextTheme(
        bodyLarge: TextStyle(color: AppColors.lightOnBackground),
        bodyMedium: TextStyle(color: AppColors.lightOnSurface),
        bodySmall: TextStyle(color: AppColors.lightOnSurfaceVariant),
        titleLarge: TextStyle(color: AppColors.lightOnBackground, fontWeight: FontWeight.bold),
        titleMedium: TextStyle(color: AppColors.lightOnSurface, fontWeight: FontWeight.bold),
        labelSmall: TextStyle(color: AppColors.lightSubtitle),
      ),
    );
  }

  static ThemeData dark() {
    return ThemeData(
      brightness: Brightness.dark,
      primaryColor: AppColors.primaryDarkMode,
      scaffoldBackgroundColor: AppColors.darkBackground,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.primaryDarkMode,
        secondary: AppColors.cAccent,
        surface: AppColors.darkSurface,
        error: AppColors.cError,
        onPrimary: Colors.white,
        onSecondary: Colors.white,
        onSurface: AppColors.darkOnSurface,
      ),
      cardColor: AppColors.darkSurface,
      dividerColor: AppColors.darkDivider,
      textTheme: const TextTheme(
        bodyLarge: TextStyle(color: AppColors.darkOnBackground),
        bodyMedium: TextStyle(color: AppColors.darkOnSurface),
        bodySmall: TextStyle(color: AppColors.darkOnSurfaceVariant),
        titleLarge: TextStyle(color: AppColors.darkOnBackground, fontWeight: FontWeight.bold),
        titleMedium: TextStyle(color: AppColors.darkOnSurface, fontWeight: FontWeight.bold),
        labelSmall: TextStyle(color: AppColors.darkSubtitle),
      ),
    );
  }
}

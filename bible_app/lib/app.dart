import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'constants/app_strings.dart';
import 'constants/app_theme.dart';
import 'providers/settings_provider.dart';
import 'screens/home_screen.dart';

class BibleApp extends StatelessWidget {
  const BibleApp({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final uiScale = settings.uiScale.clamp(0.7, 1.3);

    // 사용자가 지정한 읽기 화면 바탕 색이 있으면 두 테마 모두에 적용한다.
    var theme = AppTheme.light(uiScale: uiScale);
    var darkTheme = AppTheme.dark(uiScale: uiScale);
    if (settings.customBgColor != null) {
      theme = theme.copyWith(scaffoldBackgroundColor: settings.customBgColor);
      darkTheme =
          darkTheme.copyWith(scaffoldBackgroundColor: settings.customBgColor);
    }
    // 사용자가 지정한 글자 색도 전역에 적용한다. 본문뿐 아니라 설정·메뉴 등
    // 모든 화면의 텍스트가 따라가야 바탕색과 조합해 메뉴가 잘 보인다.
    if (settings.customTextColor != null) {
      final c = settings.customTextColor!;
      theme = theme.copyWith(
        textTheme: theme.textTheme.apply(bodyColor: c, displayColor: c),
        colorScheme: theme.colorScheme.copyWith(onSurfaceVariant: c),
      );
      darkTheme = darkTheme.copyWith(
        textTheme: darkTheme.textTheme.apply(bodyColor: c, displayColor: c),
        colorScheme: darkTheme.colorScheme.copyWith(onSurfaceVariant: c),
      );
    }

    return MaterialApp(
      title: AppStrings(settings.appLanguage).appTitle,
      debugShowCheckedModeBanner: false,
      theme: theme,
      darkTheme: darkTheme,
      themeMode: settings.themeMode,
      home: const HomeScreen(),
    );
  }
}

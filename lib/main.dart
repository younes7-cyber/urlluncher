import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';

import 'providers/playlist_provider.dart';
import 'screens/home_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  runApp(
    ChangeNotifierProvider<PlaylistProvider>(
      create: (_) => PlaylistProvider(),
      child: const UrlLuncherApp(),
    ),
  );
}

class UrlLuncherApp extends StatelessWidget {
  const UrlLuncherApp({super.key});

  // 3-color minimalist palette: Accent Blue, Pure Surface, Neutral Ink.
  static const Color _accentColor = Color(0xFF2563EB);
  static const Color _lightSurface = Color(0xFFFFFFFF);
  static const Color _lightInk = Color(0xFF111827);
  static const Color _darkSurface = Color(0xFF12141A);
  static const Color _darkInk = Color(0xFFF3F4F6);

  @override
  Widget build(BuildContext context) {
    final isDarkMode = context.select<PlaylistProvider, bool>(
      (provider) => provider.isDarkMode,
    );

    return MaterialApp(
      title: 'urlluncher',
      debugShowCheckedModeBanner: false,
      themeMode: isDarkMode ? ThemeMode.dark : ThemeMode.light,
      theme: _buildLightTheme(),
      darkTheme: _buildDarkTheme(),
      home: const HomeScreen(),
    );
  }

  ThemeData _buildLightTheme() {
    final colorScheme = const ColorScheme.light(
      primary: _accentColor,
      onPrimary: _lightSurface,
      secondary: _lightInk,
      onSecondary: _lightSurface,
      surface: _lightSurface,
      onSurface: _lightInk,
      error: _lightInk,
      onError: _lightSurface,
      outline: Color(0xFFD1D5DB),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: _lightSurface,
      appBarTheme: const AppBarTheme(
        backgroundColor: _lightSurface,
        foregroundColor: _lightInk,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: const CardThemeData(
        color: _lightSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: _lightSurface,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: _lightSurface,
      ),
      dividerTheme: const DividerThemeData(
        color: Color(0xFFE5E7EB),
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: _lightSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _accentColor, width: 1.5),
        ),
      ),
    );
  }

  ThemeData _buildDarkTheme() {
    final colorScheme = const ColorScheme.dark(
      primary: _accentColor,
      onPrimary: _lightSurface,
      secondary: _darkInk,
      onSecondary: _darkSurface,
      surface: _darkSurface,
      onSurface: _darkInk,
      error: _darkInk,
      onError: _darkSurface,
      outline: Color(0xFF2D3340),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: _darkSurface,
      appBarTheme: const AppBarTheme(
        backgroundColor: _darkSurface,
        foregroundColor: _darkInk,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: const CardThemeData(
        color: _darkSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: _darkSurface,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: _darkSurface,
      ),
      dividerTheme: const DividerThemeData(
        color: Color(0xFF232834),
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: _darkSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF2D3340)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF2D3340)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _accentColor, width: 1.5),
        ),
      ),
    );
  }
}

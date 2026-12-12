import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'constants.dart';
import 'ui/splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Đặt hướng màn hình nằm ngang (Landscape) chuẩn action survival top-down
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);

  // Chế độ toàn màn hình tối ưu không gian chơi
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );

  runApp(const HuitDeadlineApp());
}

class HuitDeadlineApp extends StatelessWidget {
  const HuitDeadlineApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HUIT - Deadline Dungeon',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        primaryColor: GameConstants.primaryColor,
        scaffoldBackgroundColor: GameConstants.backgroundColor,
        colorScheme: ColorScheme.fromSeed(
          seedColor: GameConstants.primaryColor,
          brightness: Brightness.dark,
          primary: GameConstants.primaryColor,
          secondary: GameConstants.accentColor,
        ),
        useMaterial3: true,
        fontFamily: GameConstants.pixelFontFamily,
        textTheme: Typography.material2021().englishLike
            .merge(Typography.material2021().white)
            .apply(
              fontFamily: GameConstants.pixelFontFamily,
              fontSizeDelta: 1.0,
            ),
      ),
      home: const SplashScreen(showLoading: true),
      routes: {'/start': (_) => const SplashScreen()},
    );
  }
}

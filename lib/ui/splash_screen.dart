import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../constants.dart';
import '../models/player_class.dart';
import '../models/progression.dart';
import '../services/audio_settings_service.dart';
import '../services/progression_service.dart';
import '../services/adventure_service.dart';
import '../services/control_settings_service.dart';
import '../services/stage_progress_service.dart';
import 'cutscene_screen.dart';
import 'main_menu_screen.dart';
import 'widgets/audio_settings_dialog.dart';
import 'widgets/game_help_dialog.dart';
import 'widgets/navigation_dialog.dart';

/// Startup loads real resources before revealing the HUIT home screen.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.showLoading = false});
  final bool showLoading;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  bool _loadStarted = false;
  bool _navigated = false;
  late bool _ready;
  double _progress = 0;
  String _loadLabel = 'Chuẩn bị màn hình chờ…';
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    _ready = !widget.showLoading;
    if (_ready) AudioSettingsService.instance.ensureBgmPlaying();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.showLoading && !_loadStarted) {
      _loadStarted = true;
      _precacheAssets();
    }
  }

  Future<void> _precacheAssets() async {
    final audio = AudioSettingsService.instance;
    final tasks = <(String, Future<void> Function())>[
      ('Nạp trang chủ HUIT', () => _cacheImage(GameConstants.splashBgAsset)),
      ('Nạp sảnh chờ HUIT', () => _cacheImage(GameConstants.lobbyBgAsset)),
      for (final hero in PlayerClassInfo.availableClasses)
        ('Nạp ${hero.name}', () => _cacheImage(hero.spriteAssetPath)),
      for (final item in Equipment.values)
        ('Nạp ${item.title}', () => _cacheImage(item.asset, width: 64)),
      (
        'Chuẩn bị âm thanh',
        () async {
          await audio.init();
          await audio.ensureBgmPlaying();
        },
      ),
      ('Đọc Điểm Cộng & trang bị', ProgressionService.instance.init),
      ('Đọc tiến trình học kì', StageProgressService.instance.init),
      ('Đọc bố cục điều khiển', ControlSettingsService.instance.init),
      ('Đọc checkpoint & thành tựu', AdventureService.instance.init),
    ];
    try {
      await _cacheImage(GameConstants.loadingBgAsset);
      await WidgetsBinding.instance.endOfFrame;
      for (var index = 0; index < tasks.length; index++) {
        if (!mounted) return;
        setState(() => _loadLabel = '${tasks[index].$1}…');
        await tasks[index].$2();
        if (!mounted) return;
        setState(() => _progress = (index + 1) / tasks.length);
        // Paint completed work before starting the next group; no fake timer.
        await WidgetsBinding.instance.endOfFrame;
      }
      if (mounted) setState(() => _ready = true);
    } catch (error) {
      debugPrint('SplashScreen preload error: $error');
      if (mounted) {
        setState(() {
          _loadFailed = true;
          _loadLabel = 'Chưa tải được dữ liệu. Hãy thử lại.';
        });
      }
    }
  }

  Future<void> _cacheImage(String path, {int? width}) async {
    if (!mounted) return;
    Object? error;
    final provider = ResizeImage.resizeIfNeeded(width, null, AssetImage(path));
    final configuration = createLocalImageConfiguration(context);
    await precacheImage(
      provider,
      context,
      onError: (exception, _) => error = exception,
    );
    if (error != null) {
      await provider.evict(configuration: configuration);
      throw StateError('Cannot load $path: $error');
    }
  }

  void _retryLoading() {
    setState(() {
      _loadFailed = false;
      _progress = 0;
      _loadLabel = 'Đang thử lại…';
    });
    _precacheAssets();
  }

  Future<void> _enterLobby() async {
    if (!_ready || _navigated || !mounted) {
      return;
    }
    _navigated = true;
    await GameHelpDialog.showOnFirstPlay(context);
    if (!mounted) return;
    AudioSettingsService.instance.playUiClick();
    AudioSettingsService.instance.ensureBgmPlaying();
    final seenIntro = await CutsceneScreen.hasSeenIntro();
    if (!mounted) return;
    final shouldShowIntro = widget.showLoading && !seenIntro;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (routeContext, _, _) => shouldShowIntro
            ? CutsceneScreen(
                type: CutsceneType.opening,
                onCompleted: () {
                  Navigator.of(routeContext).pushReplacement(
                    PageRouteBuilder(
                      pageBuilder: (_, _, _) => const MainMenuScreen(),
                      transitionsBuilder: (_, animation, _, child) =>
                          FadeTransition(opacity: animation, child: child),
                      transitionDuration: const Duration(milliseconds: 300),
                    ),
                  );
                },
              )
            : const MainMenuScreen(),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
        transitionDuration: const Duration(milliseconds: 300),
      ),
    );
  }

  bool _exitDialogOpen = false;
  Future<void> _requestExit() async {
    if (_exitDialogOpen ||
        kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    _exitDialogOpen = true;
    try {
      final ok = await confirmGameNavigation(
        context,
        destination: 'exit',
        title: 'Thoát game?',
        message: 'Bạn có muốn thoát game không?',
        confirmLabel: 'Thoát game',
      );
      if (ok) {
        await AudioSettingsService.instance.suspendForExit();
        await SystemNavigator.pop();
      }
    } finally {
      _exitDialogOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _requestExit();
      },
      child: Scaffold(
        backgroundColor: GameConstants.backgroundColor,
        body: AnimatedSwitcher(
          duration: const Duration(milliseconds: 350),
          child: _buildScene(),
        ),
      ),
    );
  }

  Widget _buildScene() => Stack(
    key: ValueKey(_ready),
    fit: StackFit.expand,
    children: [
      // Nền pixel art màn hình chờ
      Image.asset(
        _ready ? GameConstants.splashBgAsset : GameConstants.loadingBgAsset,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.none,
        errorBuilder: (_, _, _) => Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [GameConstants.pixelInk, GameConstants.pixelPanelDark],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
        ),
      ),
      // Lớp phủ tối nhẹ để nổi bật tiêu đề và nút Chơi
      DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              GameConstants.pixelShadowBlack.withValues(alpha: 0.62),
              Colors.transparent,
              GameConstants.pixelShadowBlack.withValues(alpha: 0.72),
            ],
            stops: const [0.0, 0.45, 1.0],
          ),
        ),
      ),
      SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Stack(
            children: [
              // Nút cài đặt ở góc trên phải; hướng dẫn mở khi nhấn CHƠI.
              if (_ready)
                Align(
                  alignment: Alignment.topRight,
                  child: Container(
                    width: GameConstants.hudMinTouchTarget,
                    height: GameConstants.hudMinTouchTarget,
                    decoration: GameConstants.hudPixelBoxDecoration(
                      color: GameConstants.hudSurfaceColor,
                      borderColor: GameConstants.cardBorderColor,
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: IconButton(
                        key: const Key('splash_audio_settings_button'),
                        tooltip: 'Cài đặt âm thanh',
                        onPressed: () {
                          AudioSettingsService.instance.playUiClick();
                          AudioSettingsDialog.show(
                            context,
                            showReturnToStart: false,
                          );
                        },
                        icon: const Icon(
                          Icons.settings_rounded,
                          color: GameConstants.hudTextPrimaryColor,
                          size: 24,
                        ),
                      ),
                    ),
                  ),
                ),

              // Tiêu đề game ở phía trên giữa
              Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 5,
                        ),
                        decoration: GameConstants.hudPixelBoxDecoration(
                          color: GameConstants.primaryColor,
                          borderColor: GameConstants.hudGoldColor,
                          borderRadius: GameConstants.hudCornerRadius,
                        ),
                        child: Text(
                          'HUIT SURVIVAL 2D',
                          style: GameConstants.hudTextStyle(
                            fontSize: 11.5,
                            color: GameConstants.hudTextPrimaryColor,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.8,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _ready
                            ? 'SINH VIÊN HUIT ĐÁNH QUÁI DEADLINE'
                            : 'CHUẨN BỊ VÀO TRẬN',
                        textAlign: TextAlign.center,
                        style: GameConstants.hudTextStyle(
                          fontSize: _ready ? 24 : 16,
                          fontWeight: FontWeight.w900,
                          color: GameConstants.hudTextPrimaryColor,
                          letterSpacing: 0.8,
                          shadows: const [
                            Shadow(
                              color: GameConstants.pixelShadowBlack,
                              offset: Offset(2, 2),
                              blurRadius: 0,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Duy nhất 1 nút CHƠI ở phía dưới giữa
              Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: !_ready
                      ? _buildLoadingPanel()
                      : Container(
                          width: GameConstants.hudSplashPlayButtonWidth,
                          height: GameConstants.hudSplashPlayButtonHeight,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(
                              GameConstants.hudModalCornerRadius,
                            ),
                            boxShadow: GameConstants.hudPixelShadow,
                          ),
                          child: ElevatedButton.icon(
                            key: const Key('splash_play_button'),
                            onPressed: _enterLobby,
                            icon: const Icon(
                              Icons.play_arrow_rounded,
                              size: 30,
                            ),
                            label: Text(
                              'CHƠI',
                              style: GameConstants.hudTextStyle(
                                fontSize: 19,
                                color: GameConstants.pixelInk,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.8,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: GameConstants.accentColor,
                              foregroundColor: GameConstants.pixelInk,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  GameConstants.hudModalCornerRadius,
                                ),
                                side: const BorderSide(
                                  color: GameConstants.hudGoldColor,
                                  width: GameConstants.hudBorderWidth,
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );

  Widget _buildLoadingPanel() => SizedBox(
    key: const Key('startup_loading_panel'),
    width: 400,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                _loadLabel,
                maxLines: 2,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              '${(_progress * 100).round()}%',
              key: const Key('startup_progress_percent'),
              style: const TextStyle(
                color: GameConstants.pixelGold,
                fontWeight: FontWeight.w900,
                fontSize: 16,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(3),
          decoration: GameConstants.hudPixelBoxDecoration(
            color: GameConstants.pixelInk,
            borderColor: GameConstants.pixelGold,
          ),
          child: LinearProgressIndicator(
            key: const Key('startup_progress_bar'),
            value: _progress,
            minHeight: 12,
            backgroundColor: GameConstants.pixelPanelDark,
            color: GameConstants.pixelCyan,
            semanticsLabel: 'Tiến trình tải dữ liệu',
            semanticsValue: '${(_progress * 100).round()}%',
          ),
        ),
        const SizedBox(height: 8),
        if (_loadFailed)
          TextButton.icon(
            key: const Key('startup_retry_button'),
            onPressed: _retryLoading,
            icon: const Icon(Icons.refresh),
            label: const Text('Thử lại'),
          )
        else
          const Text(
            'Đang tải dữ liệu…',
            style: TextStyle(color: Colors.white70, fontSize: 11),
          ),
      ],
    ),
  );
}

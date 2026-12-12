import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants.dart';
import '../game/lobby_game.dart';
import '../models/player_class.dart';
import '../models/progression.dart';
import '../models/stage_info.dart';
import '../models/run_features.dart';
import '../services/adventure_service.dart';
import 'widgets/adventure_dialog.dart';
import '../services/audio_settings_service.dart';
import '../services/stage_progress_service.dart';
import '../services/progression_service.dart';
import '../services/control_settings_service.dart';
import 'cutscene_screen.dart';
import 'game_screen.dart';
import 'widgets/audio_settings_dialog.dart';
import 'widgets/game_controls.dart';
import 'widgets/game_help_dialog.dart';
import 'widgets/stage_map_dialog.dart';
import 'widgets/workshop_dialog.dart';
import 'widgets/navigation_dialog.dart';

/// Màn hình Sảnh chờ tương tác kiểu Soul Knight:
/// đi tới chỗ đồng đội để đổi nhân vật & đi vào cổng mở bản đồ chọn màn
class MainMenuScreen extends StatefulWidget {
  final LobbyGame? lobbyGameOverride;

  const MainMenuScreen({super.key, this.lobbyGameOverride});

  @override
  State<MainMenuScreen> createState() => _MainMenuScreenState();
}

class _MainMenuScreenState extends State<MainMenuScreen> {
  late final LobbyGame _lobbyGame;
  StageInfo _lastSelectedStage = StageInfo.defaultStage;
  int _highScore = 0;
  bool _isMapOpen = false;

  @override
  void initState() {
    super.initState();
    _lobbyGame =
        widget.lobbyGameOverride ??
        LobbyGame(
          onPortalEntered: _openStageMapSelector,
          onShopNpcEntered: _openWorkshop,
        );
    _loadHighScore();
    AudioSettingsService.instance.ensureBgmPlaying();
    StageProgressService.instance.init();
    ProgressionService.instance.init();
    AdventureService.instance.init();
    ControlSettingsService.instance.init();
  }

  Future<void> _loadHighScore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) {
        return;
      }
      setState(() {
        _highScore = prefs.getInt(GameConstants.highScoreKey) ?? 0;
      });
    } catch (_) {}
  }

  Future<void> _openStageMapSelector({RunMode mode = RunMode.standard}) async {
    if (_isMapOpen || !mounted) return;
    if (mode != RunMode.standard &&
        mode != RunMode.sandbox &&
        !StageProgressService.instance.campaignCompleted) {
      return;
    }
    _isMapOpen = true;
    final wasPaused = _lobbyGame.paused;
    _lobbyGame.setMoveDirection(Vector2.zero());
    _lobbyGame.pauseEngine();
    try {
      final chosen = await StageMapDialog.show(
        context,
        selectedClass: _lobbyGame.selectedClass,
        initialStage: _lastSelectedStage,
        mode: mode,
      );
      if (chosen == null || !mounted) return;
      _lastSelectedStage = chosen;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => GameScreen(
            selectedClass: _lobbyGame.selectedClass,
            selectedStage: chosen,
            runMode: mode,
          ),
        ),
      );
      if (mounted) _loadHighScore();
    } finally {
      if (mounted) {
        _isMapOpen = false;
        _lobbyGame.clearPortalTriggerCooldown();
        _lobbyGame.setMoveDirection(Vector2.zero());
        if (!wasPaused && ModalRoute.of(context)?.isCurrent == true) {
          _lobbyGame.resumeEngine();
        }
      }
    }
  }

  Future<void> _openAdventures() async {
    RunMode? mode;
    await _withLobbyPaused(() async {
      mode = await AdventureDialog.show(context);
      return null;
    });
    if (mounted && mode != null) await _openStageMapSelector(mode: mode!);
  }

  Future<void> _openInventory() => _withLobbyPaused(() async {
    await WorkshopDialog.showInventory(context, _lobbyGame.selectedClass);
    return null;
  });
  Future<void> _leaveLobby() => _withLobbyPaused(() async {
    final ok = await confirmGameNavigation(
      context,
      destination: 'exit',
      title: 'Thoát game?',
      message: 'Bạn có muốn thoát game không?',
      confirmLabel: 'Thoát game',
    );
    if (ok && mounted) {
      await AudioSettingsService.instance.suspendForExit();
      await SystemNavigator.pop();
      return SettingsAction.exit;
    }
    return null;
  });

  Future<void> _openAudioSettings() =>
      _withLobbyPaused(() => AudioSettingsDialog.show(context));

  Future<void> _openHelp() => _withLobbyPaused(() async {
    await GameHelpDialog.show(context);
    return null;
  });

  /// Hộp thoại chọn xem lại các cảnh Cutscene cốt truyện (Mở đầu & Kết thúc)
  Future<void> _openStoryReplay() => _withLobbyPaused(() async {
    final chosen = await showDialog<CutsceneType>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: GameConstants.hudPixelBoxDecoration(
              color: GameConstants.pixelInk,
              borderColor: GameConstants.pixelGold,
              borderWidth: 2.2,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.auto_stories_rounded,
                      color: GameConstants.pixelGold,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'XEM LẠI CỐT TRUYỆN',
                        style: GameConstants.hudTextStyle(
                          fontSize: 14,
                          color: GameConstants.pixelGold,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Colors.white70,
                        size: 20,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _buildStoryReplayTile(
                  key: const Key('story_replay_opening'),
                  imageAsset: GameConstants.cutsceneIntro1Asset,
                  title: 'Phần 1: Cơn Ác Mộng Mùa Thi',
                  subtitle: 'Đêm thi cuối kỳ kiệt sức & giấc mơ quay lại đầu kỳ',
                  accent: GameConstants.pixelCyan,
                  onTap: () =>
                      Navigator.of(dialogContext).pop(CutsceneType.opening),
                ),
                const SizedBox(height: 10),
                _buildStoryReplayTile(
                  key: const Key('story_replay_ending'),
                  imageAsset: GameConstants.cutsceneOutroAsset,
                  title: 'Phần 2: Tỉnh Giấc Sau Kỳ Thi',
                  subtitle: 'Vượt qua mọi bài thi & lời hứa không dồn deadline',
                  accent: GameConstants.pixelEmerald,
                  onTap: () =>
                      Navigator.of(dialogContext).pop(CutsceneType.ending),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (chosen != null && mounted) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (cutsceneContext) => CutsceneScreen(
            type: chosen,
            onCompleted: () => Navigator.of(cutsceneContext).pop(),
          ),
        ),
      );
    }
    return null;
  });

  Widget _buildStoryReplayTile({
    required Key key,
    required String imageAsset,
    required String title,
    required String subtitle,
    required Color accent,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: GameConstants.pixelPanelDark,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: accent.withValues(alpha: 0.7), width: 1.5),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Image.asset(
                imageAsset,
                width: 82,
                height: 50,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.none,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GameConstants.hudTextStyle(
                      fontSize: 11.5,
                      color: accent,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.play_circle_fill_rounded, color: accent, size: 26),
          ],
        ),
      ),
    );
  }

  Future<void> _openWorkshop() => _withLobbyPaused(() async {
    await WorkshopDialog.show(context, _lobbyGame.selectedClass);
    return null;
  });

  Future<void> _withLobbyPaused(Future<SettingsAction?> Function() open) async {
    if (_isMapOpen || !mounted) return;
    _isMapOpen = true;
    final wasPaused = _lobbyGame.paused;
    _lobbyGame.setMoveDirection(Vector2.zero());
    _lobbyGame.pauseEngine();
    AudioSettingsService.instance.playUiClick();
    SettingsAction? action;
    try {
      action = await open();
    } finally {
      _isMapOpen = false;
      if (mounted && action == null && !wasPaused) {
        _lobbyGame.setMoveDirection(Vector2.zero());
        _lobbyGame.resumeEngine();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Phát hiện màn hình nhỏ (như 640x360) để co gọn padding & chữ, tránh overflow
    final screenSize = MediaQuery.sizeOf(context);
    final isCompact = screenSize.width < 720 || screenSize.height < 380;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _leaveLobby();
      },
      child: Scaffold(
        backgroundColor: GameConstants.backgroundColor,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // 1. Phòng chờ Safe Room có thể điều khiển nhân vật đi lại
            RepaintBoundary(child: GameWidget(game: _lobbyGame)),

            // 2. Thanh HUD phía trên (Hồ sơ SV góc trái + Chỉ dẫn giữa + Nút tiện ích phải)
            SafeArea(
              child: Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: isCompact ? 8.0 : GameConstants.hudTopPaddingH,
                    vertical: isCompact ? 6.0 : GameConstants.hudTopPaddingV,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Góc trên trái: Thẻ hồ sơ sinh viên HUIT
                      RepaintBoundary(
                        child: ValueListenableBuilder<PlayerClassInfo>(
                          valueListenable: _lobbyGame.selectedClassNotifier,
                          builder: (context, hero, _) {
                            return ListenableBuilder(
                              listenable: ProgressionService.instance,
                              builder: (context, _) => GestureDetector(
                                key: const Key('lobby_inventory_button'),
                                onTap: _openInventory,
                                child: _HeroProfileCard(
                                  hero: hero,
                                  stats: ProgressionService.instance
                                      .loadoutFor(hero.type)
                                      .statsFor(hero),
                                  highScore: _highScore,
                                  isCompact: isCompact,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      SizedBox(width: isCompact ? 6.0 : 10.0),

                      // Góc trên giữa: Thanh chỉ dẫn ngữ cảnh gọn gàng (không chặn cảm ứng)
                      Expanded(
                        child: RepaintBoundary(
                          child: ValueListenableBuilder<LobbyInteractionTarget>(
                            valueListenable:
                                _lobbyGame.nearbyInteractionNotifier,
                            builder: (context, target, _) {
                              return _LobbyContextBanner(
                                target: target,
                                isCompact: isCompact,
                              );
                            },
                          ),
                        ),
                      ),
                      SizedBox(width: isCompact ? 6.0 : 10.0),

                      // Góc trên phải: Bản đồ Màn chơi + Cốt truyện + Hướng dẫn + Cài đặt
                      RepaintBoundary(
                        child: _LobbyTopActions(
                          isCompact: isCompact,
                          onOpenStageMap: _openStageMapSelector,
                          onOpenAudioSettings: _openAudioSettings,
                          onOpenHelp: _openHelp,
                          onOpenStory: _openStoryReplay,
                          onOpenAdventures: _openAdventures,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            SafeArea(
              child: ListenableBuilder(
                listenable: ControlSettingsService.instance,
                builder: (context, _) => LayoutBuilder(
                  builder: (context, constraints) {
                    final rect = ControlSettingsService.instance.rectFor(
                      TouchControl.move,
                      constraints.biggest,
                    );
                    return Stack(
                      children: [
                        Positioned.fromRect(
                          rect: rect,
                          child: RepaintBoundary(
                            child: VirtualJoystick(
                              size: rect.width,
                              knobRadius: rect.width * 22 / 124,
                              onDirectionChanged: _lobbyGame.setMoveDirection,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),

            // 4. Nút Tương tác ngữ cảnh khung pixel ở góc dưới phải
            SafeArea(
              child: Align(
                alignment: Alignment.bottomRight,
                child: Padding(
                  padding: EdgeInsets.only(
                    right: isCompact
                        ? 16.0
                        : GameConstants.hudBottomMarginH + 4,
                    bottom: isCompact
                        ? 14.0
                        : GameConstants.hudBottomMarginV + 4,
                  ),
                  child: RepaintBoundary(
                    child: ValueListenableBuilder<LobbyInteractionTarget>(
                      valueListenable: _lobbyGame.nearbyInteractionNotifier,
                      builder: (context, target, _) {
                        return _LobbyInteractButton(
                          target: target,
                          isCompact: isCompact,
                          onPressed: _lobbyGame.interactOrStep,
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Thẻ hồ sơ sinh viên HUIT ở góc trên trái:
/// Avatar pixel, tên class, khoa, 3 chỉ số nhanh (HP / TĐ / ST), 2 vũ khí và Kỷ lục
class _HeroProfileCard extends StatelessWidget {
  final PlayerClassInfo hero;
  final HeroStats stats;
  final int highScore;
  final bool isCompact;

  const _HeroProfileCard({
    required this.hero,
    required this.stats,
    required this.highScore,
    required this.isCompact,
  });

  String _shortDepartment(PlayerClassType type) {
    switch (type) {
      case PlayerClassType.it:
        return 'Khoa CNTT • HUIT';
      case PlayerClassType.food:
        return 'Khoa Thực Phẩm';
      case PlayerClassType.eco:
        return 'Khoa Quản Trị KD';
    }
  }

  @override
  Widget build(BuildContext context) {
    final avatarSize = isCompact ? 26.0 : 34.0;
    final weaponSize = isCompact ? 18.0 : 22.0;

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: isCompact ? 204.0 : 260.0),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: isCompact ? 7.0 : 9.0,
          vertical: isCompact ? 5.0 : 6.0,
        ),
        decoration: GameConstants.hudPixelBoxDecoration(
          color: GameConstants.hudSurfaceColor,
          borderColor: hero.themeColor,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Hàng 1: Avatar pixel + Tên lớp/Khoa + Huy hiệu Kỷ lục
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: GameConstants.pixelPanelDark,
                    borderRadius: BorderRadius.circular(
                      GameConstants.hudBarCornerRadius,
                    ),
                    border: Border.all(
                      color: hero.themeColor.withValues(alpha: 0.8),
                      width: 1.5,
                    ),
                  ),
                  child: Image.asset(
                    hero.spriteAssetPath,
                    width: avatarSize,
                    height: avatarSize,
                    filterQuality: FilterQuality.none,
                  ),
                ),
                SizedBox(width: isCompact ? 6.0 : 8.0),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        hero.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GameConstants.hudTextStyle(
                          fontSize: isCompact ? 10.0 : 11.5,
                          color: hero.themeColor,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        _shortDepartment(hero.type),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GameConstants.hudTextStyle(
                          fontSize: isCompact ? 8.5 : 9.0,
                          color: GameConstants.hudTextSecondaryColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                // Huy hiệu Kỷ lục màu vàng pixel
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: isCompact ? 4.0 : 6.0,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: GameConstants.pixelPanelDark,
                    borderRadius: BorderRadius.circular(
                      GameConstants.hudBarCornerRadius,
                    ),
                    border: Border.all(
                      color: GameConstants.hudGoldColor.withValues(alpha: 0.85),
                      width: 1.2,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.emoji_events_rounded,
                        color: GameConstants.hudGoldColor,
                        size: isCompact ? 11.0 : 12.0,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        isCompact ? 'KL:$highScore' : 'Kỷ lục $highScore',
                        style: GameConstants.hudTextStyle(
                          fontSize: isCompact ? 8.5 : 9.0,
                          color: GameConstants.hudGoldColor,
                          fontWeight: FontWeight.w900,
                          tabularNumbers: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            SizedBox(height: isCompact ? 4.0 : 5.0),
            Container(
              height: 1,
              color: GameConstants.cardBorderColor.withValues(alpha: 0.45),
            ),
            SizedBox(height: isCompact ? 4.0 : 5.0),

            // Hàng 2: 3 chỉ số nhanh (HP, Tốc độ, Sát thương) + 2 icon vũ khí đang mang
            Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildStatChip(
                          icon: Icons.favorite_rounded,
                          text: 'HP ${stats.maxHp.toInt()}',
                          color: GameConstants.pixelEmerald,
                        ),
                        const SizedBox(width: 4),
                        _buildStatChip(
                          icon: Icons.speed_rounded,
                          text: 'TĐ ${stats.moveSpeed.toInt()}',
                          color: GameConstants.pixelCyan,
                        ),
                        const SizedBox(width: 4),
                        _buildStatChip(
                          icon: Icons.local_fire_department_rounded,
                          text: 'ST ${(stats.damageMultiplier * 100).round()}%',
                          color: GameConstants.pixelOrange,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                // Ô icon vũ khí đặc trưng của lớp
                _buildWeaponIconBox(
                  assetPath: hero.primaryWeapon.assetPath,
                  slotLabel: '1',
                  borderColor: hero.themeColor,
                  size: weaponSize,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatChip({
    required IconData icon,
    required String text,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: GameConstants.pixelPanelDark,
        borderRadius: BorderRadius.circular(GameConstants.hudBarCornerRadius),
        border: Border.all(color: color.withValues(alpha: 0.45), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: color),
          const SizedBox(width: 2),
          Text(
            text,
            style: GameConstants.hudTextStyle(
              fontSize: 8.8,
              color: GameConstants.hudTextPrimaryColor,
              fontWeight: FontWeight.w800,
              tabularNumbers: true,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWeaponIconBox({
    required String assetPath,
    required String slotLabel,
    required Color borderColor,
    required double size,
  }) {
    return Container(
      width: size + 4,
      height: size + 4,
      decoration: BoxDecoration(
        color: GameConstants.pixelPanelDark,
        borderRadius: BorderRadius.circular(GameConstants.hudBarCornerRadius),
        border: Border.all(color: borderColor, width: 1.4),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.all(2),
            child: Image.asset(
              assetPath,
              width: size - 2,
              height: size - 2,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.none,
            ),
          ),
          Positioned(
            right: 1,
            bottom: 0,
            child: Text(
              slotLabel,
              style: GameConstants.hudTextStyle(
                fontSize: 7.0,
                color: GameConstants.hudGoldColor,
                fontWeight: FontWeight.w900,
                height: 1.0,
                tabularNumbers: true,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Thanh chỉ dẫn ngữ cảnh nhỏ gọn kiểu pixel ở góc trên giữa (không che nhân vật & không chặn chạm)
class _LobbyContextBanner extends StatelessWidget {
  final LobbyInteractionTarget target;
  final bool isCompact;

  const _LobbyContextBanner({required this.target, required this.isCompact});

  @override
  Widget build(BuildContext context) {
    final hero = target.hero;
    final Color borderColor;
    if (target.isPortal) {
      borderColor = GameConstants.pixelCyan;
    } else if (target.isShopNpc) {
      borderColor = GameConstants.pixelGold;
    } else if (hero != null) {
      borderColor = hero.themeColor;
    } else {
      borderColor = GameConstants.cardBorderColor;
    }

    return IgnorePointer(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: isCompact ? 236.0 : 330.0),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: EdgeInsets.symmetric(
              horizontal: isCompact ? 8.0 : 10.0,
              vertical: isCompact ? 5.0 : 6.0,
            ),
            decoration: GameConstants.hudPixelBoxDecoration(
              color: GameConstants.hudSurfaceColor,
              borderColor: borderColor,
            ),
            child: _buildBannerContent(hero),
          ),
        ),
      ),
    );
  }

  Widget _buildBannerContent(PlayerClassInfo? hero) {
    // 1. Khi đứng gần cổng dịch chuyển
    if (target.isShopNpc) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.storefront_rounded,
            color: GameConstants.pixelGold,
            size: isCompact ? 16.0 : 18.0,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TRUNG TÂM HỖ TRỢ SV',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GameConstants.hudTextStyle(
                    fontSize: isCompact ? 10.5 : 11.5,
                    color: GameConstants.pixelGold,
                  ),
                ),
                Text(
                  'Bấm giao tiếp NPC để đổi Điểm Cộng & ĐRL',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GameConstants.hudTextStyle(
                    fontSize: isCompact ? 9.0 : 10.0,
                    color: GameConstants.pixelWhite,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (target.isPortal) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.door_sliding_rounded,
            color: GameConstants.pixelCyan,
            size: isCompact ? 16.0 : 18.0,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CỔNG DỊCH CHUYỂN',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GameConstants.hudTextStyle(
                    fontSize: isCompact ? 9.5 : 10.5,
                    color: GameConstants.pixelCyan,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  'Nhấn VÀO CỔNG để chọn Màn 1-1 → 1-4',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GameConstants.hudTextStyle(
                    fontSize: isCompact ? 8.5 : 9.5,
                    color: GameConstants.hudTextPrimaryColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    // 2. Khi đứng gần đồng đội trong sảnh
    if (hero != null) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: GameConstants.pixelPanelDark,
              borderRadius: BorderRadius.circular(
                GameConstants.hudBarCornerRadius,
              ),
              border: Border.all(color: hero.themeColor, width: 1.2),
            ),
            child: Image.asset(
              hero.spriteAssetPath,
              width: isCompact ? 20.0 : 24.0,
              height: isCompact ? 20.0 : 24.0,
              filterQuality: FilterQuality.none,
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${hero.name} • HP ${hero.maxHp.toInt()}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GameConstants.hudTextStyle(
                    fontSize: isCompact ? 9.5 : 10.5,
                    color: hero.themeColor,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  hero.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GameConstants.hudTextStyle(
                    fontSize: isCompact ? 8.2 : 9.0,
                    color: GameConstants.hudTextPrimaryColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    // 3. Bình thường: dòng hướng dẫn gọn, nằm sát mép trên không che nhân vật
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.explore_rounded,
          color: GameConstants.hudGoldColor,
          size: isCompact ? 14.0 : 16.0,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            isCompact
                ? 'Gặp đồng đội đổi NV • Vào cổng chọn màn'
                : 'Đi tới đồng đội để đổi NV • Vào cổng chọn Màn 1-1 → 1-4',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: GameConstants.hudTextStyle(
              fontSize: isCompact ? 8.8 : 9.5,
              color: GameConstants.hudTextPrimaryColor,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

/// Cụm nút tiện ích góc trên phải: Bản đồ Chọn Màn + Cài đặt âm thanh (>=48dp)
class _LobbyTopActions extends StatelessWidget {
  final bool isCompact;
  final VoidCallback onOpenStageMap;
  final VoidCallback onOpenAudioSettings;
  final VoidCallback onOpenHelp;
  final VoidCallback onOpenStory;
  final VoidCallback onOpenAdventures;

  const _LobbyTopActions({
    required this.isCompact,
    required this.onOpenStageMap,
    required this.onOpenAudioSettings,
    required this.onOpenHelp,
    required this.onOpenStory,
    required this.onOpenAdventures,
  });

  @override
  Widget build(BuildContext context) {
    // Cộng thêm 2 lần độ dày viền để vùng bấm bên trong luôn đạt đủ >= 48x48dp
    const outerButtonSize =
        GameConstants.hudMinTouchTarget + GameConstants.hudBorderWidth * 2;
    final buttonGap = isCompact ? 5.0 : 8.0;

    Widget utility(
      Key key,
      IconData icon,
      String tooltip,
      VoidCallback onTap,
    ) => Container(
      width: outerButtonSize,
      height: outerButtonSize,
      decoration: GameConstants.hudPixelBoxDecoration(
        color: GameConstants.hudSurfaceColor,
        borderColor: GameConstants.cardBorderColor,
      ),
      child: Material(
        color: Colors.transparent,
        child: IconButton(
          key: key,
          tooltip: tooltip,
          onPressed: onTap,
          icon: Icon(icon, color: GameConstants.hudTextPrimaryColor, size: 22),
        ),
      ),
    );
    final settings = utility(
      const Key('lobby_audio_settings_button'),
      Icons.settings_rounded,
      'Cài đặt',
      onOpenAudioSettings,
    );
    final help = utility(
      const Key('lobby_help_button'),
      Icons.help_outline_rounded,
      'Hướng dẫn chơi',
      onOpenHelp,
    );
    final story = utility(
      const Key('lobby_story_button'),
      Icons.auto_stories_rounded,
      'Xem lại cốt truyện',
      onOpenStory,
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        utility(
          const Key('lobby_adventure_button'),
          Icons.emoji_events_rounded,
          'Hồ sơ • Thử thách',
          onOpenAdventures,
        ),
        SizedBox(width: buttonGap),
        // Nút mở nhanh Bản đồ Chọn Màn (vùng chạm >= 48dp)
        Container(
          constraints: const BoxConstraints(
            minWidth: outerButtonSize,
            minHeight: outerButtonSize,
          ),
          height: outerButtonSize,
          decoration: GameConstants.hudPixelBoxDecoration(
            color: GameConstants.pixelPanelDark,
            borderColor: GameConstants.accentColor,
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: const Key('lobby_stage_map_button'),
              borderRadius: BorderRadius.circular(
                GameConstants.hudCornerRadius,
              ),
              onTap: onOpenStageMap,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: isCompact ? 6.0 : 9.0,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.map_rounded,
                      color: GameConstants.hudGoldColor,
                      size: isCompact ? 15.0 : 18.0,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Màn chơi',
                      style: GameConstants.hudTextStyle(
                        fontSize: isCompact ? 9.5 : 10.5,
                        color: GameConstants.hudTextPrimaryColor,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        SizedBox(width: buttonGap),

        if (isCompact)
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              settings,
              SizedBox(height: buttonGap),
              story,
              SizedBox(height: buttonGap),
              help,
            ],
          )
        else
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              story,
              SizedBox(width: buttonGap),
              help,
              SizedBox(width: buttonGap),
              settings,
            ],
          ),
      ],
    );
  }
}

/// Nút tương tác khung pixel nổi bật theo ngữ cảnh ở góc dưới phải (VÀO CỔNG / ĐỔI NV / LƯỚT)
class _LobbyInteractButton extends StatefulWidget {
  final LobbyInteractionTarget target;
  final bool isCompact;
  final VoidCallback onPressed;

  const _LobbyInteractButton({
    required this.target,
    required this.isCompact,
    required this.onPressed,
  });

  @override
  State<_LobbyInteractButton> createState() => _LobbyInteractButtonState();
}

class _LobbyInteractButtonState extends State<_LobbyInteractButton> {
  bool _isPressed = false;

  String _shortClassTag(PlayerClassType type) {
    switch (type) {
      case PlayerClassType.it:
        return 'SV IT';
      case PlayerClassType.food:
        return 'SV TP';
      case PlayerClassType.eco:
        return 'SV KT';
    }
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.target;
    final buttonSize = widget.isCompact
        ? 84.0
        : GameConstants.hudLobbyInteractButtonSize;

    final IconData icon;
    final String label;
    final String subBadge;
    final Color accent;
    final Color borderColor;
    final Color bgColor;

    if (target.isPortal) {
      icon = Icons.door_sliding_rounded;
      label = 'VÀO CỔNG';
      subBadge = '1-1..1-4';
      accent = GameConstants.pixelCyan;
      borderColor = GameConstants.pixelCyan;
      bgColor = const Color(0xE6102B3D);
    } else if (target.isShopNpc) {
      icon = Icons.storefront_rounded;
      label = 'HỖ TRỢ SV';
      subBadge = 'NPC SHOP';
      accent = GameConstants.pixelGold;
      borderColor = GameConstants.pixelGold;
      bgColor = const Color(0xE62E2208);
    } else if (target.hero != null) {
      icon = Icons.swap_horiz_rounded;
      label = 'ĐỔI NV';
      subBadge = _shortClassTag(target.hero!.type);
      accent = target.hero!.themeColor;
      borderColor = target.hero!.themeColor;
      bgColor = GameConstants.pixelPanelDark;
    } else {
      icon = Icons.bolt_rounded;
      label = 'LƯỚT';
      subBadge = 'NHANH';
      accent = GameConstants.hudTextPrimaryColor;
      borderColor = GameConstants.cardBorderColor;
      bgColor = GameConstants.hudSurfaceColor;
    }

    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        key: const Key('lobby_interact_button'),
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) => setState(() => _isPressed = false),
        onTapCancel: () => setState(() => _isPressed = false),
        onTap: widget.onPressed,
        child: AnimatedScale(
          scale: _isPressed ? 0.92 : 1.0,
          duration: const Duration(milliseconds: 75),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: buttonSize,
            height: buttonSize,
            padding: const EdgeInsets.all(4),
            decoration: GameConstants.hudPixelBoxDecoration(
              color: bgColor,
              borderColor: borderColor,
              borderWidth: target.hasTarget
                  ? 2.5
                  : GameConstants.hudBorderWidth,
              borderRadius: GameConstants.hudModalCornerRadius,
            ),
            child: Container(
              // Viền trong mảnh tạo cảm giác nút nổi kiểu game pixel cổ điển
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(
                  GameConstants.hudCornerRadius - 1,
                ),
                border: Border.all(
                  color: accent.withValues(
                    alpha: target.hasTarget ? 0.45 : 0.20,
                  ),
                  width: 1,
                ),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      icon,
                      color: accent,
                      size: widget.isCompact ? 24.0 : 28.0,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GameConstants.hudTextStyle(
                        fontSize: widget.isCompact
                            ? 9.5
                            : GameConstants.hudStatFontSize,
                        color: target.hasTarget
                            ? accent
                            : GameConstants.hudTextPrimaryColor,
                        fontWeight: FontWeight.w900,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: GameConstants.pixelInk.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(
                          GameConstants.hudBarCornerRadius,
                        ),
                      ),
                      child: Text(
                        subBadge,
                        style: GameConstants.hudTextStyle(
                          fontSize: 8.0,
                          color: target.hasTarget
                              ? GameConstants.hudGoldColor
                              : GameConstants.hudTextSecondaryColor,
                          fontWeight: FontWeight.w800,
                          height: 1.1,
                          tabularNumbers: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

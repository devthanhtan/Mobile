import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../constants.dart';
import '../game/huit_game.dart';
import '../models/player_class.dart';
import '../models/stage_info.dart';
import '../services/progression_service.dart';
import '../utils/fps_monitor.dart';
import 'cutscene_screen.dart';
import 'widgets/audio_settings_dialog.dart';
import 'widgets/game_controls.dart';
import 'widgets/game_help_dialog.dart';

/// Màn hình chiến đấu nằm ngang tích hợp HUD sinh tồn 5 phút, Boss HP Bar và cụm nút Soul Knight
/// Mỗi cụm HUD và GameWidget đều được bọc RepaintBoundary để cô lập layer vẽ ở 60 FPS.
class GameScreen extends StatefulWidget {
  final PlayerClassInfo selectedClass;
  final StageInfo? selectedStage;
  // [TẠM THỜI] Hỗ trợ test Boss nhanh: bật true để vào thẳng pha Boss không cần chờ 5 phút
  final bool quickBossTest;

  const GameScreen({
    super.key,
    required this.selectedClass,
    this.selectedStage,
    this.quickBossTest = false,
  });

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  late final HuitDeadlineGame _game;
  late final StageInfo _stage;
  bool _isPaused = false;
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    _stage = widget.selectedStage ?? StageInfo.defaultStage;
    _game = HuitDeadlineGame(
      selectedClass: widget.selectedClass,
      selectedStage: _stage,
      quickBossTest: widget.quickBossTest,
    );
  }

  String _formatDuration(double totalSeconds) {
    final clamped = totalSeconds.ceil().clamp(0, 3600);
    final minutes = (clamped ~/ 60).toString().padLeft(2, '0');
    final seconds = (clamped % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  void _togglePause() {
    setState(() {
      _isPaused = !_isPaused;
      if (_isPaused) {
        _game.clearPlayerInput();
      }
      _game.isPausedByUi = _isPaused;
      _game.paused = _isPaused;
    });
  }

  Future<void> _openGameDialog({bool help = false}) async {
    if (_dialogOpen || _game.isChoosingUpgrade) return;
    _dialogOpen = true;
    final wasPaused = _game.paused;
    final wasUiPaused = _game.isPausedByUi;
    _game.clearPlayerInput();
    _game.isPausedByUi = true;
    _game.pauseEngine();
    SettingsAction? action;
    try {
      await _game.bankCoins();
      if (!mounted) return;
      if (help) {
        await GameHelpDialog.show(context);
      } else {
        action = await AudioSettingsDialog.show(context);
      }
    } finally {
      _dialogOpen = false;
      if (mounted && action == null) {
        _game.clearPlayerInput();
        _game.isPausedByUi = wasUiPaused;
        if (!wasPaused) _game.resumeEngine();
      }
    }
  }

  void _restartMatch() {
    setState(() {
      _isPaused = false;
      _game.paused = false;
      _game.resetGame();
    });
  }

  // [TẠM THỜI] Hỗ trợ test Boss nhanh: tắt tạm dừng và gọi Boss xuất hiện tức thì
  void _triggerQuickBossFromPause() {
    setState(() {
      _isPaused = false;
      _game.isPausedByUi = false;
      _game.paused = false;
    });
    _game.triggerQuickBossForTest();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GameConstants.backgroundColor,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Nền FlameGame Engine bọc RepaintBoundary riêng biệt với lớp HUD
          RepaintBoundary(child: GameWidget(game: _game)),

          // 2. HUD phía trên (HP, Khiên, Xu, Đồng hồ 05:00 hoặc Boss HP Bar)
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: GameConstants.hudTopPaddingH,
                  vertical: GameConstants.hudTopPaddingV,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RepaintBoundary(child: _buildLeftPlayerStatsHud()),
                    const SizedBox(width: 8),
                    Expanded(
                      child: RepaintBoundary(
                        child: _buildCenterSurvivalOrBossHud(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    RepaintBoundary(child: _buildRightControlsHud()),
                  ],
                ),
              ),
            ),
          ),

          // 2b. Bộ đếm FPS / Frame time (chỉ hiển thị trong debug / profile / SHOW_FPS)
          if (FpsOverlayWidget.isEnabled)
            SafeArea(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: FpsOverlayWidget(game: _game),
                ),
              ),
            ),

          // 3. Banner cảnh báo Boss khi vừa hết 5 phút & quái thường biến mất
          RepaintBoundary(
            child: ValueListenableBuilder<bool>(
              valueListenable: _game.showBossWarningNotifier,
              builder: (context, showWarning, _) {
                if (!showWarning) {
                  return const SizedBox.shrink();
                }
                return IgnorePointer(
                  child: Center(
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 70),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 12,
                      ),
                      decoration: GameConstants.hudPixelBoxDecoration(
                        color: GameConstants.hudWarningBannerBgColor,
                        borderColor: GameConstants.hudGoldColor,
                        borderRadius: GameConstants.hudModalCornerRadius,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Image.asset(
                            _stage.bossAssetPath,
                            width: 54,
                            height: 54,
                            filterQuality: FilterQuality.none,
                          ),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.quickBossTest
                                      ? 'CHẾ ĐỘ TEST BOSS NHANH — CHUẨN BỊ CHIẾN ĐẤU!'
                                      : 'HẾT 02:00 SINH TỒN — QUÁI THƯỜNG ĐÃ BIẾN MẤT!',
                                  style: GameConstants.hudTextStyle(
                                    fontSize: GameConstants.hudBossWarningSubSize,
                                    color: GameConstants.hudGoldColor,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${_stage.bossName.toUpperCase()} XUẤT HIỆN!',
                                  style: GameConstants.hudTextStyle(
                                    fontSize: GameConstants.hudBossWarningTitleSize,
                                    color: GameConstants.hudTextPrimaryColor,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _stage.bossIntroLine,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: GameConstants.hudTextStyle(
                                    fontSize: 11.5,
                                    color: GameConstants.pixelCream,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          // 4. Joystick di chuyển góc dưới trái (cô lập bằng RepaintBoundary)
          SafeArea(
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Padding(
                padding: const EdgeInsets.only(
                  left: GameConstants.hudBottomMarginH,
                  bottom: GameConstants.hudBottomMarginV,
                ),
                child: RepaintBoundary(
                  child: VirtualJoystick(
                    size: GameConstants.hudJoystickSize,
                    knobRadius: GameConstants.hudJoystickKnobRadius,
                    onDirectionChanged: _game.setMoveDirection,
                  ),
                ),
              ),
            ),
          ),

          // 5. Cụm nút góc dưới phải kiểu Soul Knight: Bắn (trái) + Đổi vũ khí & Dash 8s (phải)
          SafeArea(
            child: Align(
              alignment: Alignment.bottomRight,
              child: Padding(
                padding: const EdgeInsets.only(
                  right: GameConstants.hudBottomMarginH,
                  bottom: GameConstants.hudBottomMarginV,
                ),
                child: RepaintBoundary(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: ShootButton(
                          size: GameConstants.hudShootButtonSize,
                          onShootingChanged: (active) =>
                              _game.setShooting(active),
                          onAimChanged: (dir) {
                            if (dir != null) {
                              _game.setShooting(true, aimDirection: dir);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: GameConstants.hudButtonGap + 2),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ValueListenableBuilder<int>(
                            valueListenable: _game.activeWeaponIndexNotifier,
                            builder: (context, weaponIdx, _) {
                              final weapons = widget.selectedClass.loadout;
                              final weapon =
                                  weapons[weaponIdx.clamp(
                                    0,
                                    weapons.length - 1,
                                  )];
                              return WeaponSwitchButton(
                                size: GameConstants.hudWeaponSwitchButtonSize,
                                weaponAssetPath: weapon.assetPath,
                                activeSlotNumber: weaponIdx + 1,
                                onSwitch: _game.switchWeapon,
                              );
                            },
                          ),
                          const SizedBox(height: GameConstants.hudButtonGap),
                          // DashButton tự lắng nghe dashCooldownNotifier qua CustomPainter (không rebuild 60Hz)
                          ValueListenableBuilder<double>(
                            valueListenable: _game.dashCooldownTotalNotifier,
                            builder: (context, total, _) => DashButton(
                              size: GameConstants.hudDashButtonSize,
                              cooldownListenable: _game.dashCooldownNotifier,
                              cooldownTotal: total,
                              onDash: _game.triggerDash,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // 6. Overlay Tạm dừng hoặc Kết thúc trận (Chiến thắng / Thất bại)
          ValueListenableBuilder<GameMatchResult>(
            valueListenable: _game.matchResultNotifier,
            builder: (context, result, _) {
              if (result == GameMatchResult.playing && !_isPaused) {
                return const SizedBox.shrink();
              }
              return _buildModalOverlay(result);
            },
          ),
          ValueListenableBuilder<List<RunUpgrade>>(
            valueListenable: _game.upgradeChoicesNotifier,
            builder: (context, choices, _) => PopScope(
              canPop: choices.isEmpty,
              child: choices.isEmpty
                  ? const SizedBox.shrink()
                  : _buildUpgradeOverlay(choices),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUpgradeOverlay(List<RunUpgrade> choices) {
    Widget card(RunUpgrade upgrade) => ElevatedButton(
      key: ValueKey('upgrade_${upgrade.name}'),
      onPressed: () => _game.chooseRunUpgrade(upgrade),
      style: ElevatedButton.styleFrom(
        backgroundColor: GameConstants.pixelPanelDark,
        foregroundColor: GameConstants.pixelWhite,
        padding: const EdgeInsets.all(16),
        side: const BorderSide(color: GameConstants.pixelCyan, width: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(upgrade.icon, color: GameConstants.pixelCyan, size: 30),
          const SizedBox(height: 8),
          Text(
            upgrade.title,
            textAlign: TextAlign.center,
            style: GameConstants.hudTextStyle(fontSize: 15),
          ),
          const SizedBox(height: 8),
          Text(
            upgrade.description,
            textAlign: TextAlign.center,
            style: GameConstants.hudTextStyle(
              fontSize: 12,
              color: GameConstants.hudGoldColor,
            ),
          ),
        ],
      ),
    );
    return Stack(
      key: const Key('run_upgrade_overlay'),
      children: [
        const ModalBarrier(
          dismissible: false,
          color: GameConstants.hudOverlayScrimColor,
        ),
        SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 760),
                padding: const EdgeInsets.all(18),
                decoration: GameConstants.hudPixelBoxDecoration(
                  color: GameConstants.cardColor,
                  borderColor: GameConstants.hudGoldColor,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'HẠ 70 QUÁI • CHỌN 1 NÂNG CẤP',
                      textAlign: TextAlign.center,
                      style: GameConstants.hudTextStyle(
                        fontSize: 18,
                        color: GameConstants.hudGoldColor,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Trận đấu đang dừng. Chọn một thẻ để tiếp tục.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        if (constraints.maxWidth < 540) {
                          return Column(
                            children: [
                              for (final upgrade in choices)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: SizedBox(
                                    width: double.infinity,
                                    child: card(upgrade),
                                  ),
                                ),
                            ],
                          );
                        }
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var i = 0; i < choices.length; i++) ...[
                              if (i > 0) const SizedBox(width: 12),
                              Expanded(child: card(choices[i])),
                            ],
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Một lần mỗi trận • Chơi lại sẽ trở về chỉ số ban đầu',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLeftPlayerStatsHud() {
    return Container(
      key: const Key('hud_player_stats'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: GameConstants.hudPixelBoxDecoration(
        color: GameConstants.hudSurfaceColor,
        borderColor: widget.selectedClass.themeColor,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: GameConstants.pixelPanelDark,
              borderRadius: BorderRadius.circular(
                GameConstants.hudBarCornerRadius,
              ),
              border: Border.all(
                color: GameConstants.cardBorderColor,
                width: 1.5,
              ),
            ),
            child: Image.asset(
              widget.selectedClass.spriteAssetPath,
              width: 30,
              height: 30,
              filterQuality: FilterQuality.none,
            ),
          ),
          const SizedBox(width: 8),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Hàng 1: Thanh Máu + Khiên
              ListenableBuilder(
                listenable: Listenable.merge([
                  _game.playerHpNotifier,
                  _game.playerMaxHpNotifier,
                ]),
                builder: (context, _) {
                  final hp = _game.playerHpNotifier.value;
                  final maxHp = _game.playerMaxHpNotifier.value;
                  final ratio = maxHp > 0 ? (hp / maxHp).clamp(0.0, 1.0) : 0.0;
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.favorite,
                        color: GameConstants.hudDangerColor,
                        size: 13,
                      ),
                      const SizedBox(width: 4),
                      Container(
                        width: GameConstants.hudHpBarWidth,
                        height: GameConstants.hudHpBarHeight,
                        decoration: BoxDecoration(
                          color: GameConstants.hudTrackBgColor,
                          borderRadius: BorderRadius.circular(
                            GameConstants.hudBarCornerRadius,
                          ),
                          border: Border.all(
                            color: GameConstants.cardBorderColor,
                            width: 1.2,
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(
                            GameConstants.hudBarCornerRadius - 1,
                          ),
                          child: LinearProgressIndicator(
                            value: ratio,
                            backgroundColor: Colors.transparent,
                            valueColor: AlwaysStoppedAnimation(
                              ratio > 0.35
                                  ? GameConstants.hudHpHealthyColor
                                  : GameConstants.hudDangerColor,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '${hp.ceil()}/${maxHp.toInt()}',
                        style: GameConstants.hudTextStyle(
                          fontSize: GameConstants.hudStatFontSize,
                          color: GameConstants.hudTextPrimaryColor,
                          fontWeight: FontWeight.w900,
                          tabularNumbers: true,
                        ),
                      ),
                      ValueListenableBuilder<int>(
                        valueListenable: _game.shieldCountNotifier,
                        builder: (context, shields, _) {
                          if (shields <= 0) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.shield,
                                  color: GameConstants.dashCyanColor,
                                  size: 13,
                                ),
                                Text(
                                  '$shields',
                                  style: GameConstants.hudTextStyle(
                                    fontSize: GameConstants.hudStatFontSize,
                                    color: GameConstants.dashCyanColor,
                                    fontWeight: FontWeight.w900,
                                    tabularNumbers: true,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 3),
              // Hàng 1b: Thanh Chất Xám (Mana = số lần bắn)
              ListenableBuilder(
                listenable: Listenable.merge([
                  _game.playerBrainpowerNotifier,
                  _game.playerMaxBrainpowerNotifier,
                ]),
                builder: (context, _) {
                  final bp = _game.playerBrainpowerNotifier.value;
                  final maxBp = _game.playerMaxBrainpowerNotifier.value;
                  final ratio = maxBp > 0 ? (bp / maxBp).clamp(0.0, 1.0) : 0.0;
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.psychology_rounded,
                        color: GameConstants.pixelCyan,
                        size: 13,
                      ),
                      const SizedBox(width: 4),
                      Container(
                        width: GameConstants.hudHpBarWidth,
                        height: GameConstants.hudHpBarHeight - 2,
                        decoration: BoxDecoration(
                          color: GameConstants.hudTrackBgColor,
                          borderRadius: BorderRadius.circular(
                            GameConstants.hudBarCornerRadius,
                          ),
                          border: Border.all(
                            color: GameConstants.cardBorderColor,
                            width: 1.0,
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(
                            GameConstants.hudBarCornerRadius - 1,
                          ),
                          child: LinearProgressIndicator(
                            value: ratio,
                            backgroundColor: Colors.transparent,
                            valueColor: const AlwaysStoppedAnimation(
                              GameConstants.pixelCyan,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '${bp.floor()}/${maxBp.toInt()}',
                        style: GameConstants.hudTextStyle(
                          fontSize: GameConstants.hudStatFontSize - 0.5,
                          color: GameConstants.pixelCyan,
                          fontWeight: FontWeight.w800,
                          tabularNumbers: true,
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 3),
              // Hàng 2: Điểm Cộng + Số quái hạ gục
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ValueListenableBuilder<int>(
                    valueListenable: _game.coinCountNotifier,
                    builder: (context, coins, _) => Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.monetization_on,
                          color: GameConstants.hudGoldColor,
                          size: 12,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '$coins',
                          style: GameConstants.hudTextStyle(
                            fontSize: GameConstants.hudStatFontSize,
                            color: GameConstants.hudGoldColor,
                            fontWeight: FontWeight.w800,
                            tabularNumbers: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  ValueListenableBuilder<int>(
                    valueListenable: _game.killCountNotifier,
                    builder: (context, kills, _) => Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.local_fire_department,
                          color: GameConstants.accentColor,
                          size: 12,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '$kills',
                          style: GameConstants.hudTextStyle(
                            fontSize: GameConstants.hudStatFontSize,
                            color: GameConstants.pixelCream,
                            fontWeight: FontWeight.w800,
                            tabularNumbers: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Cụm HUD trên-giữa căn thẳng mép trên với thanh máu người chơi:
  /// - Pha sinh tồn: hiện hộp Đồng hồ đếm ngược 05:00 (`Key('hud_survival_timer')`).
  /// - Pha Boss: đồng hồ biến mất, nhường nguyên vị trí cho Thanh máu Boss (`Key('hud_boss_hp_bar')`).
  Widget _buildCenterSurvivalOrBossHud() {
    return Align(
      alignment: Alignment.topCenter,
      heightFactor: 1.0,
      child: ValueListenableBuilder<String?>(
        valueListenable: _game.rewardPromptNotifier,
        builder: (context, rewardPrompt, _) {
          if (rewardPrompt != null) {
            return Container(
              key: const Key('hud_reward_prompt'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: GameConstants.hudPixelBoxDecoration(
                color: GameConstants.hudSurfaceColor,
                borderColor: GameConstants.pixelGold,
              ),
              child: Text(
                rewardPrompt,
                textAlign: TextAlign.center,
                style: GameConstants.hudTextStyle(
                  fontSize: 11.5,
                  color: GameConstants.pixelGold,
                  fontWeight: FontWeight.w900,
                ),
              ),
            );
          }
          return ValueListenableBuilder<bool>(
            valueListenable: _game.isBossPhaseNotifier,
            builder: (context, isBossPhase, _) {
          // Khi bật chế độ quickBossTest thì hiện luôn thanh máu Boss từ frame đầu, tránh chớp đồng hồ 05:00
          if (!isBossPhase && !widget.quickBossTest) {
            return ValueListenableBuilder<double>(
              valueListenable: _game.remainingSurvivalSecondsNotifier,
              builder: (context, remaining, _) {
                final isUrgent = remaining <= 30.0;
                return Container(
                  key: const Key('hud_survival_timer'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: GameConstants.hudPixelBoxDecoration(
                    color: GameConstants.hudSurfaceColor,
                    borderColor: isUrgent
                        ? GameConstants.hudDangerColor
                        : GameConstants.hudGoldColor,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.timer_rounded,
                        color: isUrgent
                            ? GameConstants.hudDangerColor
                            : GameConstants.hudGoldColor,
                        size: 15,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _formatDuration(remaining),
                        style: GameConstants.hudTextStyle(
                          fontSize: 13.5,
                          color: isUrgent
                              ? GameConstants.hudDangerColor
                              : GameConstants.hudTextPrimaryColor,
                          fontWeight: FontWeight.w900,
                          tabularNumbers: true,
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          }

          return ValueListenableBuilder<double>(
            valueListenable: _game.bossHpNotifier,
            builder: (context, bossHp, _) {
              final maxHp = _game.bossMaxHpNotifier.value;
              final ratio = maxHp > 0 ? (bossHp / maxHp).clamp(0.0, 1.0) : 0.0;
              return Container(
                key: const Key('hud_boss_hp_bar'),
                constraints: const BoxConstraints(
                  maxWidth: GameConstants.hudBossBarMaxWidth,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: GameConstants.hudPixelBoxDecoration(
                  color: GameConstants.hudBossPanelBgColor,
                  borderColor: GameConstants.hudDangerColor,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            _stage.bossTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GameConstants.hudTextStyle(
                              fontSize: GameConstants.hudBossTitleFontSize,
                              color: GameConstants.hudGoldColor,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          flex: 0,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '${bossHp.ceil()}/${maxHp.toInt()}',
                              maxLines: 1,
                              style: GameConstants.hudTextStyle(
                                fontSize: GameConstants.hudStatFontSize,
                                color: GameConstants.hudTextPrimaryColor,
                                fontWeight: FontWeight.w800,
                                tabularNumbers: true,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Container(
                      decoration: BoxDecoration(
                        color: GameConstants.hudTrackBgColor,
                        borderRadius: BorderRadius.circular(
                          GameConstants.hudBarCornerRadius,
                        ),
                        border: Border.all(
                          color: GameConstants.pixelDeepCrimson,
                          width: 1.2,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(
                          GameConstants.hudBarCornerRadius - 1,
                        ),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: GameConstants.hudBossBarHeight,
                          backgroundColor: Colors.transparent,
                          valueColor: const AlwaysStoppedAnimation(
                            GameConstants.hudDangerColor,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      );
        },
      ),
    );
  }

  Widget _buildRightControlsHud() {
    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          constraints: const BoxConstraints(
            maxWidth: GameConstants.hudStageChipMaxWidth,
          ),
          padding: EdgeInsets.symmetric(
            horizontal: widget.quickBossTest ? 7 : 10,
            vertical: widget.quickBossTest ? 4 : 7,
          ),
          decoration: GameConstants.hudPixelBoxDecoration(
            color: GameConstants.hudSurfaceColor,
            borderColor: widget.quickBossTest
                ? GameConstants.hudDangerColor
                : _stage.themeColor,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Màn ${_stage.stageCode}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GameConstants.hudTextStyle(
                  fontSize: GameConstants.hudStageFontSize,
                  color: GameConstants.hudTextPrimaryColor,
                  fontWeight: FontWeight.w900,
                  tabularNumbers: true,
                ),
              ),
              // [TẠM THỜI] Hỗ trợ test Boss nhanh: nhãn nhỏ trên chip Màn chơi
              if (widget.quickBossTest)
                Text(
                  'TEST BOSS',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GameConstants.hudTextStyle(
                    fontSize: 8.0,
                    color: GameConstants.hudGoldColor,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.2,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        _buildPixelHudIconButton(
          key: const Key('game_audio_settings_button'),
          icon: Icons.settings_rounded,
          iconSize: 22,
          onTap: _openGameDialog,
        ),
        const SizedBox(width: 8),
        _buildPixelHudIconButton(
          icon: Icons.pause_rounded,
          iconSize: 24,
          onTap: _togglePause,
        ),
      ],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        controls,
        const SizedBox(height: 6),
        Tooltip(
          message: 'Hướng dẫn chơi',
          child: _buildPixelHudIconButton(
            key: const Key('game_help_button'),
            icon: Icons.help_outline_rounded,
            iconSize: 24,
            onTap: () => _openGameDialog(help: true),
          ),
        ),
      ],
    );
  }

  Widget _buildPixelHudIconButton({
    Key? key,
    required IconData icon,
    required double iconSize,
    required VoidCallback onTap,
  }) {
    return Container(
      key: key,
      width: GameConstants.hudMinTouchTarget,
      height: GameConstants.hudMinTouchTarget,
      decoration: GameConstants.hudPixelBoxDecoration(
        color: GameConstants.hudSurfaceColor,
        borderColor: GameConstants.cardBorderColor,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(
            GameConstants.hudCornerRadius - 1,
          ),
          onTap: onTap,
          child: Icon(
            icon,
            color: GameConstants.hudTextPrimaryColor,
            size: iconSize,
          ),
        ),
      ),
    );
  }

  Widget _buildModalOverlay(GameMatchResult result) {
    final bool isWin = result == GameMatchResult.victory;
    final bool isLose = result == GameMatchResult.gameOver;
    final String title;
    final Color titleColor;
    final Color borderColor;
    if (isWin) {
      title = 'CHIẾN THẮNG! ĐÃ VƯỢT QUA ${_stage.bossName.toUpperCase()}';
      titleColor = GameConstants.hudGoldColor;
      borderColor = GameConstants.hudGoldColor;
    } else if (isLose) {
      title = 'THẤT BẠI! BỊ DEADLINE ĐÁNH GỤC';
      titleColor = GameConstants.hudDangerColor;
      borderColor = GameConstants.hudDangerColor;
    } else {
      title = 'TẠM DỪNG TRẬN ĐẤU';
      titleColor = GameConstants.hudTextPrimaryColor;
      borderColor = GameConstants.cardBorderColor;
    }

    return Container(
      color: GameConstants.hudOverlayScrimColor,
      alignment: Alignment.center,
      child: Container(
        width: GameConstants.hudModalWidth,
        padding: const EdgeInsets.all(20),
        decoration: GameConstants.hudPixelBoxDecoration(
          color: GameConstants.cardColor,
          borderColor: borderColor,
          borderRadius: GameConstants.hudModalCornerRadius,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: GameConstants.hudTextStyle(
                fontSize: GameConstants.hudModalTitleSize,
                color: titleColor,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Điểm: ${_game.score}   •   Tiêu diệt: ${_game.killCount}   •   Xu: ${_game.coinCount}',
              textAlign: TextAlign.center,
              style: GameConstants.hudTextStyle(
                fontSize: GameConstants.hudModalBodySize,
                color: GameConstants.pixelCream,
                fontWeight: FontWeight.w700,
                tabularNumbers: true,
              ),
            ),
            const SizedBox(height: 18),
            if (isWin || isLose)
              FutureBuilder<bool>(
                future: _game.banking,
                builder: (context, saved) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    widget.quickBossTest
                        ? 'Đấu thử: không nhận xu, không tiêu buff chuẩn bị.'
                        : saved.connectionState != ConnectionState.done
                        ? 'Đang chuyển xu vào ví…'
                        : saved.data == true
                        ? 'Xu đã chuyển vào ví • Tổng: ${ProgressionService.instance.coins} xu'
                        : 'Chưa lưu được xu. Hãy thử về sảnh để lưu lại.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: GameConstants.pixelGold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            ValueListenableBuilder<RunUpgrade?>(
              valueListenable: _game.selectedUpgradeNotifier,
              builder: (context, upgrade, _) => upgrade == null
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        'Nâng cấp: ${upgrade.title} — ${upgrade.description}',
                        textAlign: TextAlign.center,
                        style: GameConstants.hudTextStyle(
                          fontSize: 12,
                          color: GameConstants.pixelCyan,
                        ),
                      ),
                    ),
            ),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: GameConstants.hudModalButtonHeight,
                    child: OutlinedButton(
                      onPressed: () {
                        if (isWin && _stage.stageCode == '1-4') {
                          Navigator.of(context).pushReplacement(
                            MaterialPageRoute(
                              builder: (cutsceneContext) => CutsceneScreen(
                                type: CutsceneType.ending,
                                onCompleted: () =>
                                    Navigator.of(cutsceneContext).pop(),
                              ),
                            ),
                          );
                        } else {
                          Navigator.of(context).pop();
                        }
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: GameConstants.hudTextPrimaryColor,
                        backgroundColor: GameConstants.pixelInk,
                        side: const BorderSide(
                          color: GameConstants.cardBorderColor,
                          width: GameConstants.hudBorderWidth,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            GameConstants.hudCornerRadius,
                          ),
                        ),
                      ),
                      child: Text(
                        'VỀ SẢNH',
                        style: GameConstants.hudTextStyle(
                          fontSize: GameConstants.hudModalBodySize,
                          color: GameConstants.hudTextPrimaryColor,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: GameConstants.hudButtonGap),
                Expanded(
                  child: SizedBox(
                    height: GameConstants.hudModalButtonHeight,
                    child: ElevatedButton(
                      onPressed: (!isWin && !isLose)
                          ? _togglePause
                          : _restartMatch,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: GameConstants.accentColor,
                        foregroundColor: GameConstants.pixelInk,
                        elevation: 0,
                        side: const BorderSide(
                          color: GameConstants.hudGoldColor,
                          width: GameConstants.hudBorderWidth,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            GameConstants.hudCornerRadius,
                          ),
                        ),
                      ),
                      child: Text(
                        (!isWin && !isLose) ? 'TIẾP TỤC' : 'CHƠI LẠI',
                        style: GameConstants.hudTextStyle(
                          fontSize: GameConstants.hudModalBodySize,
                          color: GameConstants.pixelInk,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (!isWin && !isLose)
              TextButton.icon(
                key: const Key('pause_help_button'),
                style: TextButton.styleFrom(
                  foregroundColor: GameConstants.pixelCyan,
                ),
                onPressed: () => _openGameDialog(help: true),
                icon: const Icon(Icons.help_outline_rounded),
                label: const Text('Xem hướng dẫn chơi'),
              ),
            // [TẠM THỜI] Hỗ trợ test Boss nhanh: nút gọi Boss ngay khi đang Tạm dừng ở pha sinh tồn
            if (!isWin && !isLose && !_game.isBossPhase) ...[
              const SizedBox(height: GameConstants.hudButtonGap),
              SizedBox(
                width: double.infinity,
                height: GameConstants.hudModalButtonHeight,
                child: ElevatedButton.icon(
                  key: const Key('pause_quick_boss_button'),
                  onPressed: _triggerQuickBossFromPause,
                  icon: const Icon(
                    Icons.warning_amber_rounded,
                    size: 18,
                    color: GameConstants.hudGoldColor,
                  ),
                  label: Text(
                    '[TẠM] GỌI BOSS NGAY',
                    style: GameConstants.hudTextStyle(
                      fontSize: GameConstants.hudModalBodySize,
                      color: GameConstants.hudGoldColor,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.4,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: GameConstants.pixelDeepCrimson,
                    foregroundColor: GameConstants.hudGoldColor,
                    elevation: 0,
                    side: const BorderSide(
                      color: GameConstants.hudGoldColor,
                      width: GameConstants.hudBorderWidth,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        GameConstants.hudCornerRadius,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

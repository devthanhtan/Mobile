import 'dart:async';

import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../constants.dart';
import '../game/huit_game.dart';
import '../models/player_class.dart';
import '../models/stage_info.dart';
import '../models/run_features.dart';
import '../services/progression_service.dart';
import '../services/control_settings_service.dart';
import '../utils/fps_monitor.dart';
import 'cutscene_screen.dart';
import 'widgets/audio_settings_dialog.dart';
import 'widgets/game_controls.dart';
import 'widgets/game_help_dialog.dart';
import 'widgets/navigation_dialog.dart';

/// Màn hình chiến đấu nằm ngang tích hợp HUD sinh tồn, Boss HP Bar và cụm nút Soul Knight
/// Mỗi cụm HUD và GameWidget đều được bọc RepaintBoundary để cô lập layer vẽ ở 60 FPS.
class GameScreen extends StatefulWidget {
  final PlayerClassInfo selectedClass;
  final StageInfo? selectedStage;
  final RunMode runMode;
  final RunCheckpoint? resumeCheckpoint;

  const GameScreen({
    super.key,
    required this.selectedClass,
    this.selectedStage,
    this.runMode = RunMode.standard,
    this.resumeCheckpoint,
  });

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  late final HuitDeadlineGame _game;
  late final StageInfo _stage;
  bool _isPaused = false;
  bool _dialogOpen = false;
  bool _returningToLobby = false;

  @override
  void initState() {
    super.initState();
    _stage = widget.selectedStage ?? StageInfo.defaultStage;
    _game = HuitDeadlineGame(
      selectedClass: widget.selectedClass,
      selectedStage: _stage,
      runMode: widget.runMode,
      resumeCheckpoint: widget.resumeCheckpoint,
      survivalDurationSeconds: widget.resumeCheckpoint?.number('duration'),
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
      if (_isPaused) unawaited(_game.session.saveCheckpoint());
    });
  }

  Future<void> _openGameDialog({bool help = false}) async {
    if (_dialogOpen || _game.isChoosingDecision) return;
    _dialogOpen = true;
    final wasPaused = _game.paused;
    final wasUiPaused = _game.isPausedByUi;
    _game.clearPlayerInput();
    _game.isPausedByUi = true;
    _game.pauseEngine();
    SettingsAction? action;
    try {
      unawaited(_game.session.saveCheckpoint());
      await _game.bankCoins();
      if (!mounted) return;
      if (help) {
        await GameHelpDialog.show(context);
      } else {
        action = await AudioSettingsDialog.show(
          context,
          showReturnToLobby: true,
          beforeNavigation: _persistForNavigation,
        );
      }
    } finally {
      _dialogOpen = false;
      if (mounted && action == null) {
        _game.clearPlayerInput();
        _game.isPausedByUi = wasUiPaused;
        if (!wasPaused) _game.resumeEngine();
      }
    }
    if (mounted && action == SettingsAction.lobby) {
      await _returnToLobby(confirm: false);
    }
  }

  Future<bool> _persistForNavigation() async {
    final saved =
        _game.isGameOver ||
        _game.isVictory ||
        await _game.session.saveCheckpoint();
    final banked = await _game.bankCoins();
    if (!saved || !banked) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Chưa lưu được trận. Hãy thử lại trước khi rời.'),
          ),
        );
      }
      return false;
    }
    return true;
  }

  void _restartMatch() {
    setState(() {
      _isPaused = false;
      _game.paused = false;
      _game.resetGame();
    });
  }

  Future<void> _returnToLobby({bool confirm = true}) async {
    if (_returningToLobby || _dialogOpen) return;
    _returningToLobby = true;
    final wasPaused = _game.paused, wasUiPaused = _game.isPausedByUi;
    _game.clearPlayerInput();
    _game.isPausedByUi = true;
    _game.pauseEngine();
    bool leaving = false;
    try {
      if (confirm &&
          !_game.isVictory &&
          !await confirmGameNavigation(
            context,
            destination: 'lobby',
            title: 'Về sảnh chờ?',
            message: _game.isGameOver
                ? 'Bạn có muốn về sảnh chờ không? Trận đấu đã kết thúc.'
                : 'Bạn có muốn về sảnh chờ không? Trận đang chơi sẽ được lưu; chọn màn để tiếp tục sau.',
            confirmLabel: 'Về sảnh chờ',
          )) {
        return;
      }
      if (!await _persistForNavigation() || !mounted) return;
      if (_game.isVictory &&
          widget.runMode == RunMode.standard &&
          _stage.stageCode == '1-4') {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (cutsceneContext) => CutsceneScreen(
              type: CutsceneType.ending,
              onCompleted: () => Navigator.of(cutsceneContext).pop(),
            ),
          ),
        );
        if (!mounted) return;
      }
      leaving = true;
      Navigator.of(context).pop();
    } finally {
      if (mounted && !leaving) {
        _returningToLobby = false;
        _game.isPausedByUi = wasUiPaused;
        if (!wasPaused) _game.resumeEngine();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _returnToLobby();
      },
      child: Scaffold(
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
                                    'HẾT THỜI GIAN SINH TỒN — QUÁI THƯỜNG ĐÃ BIẾN MẤT!',
                                    style: GameConstants.hudTextStyle(
                                      fontSize:
                                          GameConstants.hudBossWarningSubSize,
                                      color: GameConstants.hudGoldColor,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${_stage.bossName.toUpperCase()} XUẤT HIỆN!',
                                    style: GameConstants.hudTextStyle(
                                      fontSize:
                                          GameConstants.hudBossWarningTitleSize,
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

            SafeArea(
              child: Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: const EdgeInsets.only(top: 72),
                  child: SizedBox(
                    width: 250,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ValueListenableBuilder<String>(
                          valueListenable: _game.bossHintNotifier,
                          builder: (context, hint, _) => hint.isEmpty
                              ? const SizedBox.shrink()
                              : Container(
                                  color: GameConstants.pixelInk.withValues(
                                    alpha: 0.8,
                                  ),
                                  padding: const EdgeInsets.all(4),
                                  child: Text(
                                    hint,
                                    key: const Key('boss_mechanic_hint'),
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    style: GameConstants.hudTextStyle(
                                      fontSize: 10,
                                      color: GameConstants.pixelWhite,
                                    ),
                                  ),
                                ),
                        ),
                        ListenableBuilder(
                          listenable: Listenable.merge([
                            _game.session.status,
                            _game.session.notice,
                          ]),
                          builder: (context, _) {
                            final lines = [
                              if (_game.session.status.value.isNotEmpty)
                                _game.session.status.value,
                              if (_game.session.notice.value.isNotEmpty)
                                _game.session.notice.value,
                            ];
                            return lines.isEmpty
                                ? const SizedBox.shrink()
                                : IgnorePointer(
                                    child: Container(
                                      margin: const EdgeInsets.only(top: 3),
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color: GameConstants.pixelInk
                                            .withValues(alpha: .85),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        lines.join('\n'),
                                        key: const Key('run_adventure_status'),
                                        textAlign: TextAlign.center,
                                        maxLines: 4,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 9,
                                          color: GameConstants.pixelGold,
                                        ),
                                      ),
                                    ),
                                  );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            _buildTouchControls(),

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
            ValueListenableBuilder<RunEvent?>(
              valueListenable: _game.session.eventOffer,
              builder: (context, event, _) => event == null
                  ? const SizedBox.shrink()
                  : PopScope(canPop: false, child: _buildEventOffer(event)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEventOffer(RunEvent event) => ColoredBox(
    color: GameConstants.hudOverlayScrimColor,
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 500),
          padding: const EdgeInsets.all(20),
          decoration: GameConstants.hudPixelBoxDecoration(
            color: GameConstants.cardColor,
            borderColor: GameConstants.pixelGold,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.bolt_rounded,
                color: GameConstants.pixelGold,
                size: 32,
              ),
              const Text(
                'CƠ HỘI TRONG TRẬN',
                style: TextStyle(color: GameConstants.pixelCyan, fontSize: 11),
              ),
              const SizedBox(height: 8),
              Text(
                event.title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                event.description,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: GameConstants.pixelCream,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('decline_run_event'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: GameConstants.pixelCyan,
                        side: const BorderSide(color: GameConstants.pixelCyan),
                      ),
                      onPressed: () => _game.session.chooseEvent(false),
                      child: const Text('Bỏ qua'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      key: const Key('accept_run_event'),
                      style: FilledButton.styleFrom(
                        backgroundColor: GameConstants.pixelGold,
                        foregroundColor: GameConstants.pixelInk,
                      ),
                      onPressed: () => _game.session.chooseEvent(true),
                      child: const Text('Nhận thử thách'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Trận đang dừng để bạn lựa chọn.',
                style: TextStyle(color: Colors.white54, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _buildTouchControls() => SafeArea(
    child: ListenableBuilder(
      listenable: ControlSettingsService.instance,
      builder: (context, _) => LayoutBuilder(
        builder: (context, constraints) {
          final settings = ControlSettingsService.instance;
          final size = constraints.biggest;
          return Stack(
            children: [
              for (final id in TouchControl.values)
                Positioned.fromRect(
                  rect: settings.rectFor(id, size),
                  child: RepaintBoundary(
                    child: _controlButton(
                      id,
                      settings.rectFor(id, size).width,
                      settings,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );

  Widget _controlButton(
    TouchControl id,
    double side,
    ControlSettingsService settings,
  ) => switch (id) {
    TouchControl.move => VirtualJoystick(
      size: side,
      knobRadius: side * 22 / 124,
      onDirectionChanged: _game.setMoveDirection,
    ),
    TouchControl.shoot => ShootButton(
      key: const Key('shoot_control'),
      size: side,
      manualAim: !settings.autoAimEnabled,
      onShootingChanged: (active) => _game.setShooting(active),
      onAimChanged: (dir) {
        if (dir != null && !settings.autoAimEnabled) {
          _game.setShooting(true, aimDirection: dir);
        }
      },
    ),
    TouchControl.skill => ValueListenableBuilder<bool>(
      valueListenable: _game.classSkillAvailableNotifier,
      builder: (context, available, _) => CooldownButton(
        key: const Key('class_skill_button'),
        size: side,
        onActivate: _game.triggerClassSkill,
        enabled: available,
        icon: widget.selectedClass.skill.icon,
        tooltip:
            '${widget.selectedClass.skill.title}: ${widget.selectedClass.skill.description} (${widget.selectedClass.skill.cost.toInt()} CX)',
        cooldownTotal: widget.selectedClass.skill.cooldown,
        cooldownListenable: _game.classSkillCooldownNotifier,
      ),
    ),
    TouchControl.dash => ValueListenableBuilder<double>(
      valueListenable: _game.dashCooldownTotalNotifier,
      builder: (context, total, _) => DashButton(
        size: side,
        cooldownListenable: _game.dashCooldownNotifier,
        cooldownTotal: total,
        onDash: _game.triggerDash,
      ),
    ),
    TouchControl.weapon => ValueListenableBuilder<int>(
      valueListenable: _game.activeWeaponIndexNotifier,
      builder: (context, index, _) => WeaponSwitchButton(
        size: side,
        weaponAssetPath: widget
            .selectedClass
            .loadout[index.clamp(0, widget.selectedClass.loadout.length - 1)]
            .assetPath,
        activeSlotNumber: index + 1,
        onSwitch: _game.switchWeapon,
      ),
    ),
  };

  Widget _buildUpgradeOverlay(List<RunUpgrade> choices) => ColoredBox(
    key: const Key('run_upgrade_overlay'),
    color: GameConstants.hudOverlayScrimColor,
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 850),
          padding: const EdgeInsets.all(14),
          decoration: GameConstants.hudPixelBoxDecoration(
            color: GameConstants.pixelInk,
            borderColor: GameConstants.pixelGold,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'CHỌN MỘT NÂNG CẤP',
                style: TextStyle(
                  color: GameConstants.pixelGold,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 5),
              const Text(
                'Chọn một thẻ để tiếp tục trận.',
                style: TextStyle(color: Colors.white60, fontSize: 12),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, c) => GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: c.maxWidth >= 480 ? 3 : 1,
                  mainAxisExtent: 250,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  children: [
                    for (final upgrade in choices) _upgradeCard(upgrade),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  Widget _upgradeCard(RunUpgrade upgrade) {
    final accent = upgrade == RunUpgrade.vitality
        ? GameConstants.pixelEmerald
        : upgrade == RunUpgrade.focus
        ? GameConstants.pixelGold
        : GameConstants.pixelCyan;
    final combo = _game.player?.comboPreview(upgrade) ?? '';
    return Material(
      color: const Color(0xFF20283E),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: accent, width: 2),
      ),
      child: InkWell(
        key: ValueKey('upgrade_${upgrade.name}'),
        onTap: () => _game.chooseRunUpgrade(upgrade),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: .12),
                    border: Border.all(color: accent.withValues(alpha: .4)),
                  ),
                  child: Icon(upgrade.icon, color: accent, size: 28),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 38,
                child: Center(
                  child: Text(
                    upgrade.title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Center(
                  child: Text(
                    upgrade.description,
                    textAlign: TextAlign.center,
                    maxLines: 4,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ),
              ),
              SizedBox(
                height: 32,
                child: Text(
                  combo,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: GameConstants.pixelEmerald,
                    fontSize: 10,
                  ),
                ),
              ),
              Container(
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  'CHỌN THẺ',
                  style: TextStyle(
                    color: GameConstants.pixelInk,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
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
              if (!isBossPhase) {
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
                  final ratio = maxHp > 0
                      ? (bossHp / maxHp).clamp(0.0, 1.0)
                      : 0.0;
                  return Container(
                    key: const Key('hud_boss_hp_bar'),
                    constraints: const BoxConstraints(
                      maxWidth: GameConstants.hudBossBarMaxWidth,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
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
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: GameConstants.hudPixelBoxDecoration(
            color: GameConstants.hudSurfaceColor,
            borderColor: _stage.themeColor,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Màn ${_stage.stageCode}${widget.runMode == RunMode.standard ? '' : '\n${widget.runMode.title}'}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GameConstants.hudTextStyle(
                  fontSize: GameConstants.hudStageFontSize,
                  color: GameConstants.hudTextPrimaryColor,
                  fontWeight: FontWeight.w900,
                  tabularNumbers: true,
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
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListenableBuilder(
              listenable: ControlSettingsService.instance,
              builder: (context, _) {
                final settings = ControlSettingsService.instance;
                return Tooltip(
                  message: settings.autoAimEnabled
                      ? 'Tự ngắm: giữ Bắn để khóa mục tiêu gần nhất'
                      : 'Ngắm tay: kéo nút Bắn theo hướng muốn bắn',
                  child: SizedBox(
                    width: 54,
                    height: 48,
                    child: OutlinedButton(
                      key: const Key('auto_aim_button'),
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.zero,
                        foregroundColor: settings.autoAimEnabled
                            ? GameConstants.pixelCyan
                            : GameConstants.pixelGold,
                        backgroundColor: GameConstants.pixelInk,
                      ),
                      onPressed: () async {
                        _game.clearPlayerInput();
                        final saved = await settings.setAutoAim(
                          !settings.autoAimEnabled,
                        );
                        if (!saved && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Chưa lưu được chế độ ngắm.'),
                            ),
                          );
                        }
                      },
                      child: Text(
                        settings.autoAimEnabled ? 'AUTO' : 'TAY',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(width: 6),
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
                    saved.connectionState != ConnectionState.done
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
            ValueListenableBuilder<List<RunUpgrade>>(
              valueListenable: _game.runUpgradesNotifier,
              builder: (context, upgrades, _) => upgrades.isEmpty
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        'Thẻ: ${upgrades.map((u) => u.title).join(' • ')}${_game.player?.comboSummary.isNotEmpty == true ? '\nCombo: ${_game.player!.comboSummary}' : ''}',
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
                      onPressed: _returnToLobby,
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
              Row(
                children: [
                  Expanded(
                    child: TextButton.icon(
                      key: const Key('pause_help_button'),
                      style: TextButton.styleFrom(
                        foregroundColor: GameConstants.pixelCyan,
                      ),
                      onPressed: () => _openGameDialog(help: true),
                      icon: const Icon(Icons.help_outline_rounded),
                      label: const Text('Xem hướng dẫn chơi'),
                    ),
                  ),
                  Expanded(
                    child: TextButton.icon(
                      key: const Key('pause_settings_button'),
                      onPressed: _openGameDialog,
                      style: TextButton.styleFrom(
                        foregroundColor: GameConstants.pixelCyan,
                      ),
                      icon: const Icon(Icons.settings_rounded),
                      label: const Text('Cài đặt'),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

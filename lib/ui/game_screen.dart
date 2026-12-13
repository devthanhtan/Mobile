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
      enableBossDialogue: true,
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
        _game.addPauseReason('manual');
      } else {
        _game.removePauseReason('manual');
      }
    });
  }

  Future<void> _openGameDialog() async {
    if (_dialogOpen || _game.isChoosingDecision) return;
    _dialogOpen = true;
    _game.addPauseReason('settings');
    SettingsAction? action;
    try {
      await _game.bankCoins();
      if (!mounted) return;
      action = await AudioSettingsDialog.show(
        context,
        showReturnToLobby: true,
        beforeNavigation: _persistForNavigation,
      );
      _dialogOpen = false;
      if (mounted && action == SettingsAction.lobby) {
        await _returnToLobby(confirm: false);
      }
    } finally {
      _dialogOpen = false;
      if (mounted) {
        _game.removePauseReason('settings');
      }
    }
  }

  Future<bool> _persistForNavigation() async {
    final banked = await _game.bankCoins();
    if (!banked) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Chưa lưu được xu. Hãy thử lại trước khi rời.'),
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
    _game.addPauseReason('return_lobby');
    bool leaving = false;
    try {
      if (confirm &&
          !_game.isVictory &&
          !_game.isGameOver &&
          !await confirmGameNavigation(
            context,
            destination: 'lobby',
            title: 'Về sảnh chờ?',
            message: 'Thoát trận sẽ coi như bỏ cuộc. Bạn có muốn về sảnh chờ không?',
            confirmLabel: 'Về sảnh',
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
        _game.removePauseReason('return_lobby');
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

            // 2b. Bộ đếm FPS / Frame time (chỉ hiển thị trong chế độ Test Buff)
            if (_game.isSandbox)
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
            ValueListenableBuilder<bool>(
              valueListenable: _game.showBossDialogueNotifier,
              builder: (context, show, _) => !show
                  ? const SizedBox.shrink()
                  : _BossDialogueOverlay(
                      playerClass: widget.selectedClass,
                      stage: _stage,
                      onFinished: _game.dismissBossDialogue,
                    ),
            ),
          ],
        ),
      ),
    );
  }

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
      manualAim: false,
      onShootingChanged: (active) => _game.setShooting(active),
      onAimChanged: (_) {},
    ),
    TouchControl.skill => ValueListenableBuilder<bool>(
      valueListenable: _game.classSkillAvailableNotifier,
      builder: (context, available, _) => CooldownButton(
        key: const Key('class_skill_button'),
        size: side,
        onActivate: _game.triggerClassSkill,
        enabled: available,
        accentColor: widget.selectedClass.themeColor,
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
  };

  Widget _buildUpgradeOverlay(List<RunUpgrade> choices) {
    final step =
        (_game.runUpgradesNotifier.value.length + 1).clamp(
          1,
          HuitDeadlineGame.maxRunUpgrades,
        );
    return ColoredBox(
      key: const Key('run_upgrade_overlay'),
      color: Colors.black.withValues(alpha: 0.45),
      child: Align(
        alignment: const Alignment(0, -0.36),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 560),
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: GameConstants.hudPixelBoxDecoration(
              color: GameConstants.pixelInk.withValues(alpha: 0.94),
              borderColor: GameConstants.pixelGold,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.auto_awesome_rounded,
                      color: GameConstants.pixelGold,
                      size: 16,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'CHỌN BUFF ($step/${HuitDeadlineGame.maxRunUpgrades})',
                      style: const TextStyle(
                        color: GameConstants.pixelGold,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                LayoutBuilder(
                  builder: (context, c) => GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: c.maxWidth >= 380 ? 3 : 1,
                    mainAxisExtent: 174,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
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
  }

  Widget _upgradeCard(RunUpgrade upgrade) {
    final isSkill = upgrade.isSkill;
    final accent = isSkill ? GameConstants.pixelCyan : GameConstants.pixelGold;
    final combo = _game.player?.comboPreview(upgrade) ?? '';
    return Material(
      color: const Color(0xFF1E263B),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: BorderSide(color: accent, width: 1.8),
      ),
      child: InkWell(
        key: ValueKey('upgrade_${upgrade.name}'),
        onTap: () => _game.chooseRunUpgrade(upgrade),
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(
                        color: accent.withValues(alpha: 0.7),
                        width: 1,
                      ),
                    ),
                    child: Text(
                      upgrade.category.label,
                      style: TextStyle(
                        color: accent,
                        fontSize: 8.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                  Icon(upgrade.icon, color: accent, size: 18),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                upgrade.title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 12,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 4),
              Expanded(
                child: Center(
                  child: Text(
                    upgrade.description,
                    textAlign: TextAlign.center,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 10.5,
                      height: 1.2,
                    ),
                  ),
                ),
              ),
              if (combo.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    combo,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: GameConstants.pixelEmerald,
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              Container(
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  'CHỌN',
                  style: TextStyle(
                    color: GameConstants.pixelInk,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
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
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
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
              const SizedBox(height: 3),
              // Hàng 3: Tiến độ chọn thẻ Buff tiếp theo
              ListenableBuilder(
                key: const Key('hud_next_buff_progress'),
                listenable: Listenable.merge([
                  _game.killCountNotifier,
                  _game.runUpgradesNotifier,
                ]),
                builder: (context, _) {
                  final pickedCount =
                      _game.runUpgradesNotifier.value.length;
                  if (_game.isSandbox) {
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.science_rounded,
                          color: GameConstants.pixelEmerald,
                          size: 11,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          'TEST BUFF: $pickedCount/${RunUpgrade.values.length}',
                          style: GameConstants.hudTextStyle(
                            fontSize: 9.5,
                            color: GameConstants.pixelEmerald,
                            fontWeight: FontWeight.w800,
                            tabularNumbers: true,
                          ),
                        ),
                      ],
                    );
                  }
                  final maxUpgrades = HuitDeadlineGame.maxRunUpgrades;
                  if (pickedCount >= maxUpgrades) {
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.auto_awesome_rounded,
                          color: GameConstants.pixelEmerald,
                          size: 11,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          'BUFF TỐI ĐA ($maxUpgrades/$maxUpgrades)',
                          style: GameConstants.hudTextStyle(
                            fontSize: 9.5,
                            color: GameConstants.pixelEmerald,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    );
                  }
                  final kills = _game.killCountNotifier.value;
                  final step = HuitDeadlineGame.upgradeKillTarget;
                  final prevTarget = pickedCount * step;
                  final nextTarget = (pickedCount + 1) * step;
                  final ratio = ((kills - prevTarget) / step).clamp(0.0, 1.0);
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.auto_awesome_rounded,
                        color: GameConstants.pixelGold,
                        size: 11,
                      ),
                      const SizedBox(width: 4),
                      Container(
                        width: 68,
                        height: 6,
                        decoration: BoxDecoration(
                          color: GameConstants.hudTrackBgColor,
                          borderRadius: BorderRadius.circular(2),
                          border: Border.all(
                            color: GameConstants.cardBorderColor,
                            width: 0.8,
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(1.5),
                          child: LinearProgressIndicator(
                            value: ratio,
                            backgroundColor: Colors.transparent,
                            valueColor: const AlwaysStoppedAnimation(
                              GameConstants.pixelGold,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'BUFF $kills/$nextTarget',
                        style: GameConstants.hudTextStyle(
                          fontSize: 9.5,
                          color: GameConstants.pixelGold,
                          fontWeight: FontWeight.w800,
                          tabularNumbers: true,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ],
      ),
    ),
        _buildActiveItemBuffsRow(),
      ],
    );
  }

  /// Hàng icon hiển thị các buff vật phẩm nhặt được ngay dưới thanh trạng thái nhân vật
  Widget _buildActiveItemBuffsRow() {
    return ListenableBuilder(
      listenable: Listenable.merge([
        _game.shieldCountNotifier,
        _game.coffeeBuffRemainingNotifier,
      ]),
      builder: (context, _) {
        final shields = _game.shieldCountNotifier.value;
        final coffee = _game.coffeeBuffRemainingNotifier.value;
        if (shields <= 0 && coffee <= 0.01) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (shields > 0)
                _buildItemBuffBadge(
                  key: const Key('hud_item_buff_shield'),
                  assetPath: 'assets/images/${GameConstants.itemShieldPath}',
                  label: 'KHIÊN x$shields',
                  color: GameConstants.pixelCyan,
                  progress: (shields / 2.0).clamp(0.0, 1.0),
                ),
              if (shields > 0 && coffee > 0.01) const SizedBox(width: 6),
              if (coffee > 0.01)
                _buildItemBuffBadge(
                  key: const Key('hud_item_buff_coffee'),
                  assetPath: 'assets/images/${GameConstants.itemCoffeePath}',
                  label: '${coffee.toStringAsFixed(1)}s',
                  color: GameConstants.hudGoldColor,
                  progress: (coffee / 6.0).clamp(0.0, 1.0),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildItemBuffBadge({
    required Key key,
    required String assetPath,
    required String label,
    required Color color,
    required double progress,
  }) {
    return Container(
      key: key,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: GameConstants.hudPixelBoxDecoration(
        color: GameConstants.hudSurfaceColor.withValues(alpha: 0.92),
        borderColor: color,
        borderWidth: 1.4,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                assetPath,
                width: 15,
                height: 15,
                filterQuality: FilterQuality.none,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: GameConstants.hudTextStyle(
                  fontSize: 9.5,
                  color: color,
                  fontWeight: FontWeight.w800,
                  tabularNumbers: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          SizedBox(
            width: 56,
            height: 3.5,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(1.5),
              child: LinearProgressIndicator(
                value: progress,
                backgroundColor: GameConstants.hudTrackBgColor,
                valueColor: AlwaysStoppedAnimation(color),
              ),
            ),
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

  Future<void> _openSandboxBuffPanel() async {
    if (!widget.runMode.name.contains('sandbox') || _dialogOpen) return;
    _dialogOpen = true;
    _game.addPauseReason('sandbox_panel');
    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => Dialog(
          backgroundColor: GameConstants.pixelInk,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 12,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(
              color: GameConstants.pixelEmerald,
              width: 2,
            ),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620, maxHeight: 330),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: ValueListenableBuilder<List<RunUpgrade>>(
                valueListenable: _game.runUpgradesNotifier,
                builder: (context, activeUpgrades, _) {
                  final skillCards = RunUpgrade.values
                      .where((u) => u.isSkill)
                      .toList();
                  final statCards = RunUpgrade.values
                      .where((u) => !u.isSkill)
                      .toList();
                  Widget buildChip(RunUpgrade u) {
                    final on = activeUpgrades.contains(u);
                    final accent = u.isSkill
                        ? GameConstants.pixelCyan
                        : GameConstants.pixelGold;
                    return InkWell(
                      key: ValueKey('sandbox_toggle_${u.name}'),
                      onTap: () => _game.toggleSandboxUpgrade(u),
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: on
                              ? accent.withValues(alpha: 0.22)
                              : const Color(0xFF1B2336),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: on ? accent : GameConstants.cardBorderColor,
                            width: on ? 2 : 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              u.icon,
                              size: 14,
                              color: on ? accent : Colors.white54,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              u.title,
                              style: TextStyle(
                                color: on ? Colors.white : Colors.white60,
                                fontSize: 11,
                                fontWeight: on
                                    ? FontWeight.w900
                                    : FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.science_rounded,
                            color: GameConstants.pixelEmerald,
                            size: 18,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'PHÒNG TEST BUFF (${activeUpgrades.length}/${RunUpgrade.values.length})',
                              style: const TextStyle(
                                color: GameConstants.pixelEmerald,
                                fontWeight: FontWeight.w900,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          IconButton(
                            key: const Key('sandbox_panel_close'),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: () => Navigator.of(dialogContext).pop(),
                            icon: const Icon(
                              Icons.close_rounded,
                              color: Colors.white70,
                              size: 20,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          FilledButton(
                            key: const Key('sandbox_enable_all'),
                            style: FilledButton.styleFrom(
                              backgroundColor: GameConstants.pixelEmerald,
                              foregroundColor: GameConstants.pixelInk,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              minimumSize: const Size(0, 30),
                            ),
                            onPressed: () => _game.setAllSandboxUpgrades(true),
                            child: const Text(
                              'Bật hết',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          OutlinedButton(
                            key: const Key('sandbox_disable_all'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white70,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              minimumSize: const Size(0, 30),
                            ),
                            onPressed: () => _game.setAllSandboxUpgrades(false),
                            child: const Text(
                              'Tắt hết',
                              style: TextStyle(fontSize: 11),
                            ),
                          ),
                          OutlinedButton(
                            key: const Key('sandbox_refill'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: GameConstants.pixelCyan,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              minimumSize: const Size(0, 30),
                            ),
                            onPressed: _game.refillSandboxVitals,
                            child: const Text(
                              'Hồi đầy HP/CX',
                              style: TextStyle(fontSize: 11),
                            ),
                          ),
                          FilledButton(
                            key: const Key('sandbox_spawn_boss'),
                            style: FilledButton.styleFrom(
                              backgroundColor: GameConstants.hudDangerColor,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              minimumSize: const Size(0, 30),
                            ),
                            onPressed: () {
                              _game.spawnBossNowForSandbox();
                              Navigator.of(dialogContext).pop();
                            },
                            child: const Text(
                              'Gọi Boss ngay',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'KỸ NĂNG PHỤ TRỢ DIỆT QUÁI',
                                style: TextStyle(
                                  color: GameConstants.pixelCyan,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [for (final u in skillCards) buildChip(u)],
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                'CHỈ SỐ CƯỜNG HÓA NHÂN VẬT',
                                style: TextStyle(
                                  color: GameConstants.pixelGold,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [for (final u in statCards) buildChip(u)],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      );
    } finally {
      _dialogOpen = false;
      if (mounted) {
        _game.removePauseReason('sandbox_panel');
      }
    }
  }

  Widget _buildRightControlsHud() {
    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.runMode == RunMode.sandbox) ...[
          SizedBox(
            height: GameConstants.hudMinTouchTarget,
            child: FilledButton.icon(
              key: const Key('sandbox_buff_button'),
              onPressed: _openSandboxBuffPanel,
              style: FilledButton.styleFrom(
                backgroundColor: GameConstants.pixelEmerald,
                foregroundColor: GameConstants.pixelInk,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(
                    GameConstants.hudCornerRadius,
                  ),
                ),
              ),
              icon: const Icon(Icons.science_rounded, size: 18),
              label: const Text(
                'TEST BUFF',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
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
          key: const Key('game_pause_button'),
          icon: Icons.pause_rounded,
          iconSize: 24,
          onTap: _togglePause,
        ),
      ],
    );
    return controls;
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
            if (isWin) ...[
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      decoration: GameConstants.hudPixelBoxDecoration(
                        color: GameConstants.pixelPanelDark,
                        borderColor: GameConstants.accentColor,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.local_fire_department_rounded,
                            color: GameConstants.accentColor,
                            size: 20,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${_game.killCount}',
                            style: GameConstants.hudTextStyle(
                              fontSize: 18,
                              color: GameConstants.pixelWhite,
                              fontWeight: FontWeight.w900,
                              tabularNumbers: true,
                            ),
                          ),
                          const Text(
                            'QUÁI ĐÃ HẠ',
                            style: TextStyle(
                              color: Colors.white60,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      decoration: GameConstants.hudPixelBoxDecoration(
                        color: GameConstants.pixelPanelDark,
                        borderColor: GameConstants.hudGoldColor,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.monetization_on_rounded,
                            color: GameConstants.hudGoldColor,
                            size: 20,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${_game.coinCount}',
                            style: GameConstants.hudTextStyle(
                              fontSize: 18,
                              color: GameConstants.hudGoldColor,
                              fontWeight: FontWeight.w900,
                              tabularNumbers: true,
                            ),
                          ),
                          const Text(
                            'XU ĐÃ NHẶT',
                            style: TextStyle(
                              color: Colors.white60,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (!_game.isSandbox && _game.trainingPointsCount > 0) ...[
                const SizedBox(height: 8),
                Text(
                  '+${_game.trainingPointsCount} Điểm Rèn Luyện',
                  style: GameConstants.hudTextStyle(
                    fontSize: 12,
                    color: GameConstants.pixelEmerald,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
              const SizedBox(height: 12),
            ] else ...[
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
              const SizedBox(height: 14),
            ],
            if (isWin || isLose)
              if (_game.isSandbox)
                const Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: Text(
                    'Chế độ Test Buff • Không lưu xu, ĐRL hay thành tựu',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: GameConstants.pixelCyan,
                      fontSize: 12,
                    ),
                  ),
                )
              else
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
            if (!isWin)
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
            if (isWin)
              SizedBox(
                width: double.infinity,
                height: GameConstants.hudModalButtonHeight,
                child: ElevatedButton(
                  onPressed: () => _returnToLobby(confirm: false),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: GameConstants.hudGoldColor,
                    foregroundColor: GameConstants.pixelInk,
                    elevation: 0,
                    side: const BorderSide(
                      color: GameConstants.pixelWhite,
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
                      color: GameConstants.pixelInk,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              )
            else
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
              TextButton.icon(
                key: const Key('pause_settings_button'),
                onPressed: _openGameDialog,
                style: TextButton.styleFrom(
                  foregroundColor: GameConstants.pixelCyan,
                ),
                icon: const Icon(Icons.settings_rounded),
                label: const Text('Cài đặt'),
              ),
          ],
        ),
      ),
    );
  }
}

/// Khung hội thoại RPG ngắn phía dưới màn hình khi Boss xuất hiện.
class _BossDialogueOverlay extends StatefulWidget {
  final PlayerClassInfo playerClass;
  final StageInfo stage;
  final VoidCallback onFinished;

  const _BossDialogueOverlay({
    required this.playerClass,
    required this.stage,
    required this.onFinished,
  });

  @override
  State<_BossDialogueOverlay> createState() => _BossDialogueOverlayState();
}

class _BossDialogueOverlayState extends State<_BossDialogueOverlay>
    with SingleTickerProviderStateMixin {
  int _index = 0;
  int _visibleChars = 0;
  Timer? _typingTimer;
  late final AnimationController _arrowController;

  List<BossDialogueLine> get _lines =>
      widget.stage.dialoguesFor(widget.playerClass.type);
  BossDialogueLine get _current => _lines[_index];
  bool get _isLineComplete => _visibleChars >= _current.text.length;

  @override
  void initState() {
    super.initState();
    _arrowController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..repeat(reverse: true);
    _startTyping();
  }

  void _startTyping() {
    _typingTimer?.cancel();
    _visibleChars = 0;
    _typingTimer = Timer.periodic(const Duration(milliseconds: 22), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_visibleChars < _current.text.length) {
        setState(() {
          _visibleChars += 2;
          if (_visibleChars > _current.text.length) {
            _visibleChars = _current.text.length;
          }
        });
      } else {
        timer.cancel();
      }
    });
  }

  void _advance() {
    if (!_isLineComplete) {
      _typingTimer?.cancel();
      setState(() => _visibleChars = _current.text.length);
      return;
    }
    if (_index + 1 < _lines.length) {
      setState(() => _index++);
      _startTyping();
    } else {
      _typingTimer?.cancel();
      widget.onFinished();
    }
  }

  @override
  void dispose() {
    _typingTimer?.cancel();
    _arrowController.dispose();
    super.dispose();
  }

  Widget _buildCharacterPortrait({
    required String assetPath,
    required bool isActive,
    required Color accentColor,
    required double size,
  }) {
    final image = Image.asset(
      assetPath,
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.none,
    );

    return AnimatedSlide(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      offset: isActive ? const Offset(0, -0.04) : const Offset(0, 0.03),
      child: AnimatedScale(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        scale: isActive ? 1.07 : 0.92,
        alignment: Alignment.bottomCenter,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 220),
          opacity: isActive ? 1.0 : 0.42,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (isActive)
                Container(
                  width: size * 0.84,
                  height: size * 0.84,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        accentColor.withValues(alpha: 0.34),
                        accentColor.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ColorFiltered(
                colorFilter: isActive
                    ? const ColorFilter.mode(
                        Colors.transparent,
                        BlendMode.dst,
                      )
                    : ColorFilter.mode(
                        Colors.black.withValues(alpha: 0.48),
                        BlendMode.srcATop,
                      ),
                child: image,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_lines.isEmpty) return const SizedBox.shrink();
    final line = _current;
    final isBoss = line.isBoss;
    final speakerName = isBoss
        ? widget.stage.bossName
        : widget.playerClass.name;
    final accent = isBoss
        ? GameConstants.hudDangerColor
        : widget.playerClass.themeColor;
    final shownText = line.text.substring(
      0,
      _visibleChars.clamp(0, line.text.length),
    );
    final isLastLine = _index + 1 >= _lines.length;

    return GestureDetector(
      key: const Key('boss_dialogue_overlay'),
      behavior: HitTestBehavior.opaque,
      onTap: _advance,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final screenH = constraints.maxHeight;
          final portraitSize = (screenH * 0.44).clamp(112.0, 184.0);
          final boxBottom = 10.0;
          final boxMinHeight = (screenH * 0.28).clamp(98.0, 126.0);
          final sideInset = (portraitSize * 0.68).clamp(84.0, 134.0);

          return Stack(
            fit: StackFit.expand,
            children: [
              // Lớp phủ mờ nhẹ phía dưới để giữ cảnh Boss rõ nét ở phía trên
              IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.0, 0.48, 1.0],
                      colors: [
                        Colors.black.withValues(alpha: 0.14),
                        Colors.black.withValues(alpha: 0.24),
                        Colors.black.withValues(alpha: 0.72),
                      ],
                    ),
                  ),
                ),
              ),

              // Hộp thoại phong cách Visual Novel (nằm ngang dưới đáy)
              Positioned(
                left: 16,
                right: 16,
                bottom: boxBottom,
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: 840,
                      minHeight: boxMinHeight,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0xDE0C1A33),
                              Color(0xF2071021),
                            ],
                          ),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.16),
                            width: 1.0,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.55),
                              blurRadius: 18,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Viền sáng trên cùng theo màu nhân vật đang nói
                            Container(
                              height: 2.2,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    accent.withValues(alpha: 0.25),
                                    accent.withValues(alpha: 0.95),
                                    accent.withValues(alpha: 0.25),
                                  ],
                                ),
                              ),
                            ),
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                sideInset,
                                10,
                                sideInset,
                                12,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Hàng tiêu đề: Tên nhân vật đang nói + nút Bỏ qua gọn gàng
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          speakerName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: GameConstants.hudTextStyle(
                                            fontSize: 16.5,
                                            color: accent,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: 0.6,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      InkWell(
                                        key: const Key('boss_dialogue_skip'),
                                        borderRadius: BorderRadius.circular(14),
                                        onTap: () {
                                          _typingTimer?.cancel();
                                          widget.onFinished();
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.white.withValues(
                                              alpha: 0.08,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                            border: Border.all(
                                              color: Colors.white.withValues(
                                                alpha: 0.25,
                                              ),
                                            ),
                                          ),
                                          child: const Text(
                                            'Bỏ qua ⏭',
                                            style: TextStyle(
                                              color: Colors.white70,
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  // Đường kẻ mảnh phát sáng phân tách tên và lời thoại
                                  Container(
                                    height: 1.4,
                                    width: double.infinity,
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [
                                          accent.withValues(alpha: 0.9),
                                          Colors.white.withValues(alpha: 0.35),
                                          Colors.transparent,
                                        ],
                                        stops: const [0.0, 0.55, 1.0],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  // Lời thoại rõ nét + mũi tên tiếp tục ở góc dưới phải
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Expanded(
                                        child: ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            minHeight: 50,
                                          ),
                                          child: Text(
                                            shownText,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 16.5,
                                              height: 1.38,
                                              fontWeight: FontWeight.w500,
                                              shadows: [
                                                Shadow(
                                                  color: Colors.black87,
                                                  blurRadius: 4,
                                                  offset: Offset(0, 1),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      AnimatedBuilder(
                                        animation: _arrowController,
                                        builder: (context, child) {
                                          final dy = _isLineComplete
                                              ? _arrowController.value * 4.5
                                              : 0.0;
                                          return Transform.translate(
                                            offset: Offset(0, dy),
                                            child: child,
                                          );
                                        },
                                        child: Opacity(
                                          opacity: _isLineComplete ? 1.0 : 0.3,
                                          child: Icon(
                                            isLastLine
                                                ? Icons
                                                      .keyboard_double_arrow_down_rounded
                                                : Icons
                                                      .keyboard_arrow_down_rounded,
                                            color: accent,
                                            size: 24,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // Nhân vật chính (Sinh viên) đứng bên trái, nổi lên trên hộp thoại
              Positioned(
                left: 12,
                bottom: boxBottom + 6,
                child: IgnorePointer(
                  child: _buildCharacterPortrait(
                    assetPath: widget.playerClass.spriteAssetPath,
                    isActive: !isBoss,
                    accentColor: widget.playerClass.themeColor,
                    size: portraitSize,
                  ),
                ),
              ),

              // Nhân vật phụ / Boss đứng bên phải, nổi lên trên hộp thoại
              Positioned(
                right: 12,
                bottom: boxBottom + 6,
                child: IgnorePointer(
                  child: _buildCharacterPortrait(
                    assetPath: widget.stage.bossAssetPath,
                    isActive: isBoss,
                    accentColor: GameConstants.hudDangerColor,
                    size: portraitSize,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

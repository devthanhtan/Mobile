import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../components/arena_mechanics.dart';
import '../models/run_features.dart';
import '../models/weapon_config.dart';
import '../services/adventure_service.dart';
import 'huit_game.dart';

/// Trạng thái phụ của lượt chơi; notifier chỉ đổi theo lựa chọn hoặc mỗi giây.
class RunSession {
  final HuitDeadlineGame game;
  RunSession(this.game);
  AdventureService get service => AdventureService.instance;
  final eventOffer = ValueNotifier<RunEvent?>(null);
  final status = ValueNotifier<String>('');
  final notice = ValueNotifier<String>('');
  final evolutions = ValueNotifier<List<WeaponEvolution>>(const []);
  final Set<WeaponEvolution> _found = {};
  double seconds = 0, eventLeft = 0, volunteerTime = 0;
  RunEvent? activeEvent, previousEvent;
  int eventStartKills = 0;
  double eventHpLost = 0;
  int eventIndex = 0, _displaySecond = -1;
  double _saveClock = 0, _noticeLeft = 0;
  bool _resumeEvent = false,
      _uiBeforeEvent = false,
      restoring = false,
      ended = false;
  bool hadBossFight = false, bossLostHp = false;
  Future<void> restoration = Future.value();
  bool _disposed = false;
  double get outgoingDamage => 1;
  double get movementScale => activeEvent == RunEvent.cram ? .92 : 1;
  double get incomingDamage =>
      (game.runMode == RunMode.resit ? 1.12 : 1) *
      (activeEvent == RunEvent.deadline ? 1.15 : 1);
  double get spawnScale =>
      (game.runMode == RunMode.resit ? 1.25 : 1) *
      (activeEvent == null
          ? 1
          : activeEvent == RunEvent.deadline
          ? 1.65
          : 1.4);
  double get enemySpeedScale =>
      (game.runMode == RunMode.resit ? 1.12 : 1) *
      (activeEvent != null ? 1.1 : 1);
  double get rangedIntervalScale => activeEvent == RunEvent.cram ? .65 : 1;
  int get eventKills => (game.killCount - eventStartKills).clamp(0, 99999);
  void recordHpLoss(double amount) {
    if (activeEvent == RunEvent.cram) eventHpLost += amount;
  }

  void say(String value) {
    notice.value = value;
    _noticeLeft = 4;
  }

  void onUpgradeChanged() {
    final p = game.player;
    if (p == null) return;
    final newly = <WeaponEvolution>[];
    for (final e in WeaponEvolution.values) {
      if (e.weapon != p.classInfo.primaryWeapon.kind &&
          e.weapon != p.classInfo.secondaryWeapon.kind) {
        continue;
      }
      if (p.hasUpgrade(e.first) && p.hasUpgrade(e.second) && _found.add(e)) {
        newly.add(e);
        if (!restoring) unawaited(service.discover(e));
      }
    }
    if (newly.isNotEmpty) {
      evolutions.value = List.unmodifiable(_found);
      p.refreshEvolutionLook();
      if (!restoring) {
        say('TIẾN HÓA • ${newly.map((e) => e.title).join(' • ')}');
      }
    }
    if (!restoring && !game.isChoosingUpgrade) unawaited(saveCheckpoint());
  }

  bool evolved(WeaponKind kind) {
    for (final e in _found) {
      if (e.weapon == kind) return true;
    }
    return false;
  }

  Future<void> initialize() async {
    await service.init();
    service.beginRun(game.runId);
    if (game.resumeCheckpoint == null && service.checkpoint != null) {
      await service.discardCheckpoint();
    }
  }

  void onPlayerReady() {
    final cp = game.resumeCheckpoint;
    if (cp != null && !game.hasRestoredCheckpoint) {
      restoration = _resume(cp);
    } else {
      onUpgradeChanged();
      say(game.arena.hint);
      unawaited(saveCheckpoint());
    }
  }

  Future<void> _resume(RunCheckpoint cp) async {
    final wasPaused = game.paused, wasUiPaused = game.isPausedByUi;
    restoring = true;
    game.clearPlayerInput();
    game.isPausedByUi = true;
    game.pauseEngine();
    try {
      await game.restoreCheckpoint(cp);
      if (_disposed) return;
      seconds = cp.number('seconds');
      eventIndex = cp.number('eventIndex').toInt().clamp(0, 2);
      activeEvent = RunEvent.values
          .where((e) => e.name == cp.data['event'])
          .firstOrNull;
      eventLeft = cp.number('eventLeft');
      volunteerTime = cp.number('volunteerTime');
      bossLostHp = cp.data['bossLostHp'] == true;
      hadBossFight = cp.data['hadBossFight'] == true;
      restoreEventState(cp.data);
    } finally {
      if (!_disposed) {
        restoring = false;
        game.isPausedByUi = wasUiPaused;
        if (!wasPaused) game.resumeEngine();
      }
    }
    if (_disposed) return;
    onUpgradeChanged();
    game.offerRestoredUpgrade(cp);
    final pending = RunEvent.values
        .where((e) => e.name == cp.data['offer'])
        .firstOrNull;
    if (pending != null && !game.isChoosingUpgrade) _offer(pending);
    say(game.arena.hint);
    unawaited(saveCheckpoint());
  }

  void restoreEventState(Map<String, dynamic> data) {
    eventStartKills = data.number('eventStartKills').toInt();
    eventHpLost = data.number('eventHpLost');
    previousEvent = RunEvent.values
        .where((e) => e.name == data['previousEvent'])
        .firstOrNull;
  }

  void update(double dt) {
    seconds += dt;
    _noticeLeft -= dt;
    if (_noticeLeft <= 0 && notice.value.isNotEmpty) notice.value = '';
    if (activeEvent != null) {
      eventLeft = math.max(0, eventLeft - dt);
      if (activeEvent == RunEvent.volunteer) {
        final p = game.player!;
        final dx = p.position.x - ArenaMechanics.volunteerCenter.dx,
            dy = p.position.y - ArenaMechanics.volunteerCenter.dy;
        volunteerTime =
            (volunteerTime + (dx * dx + dy * dy <= 90 * 90 ? dt : -dt * .5))
                .clamp(0, 12);
      }
      final healthFailed =
          activeEvent == RunEvent.cram &&
          eventHpLost > game.player!.maxHp * .25;
      final completed = switch (activeEvent!) {
        RunEvent.deadline => eventLeft <= 0 && eventKills >= 14,
        RunEvent.cram => eventLeft <= 0 && eventKills >= 10 && !healthFailed,
        RunEvent.volunteer => volunteerTime >= 12,
      };
      if (completed) {
        final reward = activeEvent!.reward;
        activeEvent = null;
        eventLeft = 0;
        game.addCoinsAndScore(coins: reward, scoreBonus: reward * 5);
        say('Hoàn thành thử thách • +$reward xu');
        status.value = '';
        unawaited(saveCheckpoint());
      } else if (eventLeft <= 0 || healthFailed) {
        activeEvent = null;
        status.value = '';
        say('Chưa hoàn thành thử thách • không nhận thưởng');
        unawaited(saveCheckpoint());
      } else {
        final second = eventLeft.ceil();
        if (second != _displaySecond) {
          _displaySecond = second;
          final objective = switch (activeEvent!) {
            RunEvent.deadline => 'Hạ quái: $eventKills/14',
            RunEvent.cram =>
              'Hạ quái: $eventKills/10 • HP mất: ${eventHpLost.ceil()}/${(game.player!.maxHp * .25).floor()}',
            RunEvent.volunteer => 'Giữ vòng: ${volunteerTime.floor()}/12s',
          };
          status.value = '${activeEvent!.title} • ${second}s • $objective';
        }
      }
    }
    if (!game.isBossPhase &&
        game.survivalDurationSeconds >= 60 &&
        activeEvent == null &&
        eventOffer.value == null &&
        eventIndex < 2 &&
        game.survivalDurationSeconds - game.elapsedSurvivalSeconds >= 26 &&
        game.elapsedSurvivalSeconds >= (eventIndex == 0 ? 30 : 75)) {
      final options = RunEvent.values.where((e) => e != previousEvent).toList();
      final pick =
          (game.selectedStage.id.hashCode.abs() +
              DateTime.now().millisecond +
              eventIndex) %
          options.length;
      _offer(options[pick]);
    }
    _saveClock += dt;
    if (_saveClock >= 15) {
      _saveClock = 0;
      unawaited(saveCheckpoint());
    }
  }

  void _offer(RunEvent event) {
    if (game.isChoosingUpgrade || game.isBossPhase || ended) return;
    _resumeEvent = !game.paused;
    _uiBeforeEvent = game.isPausedByUi;
    game.clearPlayerInput();
    game.isPausedByUi = true;
    game.pauseEngine();
    eventOffer.value = event;
  }

  bool chooseEvent(bool accept) {
    final offered = eventOffer.value;
    if (offered == null || ended) return false;
    eventIndex++;
    previousEvent = offered;
    eventOffer.value = null;
    if (accept) {
      activeEvent = offered;
      eventLeft = offered.duration;
      volunteerTime = 0;
      eventStartKills = game.killCount;
      eventHpLost = 0;
      _displaySecond = -1;
    } else {
      say('Đã bỏ qua sự kiện');
    }
    game.isPausedByUi = _uiBeforeEvent;
    game.clearPlayerInput();
    if (_resumeEvent) game.resumeEngine();
    unawaited(saveCheckpoint());
    return true;
  }

  void beginBoss() {
    hadBossFight = true;
    bossLostHp = false;
    if (activeEvent != null) {
      activeEvent = null;
      status.value = '';
      say('Sự kiện kết thúc • chuẩn bị gặp boss');
    }
    unawaited(saveCheckpoint());
  }

  void reset() {
    seconds = 0;
    eventLeft = 0;
    volunteerTime = 0;
    eventIndex = 0;
    _saveClock = 0;
    _displaySecond = -1;
    activeEvent = null;
    previousEvent = null;
    eventStartKills = 0;
    eventHpLost = 0;
    hadBossFight = false;
    bossLostHp = false;
    ended = false;
    eventOffer.value = null;
    status.value = '';
    notice.value = '';
    _found.clear();
    evolutions.value = const [];
    service.beginRun(game.runId);
  }

  RunCheckpoint capture() {
    final p = game.player!;
    return RunCheckpoint({
      'version': 2,
      'runId': game.runId,
      'hero': game.selectedClass.type.name,
      'stage': game.selectedStage.id,
      'mode': game.runMode.name,
      'duration': game.survivalDurationSeconds,
      'elapsed': game.elapsedSurvivalSeconds,
      'seconds': seconds,
      'hp': p.currentHp,
      'mana': p.currentBrainpower,
      'x': p.position.x,
      'y': p.position.y,
      'shield': p.shieldCount,
      'temporary': p.temporaryState(),
      'combat': game.captureCombatState(),
      'weapon': p.activeWeaponIndex,
      'dashCd': p.dashCooldownRemaining,
      'skillCd': p.classSkillCooldownRemaining,
      'coins': game.coinCount,
      'score': game.score,
      'training': game.trainingPointsCount,
      'kills': game.killCount,
      'loadout': game.loadout.toJson(),
      'upgrades': game.runUpgradesNotifier.value.map((u) => u.name).toList(),
      'upgradeOffer': game.upgradeChoicesNotifier.value
          .map((u) => u.name)
          .toList(),
      'phase': game.isAwaitingReturnPortal
          ? (game.bossBackpackOpened ? 'portal' : 'backpack')
          : (game.isBossPhase ? 'boss' : 'survival'),
      'rewardX': game.bossRewardPosition?.x ?? 640,
      'rewardY': game.bossRewardPosition?.y ?? 640,
      'items': [
        for (final i in game.checkpointItems)
          if (!i.isCollected) i.checkpoint(),
      ],
      'event': activeEvent?.name,
      'eventLeft': eventLeft,
      'volunteerTime': volunteerTime,
      'eventIndex': eventIndex,
      'eventStartKills': eventStartKills,
      'eventHpLost': eventHpLost,
      'previousEvent': previousEvent?.name,
      'offer': eventOffer.value?.name,
      'hadBossFight': hadBossFight,
      'bossLostHp': bossLostHp,
    });
  }

  Future<bool> saveCheckpoint() {
    final p = game.player;
    if (ended ||
        p == null ||
        !p.isMounted ||
        game.isGameOver ||
        game.isVictory ||
        restoring) {
      return Future.value(false);
    }
    return service.saveCheckpoint(capture());
  }

  Future<bool> finish(bool won) {
    ended = true;
    eventOffer.value = null;
    activeEvent = null;
    status.value = '';
    return service.finish(
      runId: game.runId,
      hero: game.selectedClass.type,
      stage: game.selectedStage.id,
      mode: game.runMode,
      won: won,
      flawless: hadBossFight && !bossLostHp,
      score: game.score,
      seconds: seconds,
    );
  }

  void dispose() {
    _disposed = true;
    ended = true;
    eventOffer.dispose();
    status.dispose();
    notice.dispose();
    evolutions.dispose();
  }
}

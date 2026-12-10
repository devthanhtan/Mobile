import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flame/components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:huit_deadline/components/arena_mechanics.dart';
import 'package:huit_deadline/components/enemy_component.dart';
import 'package:huit_deadline/components/item_component.dart';
import 'package:huit_deadline/components/boss_reward_components.dart';
import 'package:huit_deadline/models/player_class.dart';
import 'package:huit_deadline/models/progression.dart';
import 'package:huit_deadline/models/run_features.dart';
import 'package:huit_deadline/models/stage_info.dart';
import 'package:huit_deadline/models/weapon_config.dart';
import 'package:huit_deadline/services/adventure_service.dart';
import 'package:huit_deadline/services/control_settings_service.dart';
import 'package:huit_deadline/services/progression_service.dart';
import 'package:huit_deadline/services/sound_effect_pool.dart';
import 'package:huit_deadline/services/stage_progress_service.dart';
import 'package:huit_deadline/ui/widgets/adventure_dialog.dart';
import 'package:huit_deadline/ui/widgets/stage_map_dialog.dart';

import 'combat_features_test.dart' show mountCombat, ready;

RunCheckpoint checkpoint({String id = 'run-a', String phase = 'survival'}) =>
    RunCheckpoint({
      'version': 1,
      'runId': id,
      'hero': 'it',
      'stage': 'exam_hall',
      'mode': 'standard',
      'duration': 120,
      'elapsed': 25,
      'seconds': 25,
      'hp': 63,
      'mana': 21,
      'x': 640,
      'y': 640,
      'weapon': 1,
      'dashCd': 3,
      'skillCd': 7,
      'shield': 1,
      'coins': 12,
      'score': 450,
      'kills': 12,
      'training': 1,
      'loadout': const MatchLoadout(penLevel: 2, armorLevel: 1).toJson(),
      'upgrades': ['splitShot', 'ricochet'],
      'phase': phase,
      'items': [
        {'type': 'coin', 'x': 700, 'y': 700},
      ],
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    AdventureService.useForTesting(AdventureService());
    ProgressionService.useForTesting(ProgressionService());
    ControlSettingsService.useForTesting(ControlSettingsService());
    await Future.wait([
      AdventureService.instance.init(),
      ProgressionService.instance.init(),
      ControlSettingsService.instance.init(),
    ]);
    await StageProgressService.instance.resetProgressForTest();
  });

  test('Checkpoint and loadout survive JSON; invalid data is rejected', () {
    final cp = checkpoint();
    final parsed = RunCheckpoint.parse(jsonDecode(jsonEncode(cp.data)))!;
    expect(parsed.hero, 'it');
    expect(parsed.number('mana'), 21);
    expect(MatchLoadout.fromJson(parsed.data['loadout']).armorLevel, 1);
    expect(RunCheckpoint.parse({...cp.data, 'hero': 'missing'}), isNull);
    expect(RunCheckpoint.parse({...cp.data, 'hp': 0}), isNull);
    expect(
      RunCheckpoint.parse({...cp.data, 'elapsed': double.infinity}),
      isNull,
    );
    expect(
      RunCheckpoint.parse({
        ...cp.data,
        'loadout': {'buffs': 'bad'},
      }),
      isNull,
    );
  });

  test(
    'Finished runs cannot resurrect checkpoints; records and awards persist',
    () async {
      final s = AdventureService.instance;
      s.beginRun('run-a');
      expect(await s.saveCheckpoint(checkpoint()), isTrue);
      Future<bool> finish(
        String id,
        PlayerClassType hero,
        int score,
        double time,
      ) => s.finish(
        runId: id,
        hero: hero,
        stage: 'exam_hall',
        mode: RunMode.resit,
        won: true,
        flawless: true,
        score: score,
        seconds: time,
      );
      await finish('run-a', PlayerClassType.it, 300, 110);
      expect(s.checkpoint, isNull);
      expect(await s.saveCheckpoint(checkpoint()), isFalse);
      await finish('run-a', PlayerClassType.food, 999, 1);
      expect(s.best(RunMode.resit, 'exam_hall')!['score'], 300);
      await finish('run-b', PlayerClassType.food, 200, 100);
      await finish('run-c', PlayerClassType.eco, 400, 120);
      expect(s.unlocked(Achievement.threeClasses), isTrue);
      expect(s.unlocked(Achievement.flawless), isTrue);
      expect(s.best(RunMode.resit, 'exam_hall'), {
        'score': 400,
        'seconds': 100,
      });
      await s.equipHonor(true);
      final reload = AdventureService();
      await reload.init();
      expect(reload.honorEquipped, isTrue);
      expect(reload.unlocked(Achievement.firstWin), isTrue);
    },
  );

  test(
    'Discovery awards only unique evolutions; old run writes are ignored',
    () async {
      final s = AdventureService.instance;
      await s.equipHonor(true);
      expect(s.honorEquipped, isFalse);
      for (final e in [
        WeaponEvolution.ink,
        WeaponEvolution.ink,
        WeaponEvolution.frost,
        WeaponEvolution.turbo,
      ]) {
        await s.discover(e);
      }
      expect(s.discoveries.length, 3);
      expect(s.unlocked(Achievement.inventor), isTrue);
      s.beginRun('new');
      expect(await s.saveCheckpoint(checkpoint()), isFalse);
      expect(await s.saveCheckpoint(checkpoint(id: 'new')), isTrue);
      await s.discardCheckpoint();
      expect(s.checkpoint, isNull);
    },
  );

  test('Furniture blocks swept rays and slides actors along its edge', () {
    final arena = ArenaMechanics('exam_hall');
    expect(arena.blocksShot(390, 350, 390, 520), isTrue);
    expect(arena.clipRay(390, 350, 0, 1, 500), closeTo(55, .001));
    expect(arena.blocksShot(640, 350, 640, 950), isFalse);
    final actor = PositionComponent(position: Vector2(320, 420));
    arena.resolve(actor, 300, 420, 16);
    expect(actor.position.x, 300);
    actor.position.setValues(390, 430);
    arena.resolve(actor, 390, 430, 16);
    expect(arena.isBlocked(actor.x, actor.y, 16), isFalse);
    expect(ArenaMechanics('library').obstacles.length, 4);
    expect(ArenaMechanics('canteen').slipperyAt(400, 420), isTrue);
    expect(ArenaMechanics('canteen').slipperyAt(640, 640), isFalse);
  });

  test(
    'Weapon sounds are short PCM clips with finite duration and headroom',
    () {
      for (final name in ['laser', 'usb', 'boba', 'melee']) {
        final bytes = File('assets/audio/sfx_$name.wav').readAsBytesSync();
        final data = ByteData.sublistView(bytes);
        final seconds = SoundEffectPool.wavDuration(data).inMicroseconds / 1e6;
        expect(seconds, inInclusiveRange(.08, .2));
        var peak = 0;
        for (var i = 44; i + 1 < bytes.length; i += 2) {
          final value = data.getInt16(i, Endian.little).abs();
          if (value > peak) peak = value;
        }
        expect(peak, inInclusiveRange(100, 20000));
      }
    },
  );

  testWidgets(
    'Resume restores build, slot, cooldowns, resources and uncollected loot',
    (tester) async {
      final g = await mountCombat(tester, checkpoint: checkpoint());
      final p = g.player!;
      expect(g.runId, 'run-a');
      expect(p.currentHp, 63);
      expect(p.currentBrainpower, closeTo(21, .2));
      expect(p.activeWeaponIndex, 1);
      expect(p.dashCooldownRemaining, closeTo(3, .04));
      expect(p.classSkillCooldownRemaining, closeTo(7, .04));
      expect(g.coinCount, 12);
      expect(g.killCount, 12);
      expect(g.loadout.penLevel, 2);
      expect(g.session.evolved(WeaponKind.pen), isTrue);
      expect(g.items.where((i) => i.type == DropItemType.coin).length, 1);
      await tester.runAsync(() async {
        await g.bankCoins();
        await g.bankCoins();
      });
      expect(ProgressionService.instance.coins, 12);
      expect(ProgressionService.instance.trainingPoints, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final phase in ['backpack', 'portal']) {
    testWidgets(
      'Resume $phase reconstructs rewards without a second boss payout',
      (tester) async {
        final g = await mountCombat(
          tester,
          checkpoint: checkpoint(phase: phase),
        );
        expect(g.isAwaitingReturnPortal, isTrue);
        expect(g.boss, isNull);
        expect(g.coinCount, 12);
        expect(
          g.world.children.whereType<BossBackpackComponent>().length,
          phase == 'backpack' ? 1 : 0,
        );
        expect(
          g.world.children.whereType<ReturnPortalComponent>().length,
          phase == 'portal' ? 1 : 0,
        );
        if (phase == 'backpack') {
          await tester.runAsync(() async {
            g.onBossBackpackOpened(Vector2(640, 640));
            await g.ready();
          });
          await ready(tester, g);
          final count = g.items.length;
          await tester.runAsync(() async {
            g.onBossBackpackOpened(Vector2(640, 640));
            await g.ready();
          });
          await ready(tester, g);
          expect(g.items.length, count);
        }
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'Portal under the player waits for leaving and reentry after looting',
    (tester) async {
      final g = await mountCombat(tester);
      final p = g.player!;
      p.position.setValues(640, 568);
      g.onBossDefeated(Vector2(640, 640));
      await ready(tester, g);
      g.world.children.whereType<BossBackpackComponent>().single.update(0);
      await ready(tester, g);
      final portal = g.world.children.whereType<ReturnPortalComponent>().single;
      expect(p.position.distanceTo(portal.position), lessThan(58));
      portal.update(0);
      expect(g.isVictory, isFalse);

      final coinsBefore = g.coinCount;
      final trainingBefore = g.trainingPointsCount;
      final drops = List<ItemComponent>.of(g.items);
      final coinDrops = drops.where((i) => i.type == DropItemType.coin).length;
      final trainingDrops = drops
          .where((i) => i.type == DropItemType.trainingPoint)
          .length;
      expect(coinDrops, greaterThanOrEqualTo(7));
      expect(trainingDrops, greaterThanOrEqualTo(1));
      for (final item in drops) {
        p.position.setFrom(item.position);
        item.update(0);
      }
      expect(g.coinCount, greaterThan(coinsBefore));
      expect(g.trainingPointsCount, trainingBefore + trainingDrops);
      expect(g.isVictory, isFalse);

      p.position.setValues(portal.x, portal.y + 100);
      portal.update(0);
      expect(g.isVictory, isFalse);
      p.position.setFrom(portal.position);
      portal.update(0);
      expect(g.isVictory, isTrue);
      await tester.runAsync(() => g.banking);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Boss checkpoint preserves damaged HP during the current fight', (
    tester,
  ) async {
    final g = await mountCombat(tester, boss: true);
    g.player!.currentHp = 1;
    g.session.seconds = 20;
    await tester.runAsync(() => g.session.saveCheckpoint());
    expect(AdventureService.instance.checkpoint!.number('hp'), 1);
    expect(AdventureService.instance.checkpoint!.data['phase'], 'boss');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Random event pauses input, accepts once and rewards once', (
    tester,
  ) async {
    final g = await mountCombat(tester);
    g.elapsedSurvivalSeconds = 31;
    g.resumeEngine();
    g.session.update(.01);
    final offered = g.session.eventOffer.value!;
    expect(g.paused, isTrue);
    expect(g.isChoosingDecision, isTrue);
    expect(g.triggerDash(), isFalse);
    expect(g.session.chooseEvent(true), isTrue);
    expect(g.session.chooseEvent(true), isFalse);
    expect(g.paused, isFalse);
    g.pauseEngine();
    final coins = g.coinCount;
    g.player!.position.setValues(640, 490);
    if (offered != RunEvent.volunteer) {
      g.killCount += offered == RunEvent.deadline ? 14 : 10;
    }
    g.session.update(offered == RunEvent.volunteer ? 12 : offered.duration);
    expect(g.coinCount, coins + offered.reward);
    g.session.update(1);
    expect(g.coinCount, coins + offered.reward);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Declining an event restores a pre-existing pause and grants nothing',
    (tester) async {
      final g = await mountCombat(tester);
      g.elapsedSurvivalSeconds = 31;
      g.session.update(.01);
      final coins = g.coinCount;
      expect(g.session.chooseEvent(false), isTrue);
      expect(g.paused, isTrue);
      expect(g.session.activeEvent, isNull);
      expect(g.session.eventIndex, 1);
      expect(g.coinCount, coins);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Active volunteer event survives resume and fails without a penalty',
    (tester) async {
      final cp = RunCheckpoint({
        ...checkpoint().data,
        'event': 'volunteer',
        'eventLeft': 4,
        'volunteerTime': 2,
        'eventIndex': 1,
      });
      final g = await mountCombat(tester, checkpoint: cp);
      expect(g.session.volunteerTime, 2);
      g.session.update(4);
      expect(g.session.activeEvent, isNull);
      expect(g.coinCount, 12);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Pen evolution requires both cards and pooled bullets reset their traits',
    (tester) async {
      final g = await mountCombat(tester);
      final p = g.player!;
      p.applyRunUpgrade(RunUpgrade.splitShot);
      expect(p.evolved(WeaponKind.pen), isFalse);
      p.applyRunUpgrade(RunUpgrade.ricochet);
      expect(p.evolved(WeaponKind.pen), isTrue);
      p.applyRunUpgrade(RunUpgrade.orbit);
      p.applyRunUpgrade(RunUpgrade.brainpower);
      expect(p.evolved(WeaponKind.boba), isFalse);
      expect(g.session.evolutions.value, [WeaponEvolution.ink]);
      p.activeWeapon.strategy.executeFire(
        player: p,
        game: g,
        config: p.activeWeapon,
        aimDir: Vector2(1, 0),
      );
      await ready(tester, g);
      final b = g.activeBullets.firstWhere((b) => b.remainingPierces == 1);
      b.reset(
        x: 640,
        y: 640,
        dirX: 1,
        dirY: 0,
        damage: 1,
        speed: 10,
        color: Colors.white,
        maxDistance: 20,
        isEnemyBullet: true,
      );
      expect(b.remainingPierces, 0);
      expect(b.slowOnHit, isFalse);
      expect(b.seekOnBounce, isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Frost boba slows without removing the reduced healing limit', (
    tester,
  ) async {
    final g = await mountCombat(tester, hero: PlayerClassType.food);
    final p = g.player!;
    p.applyRunUpgrade(RunUpgrade.orbit);
    p.applyRunUpgrade(RunUpgrade.brainpower);
    expect(p.evolved(WeaponKind.boba), isTrue);
    final config = p.activeWeapon;
    config.strategy.executeFire(
      player: p,
      game: g,
      config: config,
      aimDir: Vector2(1, 0),
    );
    await ready(tester, g);
    final b = g.activeBullets.firstWhere((b) => !b.isEnemyBullet);
    expect(b.slowOnHit, isTrue);
    expect(b.healOnHit, 1.5);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Vortex USB gains one seeking bounce and retains attenuation', (
    tester,
  ) async {
    final g = await mountCombat(tester, hero: PlayerClassType.eco);
    final p = g.player!;
    p.applyRunUpgrade(RunUpgrade.ricochet);
    p.applyRunUpgrade(RunUpgrade.agility);
    final weapon = p.activeWeapon;
    weapon.strategy.executeFire(
      player: p,
      game: g,
      config: weapon,
      aimDir: Vector2(1, 0),
    );
    await ready(tester, g);
    final b = g.activeBullets.firstWhere((b) => !b.isEnemyBullet);
    expect(b.seekOnBounce, isTrue);
    expect(b.remainingBounces, weapon.bounce + 2);
    final target = EnemyComponent(
      position: Vector2(750, 640),
      type: NormalEnemyType.quiz,
      difficultyScale: 20,
    );
    await tester.runAsync(() async {
      await g.world.add(target);
      await g.ready();
    });
    final before = b.damage;
    b.position.setValues(710, 640);
    b.direction.setValues(1, 0);
    b.update(.1);
    expect(b.damage, closeTo(before * .7, .001));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Laptop evolution charges earlier, and textbook trades damage for reach',
    (tester) async {
      final g = await mountCombat(tester);
      final p = g.player!;
      p.applyRunUpgrade(RunUpgrade.focus);
      p.applyRunUpgrade(RunUpgrade.brainpower);
      await tester.runAsync(() => p.switchWeapon());
      final laptop = p.activeWeapon;
      expect(p.evolved(WeaponKind.laptop), isTrue);
      final fired = laptop.strategy.updateAndTryFire(
        player: p,
        game: g,
        config: laptop,
        aimDir: Vector2(1, 0),
        isShooting: true,
        canFireNow: true,
        dt: laptop.chargeDuration * .71,
      );
      expect(fired, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());

      final eco = await mountCombat(tester, hero: PlayerClassType.eco);
      final student = eco.player!;
      student.applyRunUpgrade(RunUpgrade.orbit);
      student.applyRunUpgrade(RunUpgrade.vitality);
      await tester.runAsync(() => student.switchWeapon());
      expect(student.evolved(WeaponKind.textbook), isTrue);
      final book = student.activeWeapon;
      final target = EnemyComponent(
        position: student.position + Vector2(100, 0),
        type: NormalEnemyType.quiz,
        difficultyScale: 20,
      );
      await tester.runAsync(() async {
        await eco.world.add(target);
        await eco.ready();
      });
      final hp = target.hp;
      book.strategy.executeFire(
        player: student,
        game: eco,
        config: book,
        aimDir: Vector2(1, 0),
      );
      expect(
        target.hp,
        closeTo(hp - book.damage * student.damageMultiplier * .9, .001),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Event UI fits a small phone and confirms Back without losing the offer',
    (tester) async {
      final g = await mountCombat(tester, hud: true);
      tester.view.physicalSize = const Size(640, 360);
      g.elapsedSurvivalSeconds = 31;
      g.session.update(.01);
      await tester.pump();
      expect(find.text(g.session.eventOffer.value!.title), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('confirm_lobby')), findsOneWidget);
      await tester.tap(find.byKey(const Key('cancel_navigation')));
      await tester.pumpAndSettle();
      expect(g.session.eventOffer.value, isNotNull);
      expect(tester.takeException(), isNull);
      g.session.chooseEvent(false);
      await tester.pump();
      expect(g.session.eventOffer.value, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Ground actors respect cover; flying actors cross it; lab warns before damage',
    (tester) async {
      final g = await mountCombat(tester);
      final p = g.player!;
      p.position.setValues(390, 500);
      final ground = EnemyComponent(
        position: Vector2(390, 360),
        type: NormalEnemyType.deadline,
      );
      final flying = EnemyComponent(
        position: Vector2(390, 360),
        type: NormalEnemyType.email,
      );
      await tester.runAsync(() async {
        await g.world.addAll([ground, flying]);
        await g.ready();
      });
      for (var i = 0; i < 30; i++) {
        ground.update(.02);
        flying.update(.02);
      }
      expect(g.arena.isBlocked(ground.x, ground.y, 16), isFalse);
      expect(flying.y, greaterThan(ground.y));
      await tester.pumpWidget(const SizedBox.shrink());
      final lab = await mountCombat(
        tester,
        stage: StageInfo.availableStages.firstWhere((s) => s.id == 'lab'),
      );
      lab.player!.position.setValues(500, 477);
      final hp = lab.player!.currentHp;
      lab.arena.clock = 3.8;
      lab.arena.update(.5);
      expect(lab.player!.currentHp, hp);
      lab.arena.update(.6);
      expect(lab.player!.currentHp, hp - 8);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final mode in [RunMode.resit, RunMode.lightPack]) {
    testWidgets('${mode.name} has separate rules without shop cards', (
      tester,
    ) async {
      await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({
          ProgressionService.storageKey: jsonEncode({
            'coins': 100,
            'levels': {'pen': 3},
            'equipped': ['pen'],
            'buffs': ['focus'],
          }),
        });
        ProgressionService.useForTesting(ProgressionService());
        await ProgressionService.instance.init();
      });
      final g = await mountCombat(tester, mode: mode);
      if (mode == RunMode.lightPack) {
        expect(g.loadout.penLevel, 0);
        expect(g.loadout.buffs, isEmpty);
        expect(g.loadout.trainingPerks, isEmpty);
      } else {
        expect(g.survivalDurationSeconds, 90);
        expect(g.session.enemySpeedScale, greaterThan(1));
        expect(g.session.spawnScale, greaterThan(1));
      }
      expect(g.loadout.buffs, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('Profile requires all four wins and has no resume button', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: AdventureDialog())),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('resume_checkpoint_button')), findsNothing);
    await tester.tap(find.byKey(const Key('adventure_tab_2')));
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('challenge_resit')))
          .onPressed,
      isNull,
    );
    await tester.runAsync(
      () => StageProgressService.instance.markStageCompleted(
        StageInfo.availableStages.last,
      ),
    );
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('challenge_resit')))
          .onPressed,
      isNull,
    );
    await tester.runAsync(() async {
      for (final stage in StageInfo.availableStages.take(3)) {
        await StageProgressService.instance.markStageCompleted(stage);
      }
    });
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('challenge_resit')))
          .onPressed,
      isNotNull,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('Map selection displays the actual duration for each mode', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(854, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final mode in RunMode.values) {
      await tester.pumpWidget(
        MaterialApp(
          home: StageMapDialog(
            key: ValueKey(mode),
            selectedClass: PlayerClassInfo.availableClasses.first,
            initialStage: StageInfo.defaultStage,
            mode: mode,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          'Sinh tồn ${mode == RunMode.resit ? '01:30' : '02:00'}',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

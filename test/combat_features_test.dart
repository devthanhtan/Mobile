import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:huit_deadline/components/combat_field_layer.dart';
import 'package:huit_deadline/components/enemy_component.dart';
import 'package:huit_deadline/constants.dart';
import 'package:huit_deadline/game/huit_game.dart';
import 'package:huit_deadline/models/player_class.dart';
import 'package:huit_deadline/models/stage_info.dart';
import 'package:huit_deadline/models/run_features.dart';
import 'package:huit_deadline/models/weapon_config.dart';
import 'package:huit_deadline/services/progression_service.dart';
import 'package:huit_deadline/services/control_settings_service.dart';
import 'package:huit_deadline/services/adventure_service.dart';
import 'package:huit_deadline/ui/game_screen.dart';
import 'package:huit_deadline/ui/widgets/game_controls.dart';

Future<HuitDeadlineGame> mountCombat(
  WidgetTester tester, {
  PlayerClassType hero = PlayerClassType.it,
  StageInfo? stage,
  bool boss = false,
  bool hud = false,
  RunMode mode = RunMode.standard,
  RunCheckpoint? checkpoint,
}) async {
  tester.view.physicalSize = const Size(854, 400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  HuitDeadlineGame game;
  final selected = PlayerClassInfo.getByType(hero);
  if (hud) {
    await tester.pumpWidget(
      MaterialApp(
        home: GameScreen(
          selectedClass: selected,
          selectedStage: stage,
          runMode: mode,
          resumeCheckpoint: checkpoint,
        ),
      ),
    );
    game =
        tester
                .widget<GameWidget>(
                  find.byWidgetPredicate((w) => w is GameWidget),
                )
                .game
            as HuitDeadlineGame;
  } else {
    game = HuitDeadlineGame(
      selectedClass: selected,
      selectedStage: stage,
      runMode: mode,
      resumeCheckpoint: checkpoint,
      survivalDurationSeconds:
          checkpoint?.number('duration') ??
          (boss
              ? 0
              : mode == RunMode.resit
              ? 90
              : GameConstants.survivalDurationSeconds),
    );
    await tester.pumpWidget(MaterialApp(home: GameWidget(game: game)));
  }
  for (var i = 0; i < 240; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 8)),
    );
    await tester.pump(const Duration(milliseconds: 16));
    if (game.player?.isMounted == true &&
        (!boss || game.boss?.isMounted == true)) {
      break;
    }
  }
  expect(game.player?.isMounted, isTrue);
  await tester.runAsync(() => game.ready());
  for(var attempt=0;attempt<80&&game.session.restoring;attempt++){
    await tester.runAsync(()=>game.ready());
    await tester.pump(const Duration(milliseconds:1));
  }
  expect(game.session.restoring,isFalse);
  game.pauseEngine();
  if (boss) {
    expect(game.boss?.isMounted, isTrue);
    game.boss!.update(0.8);
  }
  return game;
}

Future<void> ready(WidgetTester tester, HuitDeadlineGame game) =>
    tester.runAsync(() => game.ready());

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    ProgressionService.useForTesting(ProgressionService());
    await ProgressionService.instance.init();
    ControlSettingsService.useForTesting(ControlSettingsService());
    await ControlSettingsService.instance.init();
    AdventureService.useForTesting(AdventureService());
    await AdventureService.instance.init();
  });

  testWidgets(
    'Combo shots split, bounce, deal bounded damage and reuse shared weapon data',
    (tester) async {
      final g = await mountCombat(tester);
      final p = g.player!;
      p.applyRunUpgrade(RunUpgrade.focus);
      p.applyRunUpgrade(RunUpgrade.splitShot);
      p.applyRunUpgrade(RunUpgrade.ricochet);
      expect(p.hasRapidNotes, isTrue);
      expect(p.hasInkStorm, isTrue);
      expect(p.comboSummary, contains('Mưa mực'));
      final weapon = p.activeWeapon;
      weapon.strategy.executeFire(
        player: p,
        game: g,
        config: weapon,
        aimDir: Vector2(1, 0),
      );
      await ready(tester, g);
      final bullets = g.activeBullets.where((b) => !b.isEnemyBullet).toList();
      expect(bullets.length, 3);
      expect(bullets.every((b) => b.remainingBounces == 1), isTrue);
      expect(bullets[1].damage, closeTo(bullets[0].damage * 0.25, 0.001));
      expect(bullets[1].direction.y * bullets[2].direction.y, lessThan(0));
      expect(weapon.bounce, 0);
      expect(p.applyRunUpgrade(RunUpgrade.focus), isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Burst kills queue every earned card and preserve the four-card limit',
    (tester) async {
      final g = await mountCombat(tester);
      for (var i = 0; i < 65; i++) {
        g.onEnemyKilledAt(900, 900, 1);
      }
      for (final target in [20, 40, 60]) {
        expect(g.currentUpgradeTarget, target);
        expect(g.isChoosingUpgrade, isTrue);
        expect(
          g.chooseRunUpgrade(g.upgradeChoicesNotifier.value.first),
          isTrue,
        );
        g.update(1 / 60);
      }
      expect(g.isChoosingUpgrade, isFalse);
      expect(g.runUpgradesNotifier.value.length, 3);
      while (g.killCount < 80) {
        g.onEnemyKilledAt(900, 900, 1);
      }
      expect(g.currentUpgradeTarget, 80);
      g.chooseRunUpgrade(g.upgradeChoicesNotifier.value.first);
      for (var i = 0; i < 100; i++) {
        g.onEnemyKilledAt(900, 900, 1);
      }
      expect(g.isChoosingUpgrade, isFalse);
      expect(g.runUpgradesNotifier.value.toSet().length, 4);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Defeating a boss clears pending hazards before collecting its backpack',
    (tester) async {
      final g = await mountCombat(tester, boss: true);
      g.boss!.update(1.7);
      expect(g.combatFields.warningCount, 3);
      g.boss!.takeDamage(100000);
      expect(g.combatFields.activeCount, 0);
      final hp = g.player!.currentHp;
      g.combatFields.update(3);
      expect(g.player!.currentHp, hp);
      expect(g.isAwaitingReturnPortal, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Skill control fits beside shooting and movement at small landscape widths',
    (tester) async {
      final g = await mountCombat(tester, hud: true);
      for (final width in [640.0, 854.0]) {
        tester.view.physicalSize = Size(width, 360);
        await tester.pump();
        final skill = tester.getRect(
          find.byKey(const Key('class_skill_button')),
        );
        final shoot = tester.getRect(find.byType(ShootButton));
        final joystick = tester.getRect(find.byType(VirtualJoystick));
        expect(skill.overlaps(shoot), isFalse);
        expect(skill.overlaps(joystick), isFalse);
        expect(skill.right, lessThanOrEqualTo(width));
        expect(skill.bottom, lessThanOrEqualTo(360));
        expect(tester.takeException(), isNull);
      }
      g.pauseEngine();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Study circle hits both sides and restores mana without extra components',
    (tester) async {
      final g = await mountCombat(tester);
      final p = g.player!;
      p.applyRunUpgrade(RunUpgrade.orbit);
      p.applyRunUpgrade(RunUpgrade.brainpower);
      p.currentBrainpower = 10;
      final left = EnemyComponent(
        position: p.position + Vector2(-64, 0),
        type: NormalEnemyType.quiz,
      );
      final right = EnemyComponent(
        position: p.position + Vector2(64, 0),
        type: NormalEnemyType.quiz,
      );
      await tester.runAsync(() async {
        await g.world.addAll([left, right]);
        await g.ready();
      });
      final count = g.world.children.length;
      g.combatFields.update(0.001);
      expect(left.hp, lessThan(left.maxHp));
      expect(right.hp, lessThan(right.maxHp));
      expect(p.currentBrainpower, 11);
      expect(g.world.children.length, count);
      expect(g.combatFields.activeCount, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final hero in PlayerClassType.values) {
    testWidgets('${hero.name}: skill checks mana, cooldown, pause and reset', (
      tester,
    ) async {
      final g = await mountCombat(tester, hero: hero);
      final p = g.player!;
      final skill = p.classInfo.skill;
      expect(g.triggerClassSkill(), isFalse); // Engine paused.
      g.resumeEngine();
      p.currentBrainpower = skill.cost - 1;
      expect(g.triggerClassSkill(), isFalse);
      p.currentBrainpower = skill.cost + 5;
      expect(g.triggerClassSkill(), isTrue);
      expect(p.currentBrainpower, 5);
      expect(g.combatFields.activeCount, 1);
      expect(g.triggerClassSkill(), isFalse);
      expect(p.classSkillCooldownRemaining, skill.cooldown);
      g.isPausedByUi = true;
      g.update(1);
      expect(p.classSkillCooldownRemaining, skill.cooldown);
      g.isPausedByUi = false;
      g.pauseEngine();
      for (var i = 0; i < 200; i++) {
        p.update(0.1);
        g.combatFields.update(0.1);
      }
      expect(p.classSkillCooldownRemaining, 0);
      expect(g.combatFields.activeCount, 0);
      g.resetGame();
      await ready(tester, g);
      expect(g.classSkillCooldownNotifier.value, 0);
      expect(g.combatFields.activeCount, 0);
      expect(g.player!.upgradeCount, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'IT laptop targets an enemy and fires from the shared bullet pool',
    (tester) async {
      final g = await mountCombat(tester);
      final enemy = EnemyComponent(
        position: g.player!.position + Vector2(150, 0),
        type: NormalEnemyType.quiz,
      );
      await tester.runAsync(() async {
        await g.world.add(enemy);
        await g.ready();
      });
      g.resumeEngine();
      expect(g.triggerClassSkill(), isTrue);
      g.pauseEngine();
      g.combatFields.update(0.01);
      await ready(tester, g);
      final bullet = g.activeBullets.where((b) => !b.isEnemyBullet).single;
      expect(bullet.direction.x, closeTo(1, 0.01));
      expect(bullet.position.distanceTo(g.player!.position), greaterThan(45));
      expect(bullet.damage, closeTo(16 * g.player!.damageMultiplier, 0.001));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Food zone heals only inside and damages/slows nearby enemies', (
    tester,
  ) async {
    final g = await mountCombat(tester, hero: PlayerClassType.food);
    final p = g.player!;
    final enemy = EnemyComponent(
      position: p.position + Vector2(60, 0),
      type: NormalEnemyType.quiz,
    );
    await tester.runAsync(() async {
      await g.world.add(enemy);
      await g.ready();
    });
    p.currentHp = 50;
    g.resumeEngine();
    expect(g.triggerClassSkill(), isTrue);
    g.pauseEngine();
    g.combatFields.update(0.01);
    expect(p.currentHp, 52);
    expect(enemy.hp, lessThan(enemy.maxHp));
    expect(enemy.movementSpeed, lessThan(enemy.speed));
    p.position.x += 250;
    g.combatFields.update(0.6);
    expect(p.currentHp, 52);
    enemy.update(1);
    expect(enemy.movementSpeed, enemy.speed);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Eco shield absorbs enemy bullets, counters and expires', (
    tester,
  ) async {
    final g = await mountCombat(tester, hero: PlayerClassType.eco);
    final p = g.player!;
    final enemy = EnemyComponent(
      position: p.position + Vector2(40, 0),
      type: NormalEnemyType.quiz,
    );
    await tester.runAsync(() async {
      await g.world.add(enemy);
      await g.ready();
    });
    g.resumeEngine();
    expect(g.triggerClassSkill(), isTrue);
    g.pauseEngine();
    final bullet = g.spawnBullet(
      x: p.position.x + 35,
      y: p.position.y,
      dirX: -1,
      dirY: 0,
      damage: 20,
      speed: 200,
      color: Colors.red,
      maxDistance: 400,
      isEnemyBullet: true,
    )!;
    await ready(tester, g);
    final hp = p.currentHp;
    g.combatFields.update(0.01);
    expect(bullet.isConsumed, isTrue);
    expect(enemy.hp, lessThan(enemy.maxHp));
    p.takeDamage(50);
    expect(p.currentHp, hp);
    p.update(3.01);
    g.combatFields.update(3.01);
    expect(p.hasClassShield, isFalse);
    p.takeDamage(7);
    expect(p.currentHp, hp - 7);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Boss fields warn before damage, recycle state and reserve a player slot',
    (tester) async {
      final g = await mountCombat(tester, hero: PlayerClassType.food);
      final p = g.player!;
      g.combatFields.blast(p.position.x, p.position.y);
      final hp = p.currentHp;
      g.combatFields.update(0.84);
      expect(p.currentHp, hp);
      expect(g.combatFields.warningCount, 1);
      g.combatFields.update(0.02);
      expect(p.currentHp, hp - 20);
      g.combatFields.update(1);
      p.update(1);
      g.combatFields.blast(p.position.x, p.position.y);
      g.combatFields.update(0.86);
      expect(p.currentHp, hp - 40);
      for (var i = 0; i < 30; i++) {
        g.combatFields.blast(600, 600);
      }
      expect(g.combatFields.activeCount, CombatFieldLayer.capacity - 1);
      g.resumeEngine();
      expect(g.triggerClassSkill(), isTrue);
      g.pauseEngine();
      expect(g.combatFields.activeCount, CombatFieldLayer.capacity);
      final count = g.world.children.length;
      for (var i = 0; i < 60; i++) {
        g.combatFields.update(1 / 60);
      }
      expect(g.world.children.length, count);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Pending projectiles cannot exceed the hard cap in the same frame',
    (tester) async {
      final g = await mountCombat(tester);
      var count = 0;
      for (var i = 0; i < 150; i++) {
        final b = g.spawnBullet(
          x: 500,
          y: 500,
          dirX: 1,
          dirY: 0,
          damage: 1,
          speed: 100,
          color: Colors.white,
          maxDistance: 100,
          isEnemyBullet: false,
        );
        if (b != null) count++;
      }
      expect(count, GameConstants.maxActiveBullets);
      await ready(tester, g);
      expect(g.activeBullets.length, GameConstants.maxActiveBullets);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Lab boss exposes its core after two destructible conduits and rebuilds them later',
    (tester) async {
      final g = await mountCombat(
        tester,
        stage: StageInfo.availableStages[2],
        boss: true,
      );
      final b = g.boss!;
      expect(b.activeConduits, 2);
      final shieldPosition = b.position.clone();
      b.update(1);
      expect(b.position, shieldPosition);
      final hp = b.hp;
      b.takeDamage(100);
      expect(b.hp, hp - 20);
      final first = b.aimTarget.clone();
      expect(b.hitConduitsInCircle(first.x, first.y, 1, 1000), isTrue);
      expect(b.activeConduits, 1);
      expect(g.bossHintNotifier.value, contains('1 trụ'));
      final second = b.aimTarget.clone();
      expect(
        b.hitConduitsAlongSegment(
          second.x,
          second.y,
          second.x,
          second.y,
          1000,
          0,
        ),
        isTrue,
      );
      expect(b.isExposed, isTrue);
      final exposedHp = b.hp;
      b.takeDamage(100);
      expect(b.hp, exposedHp - 125);
      b.update(5.9);
      expect(b.activeConduits, 0);
      b.position.setValues(
        GameConstants.arenaPlayableMargin + b.size.x * 0.42,
        640,
      );
      b.update(0.2);
      expect(b.activeConduits, 2);
      for (var i = 0; i < 2; i++) {
        final target = b.aimTarget.clone();
        expect(target.distanceTo(b.position), greaterThan(120));
        b.hitConduitsInCircle(target.x, target.y, 1, 1000);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final kind in [WeaponKind.pen, WeaponKind.laptop, WeaponKind.textbook]) {
    testWidgets(
      'Lab conduits take real ${kind.name} hits through the weapon system',
      (tester) async {
        final g = await mountCombat(
          tester,
          hero: kind == WeaponKind.textbook
              ? PlayerClassType.food
              : PlayerClassType.it,
          stage: StageInfo.availableStages[2],
          boss: true,
        );
        final p = g.player!, boss = g.boss!;
        final node = boss.aimTarget.clone();
        p.position.setValues(
          node.x - (kind == WeaponKind.textbook ? 35 : 70),
          node.y,
        );
        if (kind != WeaponKind.pen) await p.switchWeapon();
        p.setShooting(true, aimDirection: Vector2(1, 0));
        if (kind == WeaponKind.pen) {
          p.update(0.01);
          await ready(tester, g);
          final shot = g.activeBullets.where((b) => !b.isEnemyBullet).single;
          shot.update(0.1);
        } else {
          final config = p.activeWeapon;
          config.strategy.executeFire(
            player: p,
            game: g,
            config: config,
            aimDir: Vector2(1, 0),
          );
        }
        if (kind == WeaponKind.laptop) {
          expect(boss.activeConduits, 0);
          expect(boss.hp, lessThan(boss.maxHp));
        } else {
          boss.hitConduitsInCircle(node.x, node.y, 1, 60);
          expect(boss.activeConduits, 1);
        }
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  for (final index in [0, 1, 3]) {
    testWidgets('Boss ${index + 1} uses its own warned attack pattern', (
      tester,
    ) async {
      final g = await mountCombat(
        tester,
        stage: StageInfo.availableStages[index],
        boss: true,
      );
      final b = g.boss!;
      b.update(1.7);
      if (index == 0) {
        expect(g.combatFields.warningCount, 3);
        b.update(0.91);
        await ready(tester, g);
        expect(g.activeBullets.where((b) => b.isEnemyBullet).length, 8);
      } else if (index == 1) {
        b.update(0.7);
        b.update(2.8);
        b.update(0.8);
        expect(g.combatFields.warningCount, 1);
        b.update(0.45);
        expect(g.combatFields.warningCount, 2);
      } else {
        final direction = (g.player!.position - b.position).normalized();
        b.update(0.91);
        await ready(tester, g);
        final shots = g.activeBullets.where((b) => b.isEnemyBullet);
        expect(shots.length, inInclusiveRange(13, 20));
        for (final shot in shots) {
          expect(shot.direction.dot(direction), lessThan(0.89));
        }
        b.update(2.8);
        expect(g.combatFields.warningCount, 1);
      }
      expect(g.bossHintNotifier.value, isNotEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('HUD skill button activates the class skill and shows cooldown', (
    tester,
  ) async {
    final g = await mountCombat(tester, hud: true);
    g.resumeEngine();
    await tester.tap(find.byKey(const Key('class_skill_button')));
    await tester.pump();
    expect(g.player!.classSkillCooldownRemaining, greaterThan(13));
    expect(g.combatFields.activeCount, 1);
    expect(find.byKey(const Key('run_build_summary')), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

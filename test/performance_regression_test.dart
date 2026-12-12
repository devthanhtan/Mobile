import 'dart:ui' show FrameTiming;

import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huit_deadline/components/enemy_component.dart';
import 'package:huit_deadline/components/item_component.dart';
import 'package:huit_deadline/components/boss_component.dart';
import 'package:huit_deadline/constants.dart';
import 'package:huit_deadline/game/huit_game.dart';
import 'package:huit_deadline/game/lobby_game.dart';
import 'package:huit_deadline/models/player_class.dart';
import 'package:huit_deadline/models/stage_info.dart';
import 'package:huit_deadline/models/weapon_config.dart';
import 'package:huit_deadline/ui/game_screen.dart';
import 'package:huit_deadline/ui/cutscene_screen.dart';
import 'package:huit_deadline/services/stage_progress_service.dart';
import 'package:huit_deadline/ui/main_menu_screen.dart';
import 'package:huit_deadline/ui/widgets/audio_settings_dialog.dart';
import 'package:huit_deadline/ui/widgets/game_help_dialog.dart';
import 'package:huit_deadline/ui/widgets/game_controls.dart';
import 'package:huit_deadline/utils/fps_monitor.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:huit_deadline/services/progression_service.dart';
import 'package:huit_deadline/services/control_settings_service.dart';
import 'package:huit_deadline/services/adventure_service.dart';

class CountingLobby extends LobbyGame {
  int updates = 0;
  @override
  void update(double dt) {
    updates++;
    super.update(dt);
  }
}

Future<void> waitForGame(WidgetTester tester, FlameGame game) async {
  for (var i = 0; i < 100; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 16));
    if ((game is HuitDeadlineGame && game.player?.isMounted == true) ||
        (game is LobbyGame && game.lobbyPlayer?.isMounted == true)) {
      break;
    }
  }
  expect(game.isMounted, isTrue);
  await tester.runAsync(() => game.ready());
}

Future<HuitDeadlineGame> loadGame(
  WidgetTester tester, {
  bool boss = false,
  PlayerClassInfo? hero,
}) async {
  final game = HuitDeadlineGame(
    selectedClass: hero ?? PlayerClassInfo.getByType(PlayerClassType.it),
    survivalDurationSeconds: boss ? 0 : GameConstants.survivalDurationSeconds,
  );
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: GameWidget(game: game)),
    ),
  );
  await waitForGame(tester, game);
  expect(game.player?.isMounted, isTrue);
  game.pauseEngine();
  return game;
}

void main() {
  group('Frame timing', _frameTimingTests);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    ProgressionService.useForTesting(ProgressionService());
    await ProgressionService.instance.init();
    ControlSettingsService.useForTesting(ControlSettingsService());
    await ControlSettingsService.instance.init();
    AdventureService.useForTesting(AdventureService());
    await AdventureService.instance.init();
  });
  void viewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(854, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  for (final hero in PlayerClassInfo.availableClasses) {
    testWidgets(
      '${hero.type.name}: HUD switches both weapons and animates grip',
      (tester) async {
        viewport(tester);
        await tester.pumpWidget(
          MaterialApp(home: GameScreen(selectedClass: hero)),
        );
        final game =
            tester
                    .widget<GameWidget>(
                      find.byWidgetPredicate((w) => w is GameWidget),
                    )
                    .game
                as HuitDeadlineGame;
        await waitForGame(tester, game);
        game.pauseEngine();
        final player = game.player!;
        final held = player.children.whereType<SpriteComponent>().single;
        final body = player.children
            .whereType<SpriteAnimationComponent>()
            .single;
        final childCount = player.children.length;
        expect(hero.loadout, [hero.primaryWeapon, hero.secondaryWeapon]);
        final primarySprite = held.sprite;
        await tester.tap(find.byType(WeaponSwitchButton));
        await tester.pump();
        expect(player.activeWeapon, same(hero.secondaryWeapon));
        expect(game.activeWeaponIndexNotifier.value, 1);
        expect(held.sprite, isNot(same(primarySprite)));
        expect(
          tester
              .widget<WeaponSwitchButton>(find.byType(WeaponSwitchButton))
              .activeSlotNumber,
          2,
        );

        final restingAngle = held.angle;
        var maxSwing = 0.0;
        player.setShooting(true, aimDirection: Vector2(1, 0));
        for (var i = 0; i < 10; i++) {
          player.update(0.05);
          if ((held.angle - restingAngle).abs() > maxSwing) {
            maxSwing = (held.angle - restingAngle).abs();
          }
        }
        expect(player.currentBrainpower, lessThan(player.maxBrainpower));
        if (hero.secondaryWeapon.kind == WeaponKind.textbook) {
          expect(maxSwing, greaterThan(0.05));
        } else {
          expect(
            (held.position.x - (player.size.x * 0.5 + 14)).abs(),
            greaterThan(0.05),
          );
        }
        player.setShooting(false);
        player.update(0.3);
        await tester.tap(find.byType(WeaponSwitchButton));
        await tester.pump();
        expect(player.activeWeapon, same(hero.primaryWeapon));
        expect(held.sprite, same(primarySprite));
        expect(player.weaponChargeTimer, 0);
        expect(player.children.length, childCount);
        expect(held.angle, closeTo(0, 0.001));
        player.setMoveDirection(Vector2(1, 0));
        player.update(0.04);
        final bobY = body.position.y;
        player.update(0.08);
        expect(body.position.y, isNot(closeTo(bobY, 0.01)));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'A melee swing finishes in its attack direction when aim changes',
    (tester) async {
      viewport(tester);
      final game = await loadGame(
        tester,
        hero: PlayerClassInfo.getByType(PlayerClassType.food),
      );
      final player = game.player!;
      await player.switchWeapon();
      final held = player.children.whereType<SpriteComponent>().single;
      player.setShooting(true, aimDirection: Vector2(1, 0));
      player.update(0.1);
      player.setShooting(true, aimDirection: Vector2(-1, 0));
      player.update(0.05);
      expect(held.scale.y, 1);
      expect(held.position.x, greaterThan(player.size.x * 0.5));
      player.setShooting(false);
      for (var i = 0; i < 20; i++) {
        player.update(1 / 60);
      }
      expect(held.scale.y, -1);
      expect(held.position.x, lessThan(player.size.x * 0.5));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Fast USB throws turn toward a new target even before the old pose ends',
    (tester) async {
      viewport(tester);
      final game = await loadGame(
        tester,
        hero: PlayerClassInfo.getByType(PlayerClassType.eco),
      );
      final player = game.player!;
      final held = player.children.whereType<SpriteComponent>().single;
      player.collectItem(DropItemType.coffee);
      player.setShooting(true, aimDirection: Vector2(1, 0));
      player.update(0.01);
      expect(held.scale.y, 1);
      player.setShooting(true, aimDirection: Vector2(-1, 0));
      player.update(0.21);
      expect(held.scale.y, -1);
      expect(held.position.x, lessThan(player.size.x * 0.5));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Manual aim wins over nearby enemies', (tester) async {
    viewport(tester);
    final game = await loadGame(tester);
    final player = game.player!;
    final enemy = EnemyComponent(
      position: player.position + Vector2(120, 0),
      type: NormalEnemyType.email,
    );
    await tester.runAsync(() async {
      await game.world.add(enemy);
      await game.ready();
    });
    player.setShooting(true, aimDirection: Vector2(-1, 0));
    player.update(1 / 60);
    final held = player.children.whereType<SpriteComponent>().single;
    expect(held.position.x, lessThan(player.size.x * 0.5));
    expect(held.scale.y, -1);
    expect(player.weaponMuzzlePosition.x, lessThan(player.position.x));
    player.setShooting(false);
    player.update(0.2);
    expect(held.position.x, greaterThan(player.size.x * 0.5));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Strafing keeps gun on target while legs move backward and settle',
    (tester) async {
      viewport(tester);
      final game = await loadGame(tester);
      final player = game.player!;
      final body = player.children.whereType<SpriteAnimationComponent>().single;
      final weapon = player.children.whereType<SpriteComponent>().single;
      final hitbox = player.children.whereType<CircleHitbox>().single;
      final originalHitbox = hitbox.position.clone();
      final start = player.position.clone();
      final childCount = player.children.length;
      player.setShooting(true, aimDirection: Vector2(1, 0));
      player.setMoveDirection(Vector2(-1, 0));
      final frames = <int>{};
      for (var i = 0; i < 30; i++) {
        player.update(1 / 60);
        frames.add(body.animationTicker!.currentIndex);
        expect(body.scale.x, greaterThan(0));
        expect(weapon.position.x, greaterThan(player.size.x * 0.5));
      }
      expect(player.position.x, lessThan(start.x));
      expect(frames.length, greaterThan(2));
      expect(hitbox.position, originalHitbox);
      expect(player.children.length, childCount);
      player.setMoveDirection(Vector2.zero());
      player.setShooting(false);
      for (var i = 0; i < 90; i++) {
        player.update(1 / 60);
      }
      expect(body.playing, isTrue);
      expect(body.angle.abs(), lessThan(0.001));
      expect(body.position.y, closeTo(player.size.y * 0.9, 0.01));
      expect(player.children.length, childCount);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Walking pose and travel agree at 30, 60 and 120 updates per second',
    (tester) async {
      viewport(tester);
      final poses = <List<double>>[];
      for (final hz in [30, 60, 120]) {
        final game = await loadGame(tester);
        final player = game.player!;
        final body = player.children
            .whereType<SpriteAnimationComponent>()
            .single;
        final start = player.position.x;
        player.setMoveDirection(Vector2(1, 0));
        for (var i = 0; i < hz; i++) {
          player.update(1 / hz);
        }
        poses.add([
          player.position.x - start,
          body.position.y,
          body.scale.x,
          body.scale.y,
          body.angle,
        ]);
        await tester.pumpWidget(const SizedBox.shrink());
      }
      for (final pose in poses.skip(1)) {
        for (var i = 0; i < pose.length; i++) {
          expect(pose[i], closeTo(poses.first[i], i == 0 ? 0.01 : 0.001));
        }
      }
    },
  );

  testWidgets('Near vertical aiming does not flicker facing or weapon depth', (
    tester,
  ) async {
    viewport(tester);
    final game = await loadGame(tester);
    final player = game.player!;
    final body = player.children.whereType<SpriteAnimationComponent>().single;
    final weapon = player.children.whereType<SpriteComponent>().single;
    player.setShooting(true, aimDirection: Vector2(-0.3, -1));
    player.update(1 / 60);
    expect(weapon.priority, -1);
    for (final x in [-0.05, 0.05, -0.02, 0.02]) {
      player.setShooting(true, aimDirection: Vector2(x, -1));
      player.update(1 / 60);
      expect(body.scale.x, lessThan(0));
      expect(weapon.scale.y, -1);
      expect(weapon.priority, -1);
      expect(player.weaponMuzzlePosition.y, lessThan(player.position.y));
    }
    player.setShooting(true, aimDirection: Vector2(1, -0.2));
    player.update(1 / 60);
    expect(weapon.priority, 1);
    player.setShooting(true, aimDirection: Vector2(1, -0.3));
    player.update(1 / 60);
    expect(weapon.priority, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final hero in PlayerClassInfo.availableClasses) {
    testWidgets(
      '${hero.type.name}: projectiles leave muzzle and still hit hugging enemies',
      (tester) async {
        viewport(tester);
        final game = await loadGame(tester, hero: hero);
        final player = game.player!;
        final enemy = EnemyComponent(
          position: player.position.clone(),
          type: NormalEnemyType.deadline,
        );
        await tester.runAsync(() async {
          await game.world.add(enemy);
          await game.ready();
        });
        final muzzle = player.weaponMuzzlePosition.clone();
        final hp = enemy.hp;
        hero.primaryWeapon.strategy.executeFire(
          player: player,
          game: game,
          config: hero.primaryWeapon,
          aimDir: Vector2(1, 0),
        );
        await tester.runAsync(() => game.ready());
        final bullet = game.activeBullets.where((b) => !b.isEnemyBullet).single;
        expect(bullet.position, muzzle);
        expect(bullet.position.x, greaterThan(player.position.x + 20));
        bullet.update(1 / 60);
        expect(enemy.hp, lessThan(hp));
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'Pooled bullet forgets the previous muzzle launch collision segment',
    (tester) async {
      viewport(tester);
      final game = await loadGame(tester);
      final player = game.player!;
      final enemy = EnemyComponent(
        position: player.position.clone(),
        type: NormalEnemyType.deadline,
      );
      await tester.runAsync(() async {
        await game.world.add(enemy);
        await game.ready();
      });
      final first = game.spawnBullet(
        x: player.position.x + 200,
        y: player.position.y,
        dirX: 1,
        dirY: 0,
        damage: 10,
        speed: 400,
        color: Colors.cyan,
        maxDistance: 400,
        isEnemyBullet: false,
        collisionStartX: player.position.x,
        collisionStartY: player.position.y,
      )!;
      await tester.runAsync(() => game.ready());
      first.consume();
      await tester.runAsync(() => game.ready());
      final next = game.spawnBullet(
        x: player.position.x + 200,
        y: player.position.y,
        dirX: 1,
        dirY: 0,
        damage: 10,
        speed: 400,
        color: Colors.cyan,
        maxDistance: 400,
        isEnemyBullet: false,
      )!;
      expect(next, same(first));
      await tester.runAsync(() => game.ready());
      next.update(1 / 60);
      expect(enemy.hp, enemy.maxHp);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Winged enemies and bosses hover; ground actors stay grounded', (
    tester,
  ) async {
    viewport(tester);
    final game = await loadGame(tester);
    for (final type in NormalEnemyType.values) {
      final enemy = EnemyComponent(position: Vector2(700, 700), type: type);
      await tester.runAsync(() async {
        await game.world.add(enemy);
        await game.ready();
      });
      final body = enemy.children.whereType<SpriteAnimationComponent>().single;
      final y = body.position.y;
      final hitbox = enemy.children.whereType<CircleHitbox>().single;
      final hitboxPosition = hitbox.position.clone();
      enemy.update(0.1);
      expect(enemy.isFlying, type == NormalEnemyType.email);
      if (enemy.isFlying) {
        expect(body.position.y, isNot(closeTo(y, 0.001)));
        expect(
          (body.position.y - enemy.size.y * 0.5).abs(),
          lessThanOrEqualTo(3),
        );
      } else {
        expect(body.position.y, y);
      }
      expect(hitbox.position, hitboxPosition);
    }
    for (final stage in StageInfo.availableStages) {
      final boss = BossComponent(position: Vector2(800, 800), stage: stage);
      await tester.runAsync(() async {
        await game.world.add(boss);
        await game.ready();
      });
      final body = boss.children.whereType<SpriteAnimationComponent>().single;
      final y = body.position.y;
      boss.update(0.1);
      expect(boss.isFlying, stage.id == 'exam_hall' || stage.id == 'library');
      if (boss.isFlying) {
        expect(body.position.y, isNot(closeTo(y, 0.001)));
        expect(
          (body.position.y - boss.size.y * 0.5).abs(),
          lessThanOrEqualTo(5),
        );
      } else {
        expect(body.position.y, y);
      }
    }
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final screenSize in [const Size(640, 360), const Size(854, 400)]) {
    testWidgets(
      'Lobby help/settings freeze and resume at $screenSize without stuck movement',
      (tester) async {
        viewport(tester);
        tester.view.physicalSize = screenSize;
        final lobby = CountingLobby();
        await tester.pumpWidget(
          MaterialApp(home: MainMenuScreen(lobbyGameOverride: lobby)),
        );
        await waitForGame(tester, lobby);
        lobby.setMoveDirection(Vector2(1, 0));
        await tester.tap(find.byKey(const Key('lobby_help_button')));
        await tester.pumpAndSettle();
        expect(find.byType(GameHelpDialog), findsOneWidget);
        expect(lobby.paused, isTrue);
        final updates = lobby.updates;
        await tester.pump(const Duration(seconds: 1));
        expect(lobby.updates, updates);
        // A pointer captured before the modal can still deliver a late drag.
        lobby.setMoveDirection(Vector2(1, 0));
        await tester.tap(find.byKey(const Key('help_close')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(lobby.paused, isFalse);
        final position = lobby.lobbyPlayer!.position.clone();
        await tester.pump(const Duration(milliseconds: 100));
        expect(lobby.lobbyPlayer!.position, position);
        await tester.tap(find.byKey(const Key('lobby_audio_settings_button')));
        await tester.pumpAndSettle();
        expect(find.byType(AudioSettingsDialog), findsOneWidget);
        expect(lobby.paused, isTrue);
        await tester.tap(find.byKey(const Key('close_audio_settings_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(lobby.paused, isFalse);
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('lobby_workshop_button')), findsNothing);
        lobby.lobbyPlayer!.position.setFrom(LobbyGame.shopCounterSpot);
        await tester.pump(const Duration(milliseconds: 100));
        lobby.interactOrStep();
        await tester.pumpAndSettle();
        expect(lobby.paused, isTrue);
        final beforeShop = lobby.updates;
        await tester.pump(const Duration(seconds: 1));
        expect(lobby.updates, beforeShop);
        expect(
          tester
              .widget<IconButton>(find.byKey(const Key('workshop_close')))
              .onPressed,
          isNotNull,
        );
        await tester.tap(find.byKey(const Key('workshop_close')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byKey(const Key('workshop_close')), findsNothing);
        expect(lobby.paused, isFalse);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'Combat HUD help and settings freeze timer then resume only when closed',
    (tester) async {
      viewport(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: GameScreen(
            selectedClass: PlayerClassInfo.getByType(PlayerClassType.it),
          ),
        ),
      );
      final game =
          tester
                  .widget<GameWidget>(
                    find.byWidgetPredicate((widget) => widget is GameWidget),
                  )
                  .game
              as HuitDeadlineGame;
      await waitForGame(tester, game);
      expect(find.byKey(const Key('game_help_button')), findsNothing);
      expect(find.byKey(const Key('game_audio_settings_button')), findsNothing);
      game.setMoveDirection(Vector2(1, 0));
      game.setShooting(true);
      await tester.tap(find.byKey(const Key('game_pause_button')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('pause_settings_button')));
      await tester.pumpAndSettle();
      expect(game.paused, isTrue);
      expect(game.isPausedByUi, isTrue);
      final elapsed = game.elapsedSurvivalSeconds;
      await tester.pump(const Duration(seconds: 1));
      expect(game.elapsedSurvivalSeconds, elapsed);
      game.setMoveDirection(Vector2(1, 0));
      game.setShooting(true);
      await tester.tap(find.byKey(const Key('close_audio_settings_button')));
      await tester.pump();
      await tester.tap(find.text('TIẾP TỤC'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(game.paused, isFalse);
      expect(game.isPausedByUi, isFalse);
      final position = game.player!.position.clone();
      await tester.pump(const Duration(milliseconds: 100));
      expect(game.player!.position, position);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    '20/40/60/80 kills offer distinct cards, freeze play, cap the build at four',
    (tester) async {
      viewport(tester);
      final game = await loadGame(tester);
      final player = game.player!;
      for (var i = 0; i < 19; i++) {
        game.onEnemyKilledAt(900, 900, 20);
      }
      expect(game.upgradeChoicesNotifier.value, isEmpty);
      game.setMoveDirection(Vector2(1, 0));
      game.setShooting(true);
      game.onEnemyKilledAt(900, 900, 20);
      final choices = game.upgradeChoicesNotifier.value;
      expect(choices.length, 3);
      expect(choices.toSet().length, 3);
      expect(choices.every(RunUpgrade.values.contains), isTrue);
      expect(game.paused, isTrue);
      expect(game.isPausedByUi, isTrue);
      final position = player.position.clone();
      final elapsed = game.elapsedSurvivalSeconds;
      final hp = player.currentHp;
      game.setMoveDirection(Vector2(1, 1));
      game.setShooting(true);
      game.switchWeapon();
      expect(game.triggerDash(), isFalse);
      player.takeDamage(99);
      game.update(1);
      expect(player.position, position);
      expect(player.currentHp, hp);
      expect(player.activeWeaponIndex, 0);
      expect(game.elapsedSurvivalSeconds, elapsed);
      final unavailable = RunUpgrade.values.firstWhere(
        (choice) => !choices.contains(choice),
      );
      expect(game.chooseRunUpgrade(unavailable), isFalse);
      expect(game.chooseRunUpgrade(choices.first), isTrue);
      expect(game.chooseRunUpgrade(choices.last), isFalse);
      expect(game.selectedUpgradeNotifier.value, choices.first);
      expect(game.isChoosingUpgrade, isFalse);
      expect(game.paused, isTrue); // Preserve the manually paused test fixture.
      game.update(1 / 60);
      expect(
        player.position,
        position,
      ); // Old held input must not restart movement.
      expect(player.weaponChargeTimer, 0);
      for (final target in [40, 60, 80]) {
        while (game.killCount < target) {
          game.onEnemyKilledAt(900, 900, 20);
        }
        final next = game.upgradeChoicesNotifier.value;
        expect(next.length, 3);
        expect(next.any(player.hasUpgrade), isFalse);
        expect(game.chooseRunUpgrade(next.first), isTrue);
      }
      expect(game.runUpgradesNotifier.value.length, 4);
      for (var i = 0; i < 70; i++) {
        game.onEnemyKilledAt(900, 900, 20);
      }
      expect(game.upgradeChoicesNotifier.value, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final upgrade in RunUpgrade.values) {
    testWidgets(
      'Match upgrade ${upgrade.name} changes only its intended stats and resets',
      (tester) async {
        viewport(tester);
        final game = await loadGame(tester);
        final player = game.player!;
        final base = player.classInfo;
        player.currentHp = 50;
        expect(player.applyRunUpgrade(upgrade), isTrue);
        expect(player.applyRunUpgrade(upgrade), isFalse);
        expect(
          player.damageMultiplier,
          closeTo(
            base.damageMultiplier * (upgrade == RunUpgrade.focus ? 1.15 : 1),
            .00001,
          ),
        );
        expect(
          player.moveSpeed,
          closeTo(
            base.moveSpeed * (upgrade == RunUpgrade.agility ? 1.08 : 1),
            .00001,
          ),
        );
        expect(
          player.maxHp,
          base.maxHp + (upgrade == RunUpgrade.vitality ? 20 : 0),
        );
        expect(player.currentHp, upgrade == RunUpgrade.vitality ? 70 : 50);
        expect(game.triggerDash(), isTrue);
        expect(
          game.dashCooldownNotifier.value,
          upgrade == RunUpgrade.reflex ? 7 : 8,
        );
        expect(
          game.dashCooldownTotalNotifier.value,
          upgrade == RunUpgrade.reflex ? 7 : 8,
        );
        game.resetGame();
        await tester.runAsync(() => game.ready());
        expect(game.player!.runUpgrade, isNull);
        expect(game.player!.damageMultiplier, base.damageMultiplier);
        expect(game.player!.moveSpeed, base.moveSpeed);
        expect(game.player!.maxHp, base.maxHp);
        expect(game.player!.currentHp, base.maxHp);
        expect(game.dashCooldownTotalNotifier.value, 8);
        game.killCount = HuitDeadlineGame.upgradeKillTarget - 1;
        game.onEnemyKilledAt(900, 900, 20);
        expect(game.upgradeChoicesNotifier.value.length, 3);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'Damage upgrade reaches all five weapon strategies without changing shared configs',
    (tester) async {
      viewport(tester);
      final game = await loadGame(tester);
      final player = game.player!;
      player.position.setValues(400, 400);
      final basePenDamage = WeaponConfig.pen.damage;
      player.applyRunUpgrade(RunUpgrade.focus);
      final expectedMultiplier = player.classInfo.damageMultiplier * 1.15;
      for (final weapon in [
        WeaponConfig.pen,
        WeaponConfig.usb,
        WeaponConfig.boba,
      ]) {
        weapon.strategy.executeFire(
          player: player,
          game: game,
          config: weapon,
          aimDir: Vector2(1, 0),
        );
        await tester.runAsync(() => game.ready());
        expect(
          game.activeBullets.last.damage,
          closeTo(weapon.damage * expectedMultiplier, .00001),
        );
      }
      final enemy = EnemyComponent(
        position: Vector2(450, 400),
        type: NormalEnemyType.quiz,
      );
      game.world.add(enemy);
      await tester.runAsync(() => game.ready());
      for (final weapon in [WeaponConfig.laptop, WeaponConfig.textbook]) {
        enemy.hp = enemy.maxHp;
        enemy.position.setValues(450, 400);
        weapon.strategy.executeFire(
          player: player,
          game: game,
          config: weapon,
          aimDir: Vector2(1, 0),
        );
        expect(
          enemy.maxHp - enemy.hp,
          closeTo(weapon.damage * expectedMultiplier, .00001),
        );
      }
      expect(WeaponConfig.pen.damage, basePenDamage);
      expect(
        PlayerClassInfo.getByType(PlayerClassType.it).damageMultiplier,
        1.2,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Upgrade UI confirms Back, resumes on one card and help preserves pause',
    (tester) async {
      viewport(tester);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(navigatorKey: navigator, home: const Scaffold()),
      );
      navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => GameScreen(
            selectedClass: PlayerClassInfo.getByType(PlayerClassType.it),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(navigator.currentState!.canPop(), isTrue);
      final game =
          tester
                  .widget<GameWidget>(
                    find.byWidgetPredicate((widget) => widget is GameWidget),
                  )
                  .game
              as HuitDeadlineGame;
      await waitForGame(tester, game);
      game.killCount = HuitDeadlineGame.upgradeKillTarget - 1;
      game.onEnemyKilledAt(900, 900, 20);
      await tester.pump();
      final choices = game.upgradeChoicesNotifier.value;
      expect(find.byKey(const Key('run_upgrade_overlay')), findsOneWidget);
      expect(find.text('CHỌN MỘT NÂNG CẤP'), findsOneWidget);
      expect(
        ModalRoute.of(tester.element(find.byType(GameScreen)))!.popDisposition,
        RoutePopDisposition.doNotPop,
      );
      for (final choice in choices) {
        expect(find.byKey(ValueKey('upgrade_${choice.name}')), findsOneWidget);
      }
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('confirm_lobby')), findsOneWidget);
      await tester.tap(find.byKey(const Key('cancel_navigation')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('run_upgrade_overlay')), findsOneWidget);
      final elapsed = game.elapsedSurvivalSeconds;
      await tester.pump(const Duration(seconds: 1));
      expect(game.elapsedSurvivalSeconds, elapsed);
      await tester.tap(find.byKey(ValueKey('upgrade_${choices.first.name}')));
      await tester.pump();
      expect(game.selectedUpgradeNotifier.value, choices.first);
      expect(find.byKey(const Key('run_upgrade_overlay')), findsNothing);
      expect(game.paused, isFalse);
      await tester.pump(const Duration(milliseconds: 100));
      expect(game.elapsedSurvivalSeconds, greaterThan(elapsed));
      // Pause through the actual HUD, then open settings and close it.
      await tester.tap(find.byIcon(Icons.pause_rounded));
      await tester.pump();
      expect(find.byKey(const Key('pause_help_button')), findsNothing);
      await tester.tap(find.byKey(const Key('pause_settings_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('close_audio_settings_button')));
      await tester.pumpAndSettle();
      expect(game.paused, isTrue);
      expect(find.text('TIẾP TỤC'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(
        ModalRoute.of(tester.element(find.byType(GameScreen)))!.popDisposition,
        RoutePopDisposition.doNotPop,
      );
      await navigator.currentState!.maybePop();
      await tester.pumpAndSettle();
      expect(find.byType(GameScreen), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm_lobby')));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(GameScreen), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'HP HUD updates both numbers on vitality and restores them on restart',
    (tester) async {
      viewport(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: GameScreen(
            selectedClass: PlayerClassInfo.getByType(PlayerClassType.it),
          ),
        ),
      );
      final game =
          tester
                  .widget<GameWidget>(
                    find.byWidgetPredicate((widget) => widget is GameWidget),
                  )
                  .game
              as HuitDeadlineGame;
      await waitForGame(tester, game);
      game.pauseEngine();
      game.player!.applyRunUpgrade(RunUpgrade.vitality);
      await tester.pump();
      expect(find.text('120/120'), findsOneWidget);
      game.resetGame();
      await tester.runAsync(() => game.ready());
      await tester.pump();
      expect(find.text('100/100'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Game over cancels an unchosen upgrade and prevents late rewards',
    (tester) async {
      viewport(tester);
      final game = await loadGame(tester);
      game.killCount = HuitDeadlineGame.upgradeKillTarget - 1;
      game.onEnemyKilledAt(900, 900, 20);
      final choice = game.upgradeChoicesNotifier.value.first;
      game.triggerGameOver();
      expect(game.isChoosingUpgrade, isFalse);
      expect(game.chooseRunUpgrade(choice), isFalse);
      final kills = game.killCount;
      game.onEnemyKilledAt(900, 900, 20);
      expect(game.killCount, kills);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    '34 clustered enemies and 60 enemy bullets produce no useless pairs',
    (tester) async {
      viewport(tester);
      final game = await loadGame(tester);
      game.player!.position.setValues(400, 400);
      for (var i = 0; i < 34; i++) {
        game.world.add(
          EnemyComponent(
            position: Vector2(800, 640),
            type: NormalEnemyType.deadline,
          ),
        );
      }
      for (var i = 0; i < 60; i++) {
        game.spawnBullet(
          x: 800,
          y: 640,
          dirX: 1,
          dirY: 0,
          damage: 1,
          speed: 0,
          color: Colors.red,
          maxDistance: 1000,
          isEnemyBullet: true,
        );
      }
      await tester.runAsync(() => game.ready());
      expect(game.enemies.length, 34);
      expect(game.activeBullets.length, 60);
      final broadphase = game.collisionDetection.broadphase;
      broadphase.update();
      expect(broadphase.query(), isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Recycled bullets change collision roles and enemy shots still hurt the player',
    (tester) async {
      viewport(tester);
      final game = await loadGame(tester);
      final player = game.player!;
      final bullet = game.spawnBullet(
        x: 800,
        y: 640,
        dirX: 1,
        dirY: 0,
        damage: 9,
        speed: 0,
        color: Colors.blue,
        maxDistance: 1000,
        isEnemyBullet: false,
      )!;
      await tester.runAsync(() => game.ready());
      expect(
        bullet.children.whereType<CircleHitbox>().single.collisionType,
        CollisionType.inactive,
      );
      bullet.consume();
      await tester.runAsync(() => game.ready());
      final enemyShot = game.spawnBullet(
        x: player.position.x,
        y: player.position.y,
        dirX: 1,
        dirY: 0,
        damage: 9,
        speed: 0,
        color: Colors.red,
        maxDistance: 1000,
        isEnemyBullet: true,
      )!;
      expect(identical(enemyShot, bullet), isTrue);
      await tester.runAsync(() => game.ready());
      expect(
        enemyShot.children.whereType<CircleHitbox>().single.collisionType,
        CollisionType.passive,
      );
      final hpBefore = player.currentHp;
      game.update(1 / 60);
      expect(player.currentHp, hpBefore - 9);
      expect(enemyShot.isConsumed, isTrue);
      await tester.runAsync(() => game.ready());
      final friendlyAgain = game.spawnBullet(
        x: 800,
        y: 640,
        dirX: 1,
        dirY: 0,
        damage: 9,
        speed: 0,
        color: Colors.blue,
        maxDistance: 1000,
        isEnemyBullet: false,
      )!;
      expect(identical(friendlyAgain, bullet), isTrue);
      await tester.runAsync(() => game.ready());
      expect(
        friendlyAgain.children.whereType<CircleHitbox>().single.collisionType,
        CollisionType.inactive,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'USB hits an overlapping enemy only once until it leaves that target',
    (tester) async {
      viewport(tester);
      final game = await loadGame(tester);
      final enemy = EnemyComponent(
        position: game.player!.position + Vector2(150, 0),
        type: NormalEnemyType.deadline,
      );
      game.world.add(enemy);
      await tester.runAsync(() => game.ready());
      final hp = enemy.hp;
      final bullet = game.spawnBullet(
        x: enemy.position.x,
        y: enemy.position.y,
        dirX: 1,
        dirY: 0,
        damage: 5,
        speed: 0,
        color: Colors.yellow,
        maxDistance: 1000,
        isEnemyBullet: false,
        remainingBounces: 2,
        visualStyle: BulletVisualStyle.usbShuriken,
        knockback: 0,
      )!;
      await tester.runAsync(() => game.ready());
      game.update(1 / 60);
      expect(enemy.hp, hp - 5);
      expect(bullet.remainingBounces, 1);
      game.update(1 / 60);
      expect(enemy.hp, hp - 5);
      expect(bullet.remainingBounces, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Swept player bullets still damage the boss after its intro', (
    tester,
  ) async {
    viewport(tester);
    final game = await loadGame(tester, boss: true);
    for (var i = 0; i < 100; i++) {
      game.update(1 / 60);
      await tester.runAsync(() => game.ready());
    }
    final boss = game.boss!;
    expect(boss.isMounted, isTrue);
    boss.update(0.8);
    final before = boss.hp;
    game.spawnBullet(
      x: boss.position.x,
      y: boss.position.y,
      dirX: 1,
      dirY: 0,
      damage: 7,
      speed: 0,
      color: Colors.blue,
      maxDistance: 1000,
      isEnemyBullet: false,
    );
    await tester.runAsync(() => game.ready());
    game.update(1 / 60);
    expect(boss.hp, before - 7);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Simulation keeps real elapsed time at 120 through 10 FPS', (
    tester,
  ) async {
    viewport(tester);
    for (final fps in [120, 60, 30, 20, 15, 14, 10]) {
      final game = await loadGame(tester);
      final start = game.elapsedSurvivalSeconds;
      for (var i = 0; i < fps * 3; i++) {
        game.update(1 / fps);
      }
      expect(
        game.elapsedSurvivalSeconds - start,
        closeTo(3, .00001),
        reason: '$fps FPS',
      );
      await tester.runAsync(() => game.ready());
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets(
    'Long stalls have bounded catch-up and pausing clears the backlog',
    (tester) async {
      viewport(tester);
      final game = await loadGame(tester);
      final start = game.elapsedSurvivalSeconds;
      game.update(1.5);
      expect(
        game.elapsedSurvivalSeconds - start,
        closeTo(
          GameConstants.maxDeltaTime * GameConstants.maxSimulationStepsPerFrame,
          .00001,
        ),
      );
      game.update(1 / 60);
      expect(
        game.elapsedSurvivalSeconds - start,
        closeTo(.25 + 1 / 60, .00001),
      );
      game.update(1.5);
      game.paused = true;
      final beforePause = game.elapsedSurvivalSeconds;
      game.update(0);
      expect(game.elapsedSurvivalSeconds, beforePause);
      await tester.runAsync(() => game.ready());
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Camera shake fades, forgets old intensity, and resets for a new match',
    (tester) async {
      viewport(tester);
      final game = await loadGame(tester);
      final player = game.player!;
      game.triggerScreenShake(intensity: 11, duration: .1);
      game.update(.2);
      expect(
        game.camera.viewfinder.position.distanceTo(player.position),
        lessThan(.00001),
      );
      game.triggerScreenShake(intensity: 1, duration: .5);
      for (var i = 0; i < 29; i++) {
        game.update(1 / 60);
        final amplitude = 1 - (i + 1) / 30;
        final offset = game.camera.viewfinder.position - player.position;
        expect(offset.x.abs(), lessThanOrEqualTo(amplitude + .00001));
        expect(offset.y.abs(), lessThanOrEqualTo(amplitude + .00001));
      }
      game.triggerScreenShake(intensity: 8, duration: 1);
      game.resetGame();
      await tester.runAsync(() => game.ready());
      game.update(0);
      expect(
        game.camera.viewfinder.position.distanceTo(game.player!.position),
        lessThan(.00001),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final ending in ['normal', 'skip', 'finish', 'back']) {
    testWidgets('Lobby resumes movement after returning through $ending', (
      tester,
    ) async {
      viewport(tester);
      await StageProgressService.instance.resetProgressForTest(
        unlockedMaxIndex: 3,
      );
      final lobby = CountingLobby();
      await tester.pumpWidget(
        MaterialApp(home: MainMenuScreen(lobbyGameOverride: lobby)),
      );
      await waitForGame(tester, lobby);
      expect(find.byKey(const Key('lobby_boss_test_button')), findsNothing);
      lobby.setMoveDirection(Vector2(1, 0));
      await tester.tap(find.byKey(const Key('lobby_stage_map_button')));
      await tester.pump();
      expect(lobby.paused, isTrue);
      final pausedUpdates = lobby.updates;
      await tester.pump(const Duration(milliseconds: 400));
      expect(lobby.updates, pausedUpdates);
      if (ending != 'normal') {
        await tester.tap(find.byKey(const Key('stage_node_1-4')));
        await tester.pump();
      }
      await tester.tap(find.byKey(const Key('enter_selected_stage_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final game =
          tester
                  .widget<GameWidget>(
                    find.byWidgetPredicate(
                      (w) => w is GameWidget && w.game is HuitDeadlineGame,
                    ),
                  )
                  .game
              as HuitDeadlineGame;
      await waitForGame(tester, game);
      expect(lobby.updates, pausedUpdates);
      if (ending == 'normal') {
        await tester.tap(find.byIcon(Icons.pause_rounded));
        await tester.pump();
        expect(find.byKey(const Key('pause_quick_boss_button')), findsNothing);
      } else {
        game.triggerVictory();
        await tester.pump();
      }
      await tester.tap(find.text('VỀ SẢNH'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const Key('confirm_lobby')));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      if (ending != 'normal') {
        expect(find.byType(CutsceneScreen), findsOneWidget);
        expect(lobby.paused, isTrue);
        expect(lobby.updates, pausedUpdates);
        if (ending == 'skip') {
          await tester.tap(find.byKey(const Key('cutscene_skip_button')));
        } else if (ending == 'back') {
          Navigator.of(tester.element(find.byType(CutsceneScreen))).pop();
        } else {
          for (
            var i = 0;
            i < 8 && find.byType(CutsceneScreen).evaluate().isNotEmpty;
            i++
          ) {
            await tester.tap(find.byKey(const Key('cutscene_next_button')));
            await tester.pump();
          }
        }
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(find.byType(CutsceneScreen), findsNothing);
      expect(find.byType(GameScreen), findsNothing);
      expect(lobby.paused, isFalse);
      final position = lobby.lobbyPlayer!.position.clone();
      lobby.setMoveDirection(Vector2(-1, 0));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(lobby.updates, greaterThan(pausedUpdates));
      expect(lobby.lobbyPlayer!.position.distanceTo(position), greaterThan(1));
      // Hủy hộp chọn không giữ sảnh ở trạng thái tạm dừng.
      await tester.tap(find.byKey(const Key('lobby_stage_map_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const Key('close_stage_map_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(lobby.paused, isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
  testWidgets(
    'Notification shade keeps gameplay active and respects manual pause',
    (tester) async {
      viewport(tester);
      final game = await loadGame(tester);
      game.resumeEngine();
      final elapsed = game.elapsedSurvivalSeconds;
      game.lifecycleStateChange(AppLifecycleState.inactive);
      expect(game.paused, isFalse);
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(game.elapsedSurvivalSeconds, greaterThan(elapsed));
      game.pauseEngine();
      game.lifecycleStateChange(AppLifecycleState.inactive);
      game.lifecycleStateChange(AppLifecycleState.resumed);
      expect(game.paused, isTrue);
      game.resumeEngine();
      game.lifecycleStateChange(AppLifecycleState.paused);
      expect(game.paused, isTrue);
      game.lifecycleStateChange(AppLifecycleState.resumed);
      expect(game.paused, isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

FrameTiming _frameTiming(int vsync, {int build = 1000, int raster = 1000}) =>
    FrameTiming(
      vsyncStart: vsync,
      buildStart: vsync,
      buildFinish: vsync + build,
      rasterStart: vsync + build,
      rasterFinish: vsync + build + raster,
      rasterFinishWallTime: vsync + build + raster,
    );

void _frameTimingTests() {
  test(
    'FPS follows frame cadence rather than the short build/raster latency',
    () {
      final window = FrameTimingWindow();
      for (var i = 0; i < 61; i++) {
        window.add(_frameTiming(i * 16667));
      }
      final snapshot = window.snapshot();
      expect(snapshot.fps, closeTo(60, .01));
      expect(snapshot.frameTimeMs, closeTo(16.667, .001));
      expect(snapshot.buildTimeMs, 1);
      expect(snapshot.rasterTimeMs, 1);
      expect(snapshot.lateFrames, 0);
      expect(snapshot.sampledFrames, 60);
    },
  );

  test('Slow frames remain visible in p95, max and late-frame count', () {
    final window = FrameTimingWindow();
    var timestamp = 0;
    window.add(_frameTiming(timestamp));
    for (var i = 0; i < 100; i++) {
      timestamp += i < 10 ? 50000 : 16667;
      window.add(_frameTiming(timestamp));
    }
    final snapshot = window.snapshot();
    expect(snapshot.p95FrameMs, 50);
    expect(snapshot.maxFrameMs, 50);
    expect(snapshot.lateFrames, 10);
    expect(snapshot.fps, closeTo(50, .01));
  });

  test(
    'Window rolls over, respects 120Hz budget, and resets across a pause',
    () {
      final window = FrameTimingWindow();
      for (var i = 0; i < 150; i++) {
        window.add(_frameTiming(i * 8333), frameBudgetMs: 1000 / 120);
      }
      expect(window.snapshot().sampledFrames, FrameTimingWindow.capacity);
      expect(window.snapshot().fps, closeTo(120, .01));
      window.add(
        _frameTiming(150 * 8333, raster: 10000),
        frameBudgetMs: 1000 / 120,
      );
      expect(window.snapshot().lateFrames, 1);
      window.reset();
      window.add(_frameTiming(100000000));
      window.add(_frameTiming(100016667));
      expect(window.snapshot().sampledFrames, 1);
      expect(window.snapshot().maxFrameMs, closeTo(16.667, .001));
      expect(window.snapshot().lateFrames, 0);
    },
  );
}

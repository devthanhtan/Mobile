import 'dart:convert';

import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:huit_deadline/components/enemy_component.dart';
import 'package:huit_deadline/constants.dart';
import 'package:huit_deadline/models/player_class.dart';
import 'package:huit_deadline/services/control_settings_service.dart';
import 'package:huit_deadline/services/adventure_service.dart';
import 'package:huit_deadline/services/progression_service.dart';
import 'package:huit_deadline/ui/widgets/control_settings_dialog.dart';
import 'package:huit_deadline/ui/widgets/audio_settings_dialog.dart';
import 'package:huit_deadline/ui/widgets/game_controls.dart';

import 'combat_features_test.dart' show mountCombat, ready;

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    ControlSettingsService.useForTesting(ControlSettingsService());
    ProgressionService.useForTesting(ProgressionService());
    await ControlSettingsService.instance.init();
    AdventureService.useForTesting(AdventureService());
    await AdventureService.instance.init();
    await ProgressionService.instance.init();
  });

  test(
    'Control layout and aim mode survive reload; rapid writes keep last choice',
    () async {
      final settings = ControlSettingsService.instance;
      await settings.saveLayout({
        TouchControl.move: const ControlPlacement(.12, .8, 1.2),
      });
      final writes = [
        settings.setAutoAim(false),
        settings.setAutoAim(true),
        settings.setAutoAim(false),
      ];
      expect(await Future.wait(writes), everyElement(isTrue));
      final restored = ControlSettingsService();
      await restored.init();
      expect(restored.autoAimEnabled, isFalse);
      expect(restored.layout[TouchControl.move]!.scale, 1.2);
      expect(restored.layout[TouchControl.move]!.x, .12);
      await restored.saveLayout({});
      final reset = ControlSettingsService();
      await reset.init();
      expect(reset.layout, isEmpty);
      expect(reset.autoAimEnabled, isFalse);
    },
  );

  test('Corrupt coordinates are bounded; default controls do not overlap on phone sizes', () async {
    SharedPreferences.setMockInitialValues({
      ControlSettingsService.storageKey: jsonEncode({
        'auto': false,
        'layout': {
          'shoot': {'x': -20, 'y': 50, 'scale': 9},
        },
      }),
    });
    final settings = ControlSettingsService();
    await settings.init();
    expect(
      settings.layout[TouchControl.shoot]!.scale,
      ControlSettingsService.maxScale,
    );
    for (final size in [const Size(640, 360), const Size(854, 400)]) {
      for (final id in TouchControl.values) {
        final rect = settings.rectFor(id, size);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(size.width));
        expect(rect.bottom, lessThanOrEqualTo(size.height));
        expect(rect.width, greaterThanOrEqualTo(48));
      }
      final ids = TouchControl.values;
      for (var i = 0; i < ids.length; i++) {
        for (var j = i + 1; j < ids.length; j++) {
          expect(
            settings
                .rectFor(ids[i], size, draft: {})
                .overlaps(settings.rectFor(ids[j], size, draft: {})),
            isFalse,
          );
        }
      }
    }
  });

  testWidgets(
    'Primary boba heals on cooldown; split and bounced shots cannot stack lifesteal',
    (tester) async {
      final game = await mountCombat(tester, hero: PlayerClassType.food);
      final p = game.player!;
      p.currentHp = 40;
      p.applyRunUpgrade(RunUpgrade.splitShot);
      p.applyRunUpgrade(RunUpgrade.ricochet);
      p.activeWeapon.strategy.executeFire(
        player: p,
        game: game,
        config: p.activeWeapon,
        aimDir: Vector2(1, 0),
      );
      await ready(tester, game);
      final shots = game.activeBullets.where((b) => !b.isEnemyBullet).toList();
      expect(shots.length, 3);
      expect(shots.where((b) => b.healOnHit > 0).length, 1);
      for (final shot in shots) {
        shot.applyHitFeedbackAndConsumeOrBounce(
          hitX: p.position.x + 30,
          hitY: p.position.y,
        );
      }
      expect(p.currentHp, 42);
      for (var i = 0; i < 20; i++) {
        p.healFromProjectile(2);
      }
      expect(p.currentHp, 42);
      p.update(.49);
      p.healFromProjectile(2);
      expect(p.currentHp, 42);
      p.update(.02);
      p.healFromProjectile(20);
      expect(p.currentHp, 44);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Each bounce retains 70% damage and clears healing; pooled shot resets it',
    (tester) async {
      final game = await mountCombat(tester);
      final p = game.player!;
      final enemy = EnemyComponent(
        position: p.position + Vector2(50, 0),
        type: NormalEnemyType.quiz,
      );
      await tester.runAsync(() async {
        await game.world.add(enemy);
        await game.ready();
      });
      final shot = game.spawnBullet(
        x: p.position.x,
        y: p.position.y,
        dirX: 1,
        dirY: 0,
        damage: 100,
        speed: 200,
        color: Colors.cyan,
        maxDistance: 1000,
        isEnemyBullet: false,
        remainingBounces: 2,
        healOnHit: 2,
      )!;
      await ready(tester, game);
      shot.applyHitFeedbackAndConsumeOrBounce(
        hitX: enemy.position.x,
        hitY: enemy.position.y,
        hitEnemy: enemy,
      );
      expect(shot.damage, closeTo(70, .001));
      expect(shot.healOnHit, 0);
      shot.applyHitFeedbackAndConsumeOrBounce(
        hitX: enemy.position.x,
        hitY: enemy.position.y,
        hitEnemy: enemy,
      );
      expect(shot.damage, closeTo(49, .001));
      shot.consume();
      await ready(tester, game);
      final fresh = game.spawnBullet(
        x: p.position.x,
        y: p.position.y,
        dirX: 1,
        dirY: 0,
        damage: 100,
        speed: 200,
        color: Colors.cyan,
        maxDistance: 1000,
        isEnemyBullet: false,
        healOnHit: 2,
      )!;
      expect(fresh.damage, 100);
      expect(fresh.healOnHit, 2);
      fresh.position.x =
          GameConstants.arenaWidth - GameConstants.arenaPlayableMargin - 10;
      fresh.remainingBounces = 1;
      fresh.update(.1);
      expect(fresh.direction.x, lessThan(0));
      expect(fresh.damage, closeTo(70, .001));
      expect(fresh.healOnHit, 0);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Manual mode never locks to nearby enemies; auto mode tracks them only while holding fire',
    (tester) async {
      final game = await mountCombat(tester, hud: true);
      final p = game.player!;
      final enemy = EnemyComponent(
        position: p.position + Vector2(0, -160),
        type: NormalEnemyType.quiz,
      );
      await tester.runAsync(() async {
        await game.world.add(enemy);
        await game.ready();
      });
      await tester.runAsync(
        () => ControlSettingsService.instance.setAutoAim(false),
      );
      p.setMoveDirection(Vector2(1, 0));
      p.setMoveDirection(Vector2.zero());
      p.setShooting(true);
      p.update(.02);
      expect(p.weaponMuzzlePosition.x, greaterThan(p.position.x + 5));
      p.setShooting(true, aimDirection: Vector2(-1, 0));
      p.update(.1);
      expect(p.weaponMuzzlePosition.x, lessThan(p.position.x - 5));
      p.setShooting(false);
      await tester.runAsync(
        () => ControlSettingsService.instance.setAutoAim(true),
      );
      p.setShooting(true);
      p.update(.2);
      expect(p.weaponMuzzlePosition.y, lessThan(p.position.y - 5));
      p.setShooting(false);
      game.resumeEngine();
      await ready(tester, game);
      final before = game.activeBullets.where((b) => !b.isEnemyBullet).length;
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        game.activeBullets.where((b) => !b.isEnemyBullet).length,
        lessThanOrEqualTo(before),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final size in [const Size(640, 360), const Size(854, 400)]) {
    testWidgets(
      'Editor drags, resizes, cancels and restores controls at $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => ControlSettingsDialog.show(context),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        final move = find.byKey(const Key('edit_control_move'));
        final before = tester.getRect(move);
        await tester.drag(move, const Offset(65, -45));
        await tester.pump();
        expect(tester.getRect(move).left, greaterThan(before.left + 40));
        final slider = find.byKey(const Key('control_size_slider'));
        await tester.drag(slider, const Offset(40, 0));
        await tester.pump();
        expect(tester.getSize(move).width, greaterThan(before.width));
        await tester.tap(find.byKey(const Key('close_control_editor')));
        await tester.pumpAndSettle();
        expect(ControlSettingsService.instance.layout, isEmpty);
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        await tester.drag(move, const Offset(65, -45));
        await tester.pump();
        await tester.tap(find.byKey(const Key('save_control_layout')));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pumpAndSettle();
        expect(
          ControlSettingsService.instance.layout[TouchControl.move],
          isNotNull,
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('reset_control_layout')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('save_control_layout')));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pumpAndSettle();
        expect(ControlSettingsService.instance.layout, isEmpty);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'Settings editor keeps game paused and updates live button placement after close',
    (tester) async {
      final game = await mountCombat(tester, hud: true);
      game.resumeEngine();
      await tester.tap(find.byKey(const Key('auto_aim_button')));
      await tester.pump();
      expect(ControlSettingsService.instance.autoAimEnabled, isFalse);
      expect(
        tester.widget<ShootButton>(find.byType(ShootButton)).manualAim,
        isTrue,
      );
      await tester.tap(find.byKey(const Key('game_audio_settings_button')));
      await tester.pumpAndSettle();
      expect(game.paused, isTrue);
      await tester.tap(find.byKey(const Key('settings_tab_1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('open_control_editor')));
      await tester.pumpAndSettle();
      final move = find.byKey(const Key('edit_control_move'));
      await tester.drag(move, const Offset(65, -45));
      await tester.pump();
      await tester.tap(find.byKey(const Key('save_control_layout')));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pumpAndSettle();
      expect(game.paused, isTrue);
      await tester.tap(find.byKey(const Key('close_audio_settings_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(game.paused, isFalse);
      expect(
        tester.getTopLeft(find.byType(VirtualJoystick)).dx,
        greaterThan(50),
      );
      expect(find.byType(AudioSettingsDialog), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

import 'dart:convert';

import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:huit_deadline/components/enemy_component.dart';
import 'package:huit_deadline/components/item_component.dart';
import 'package:huit_deadline/models/player_class.dart';
import 'package:huit_deadline/models/progression.dart';
import 'package:huit_deadline/models/run_features.dart';
import 'package:huit_deadline/models/stage_info.dart';
import 'package:huit_deadline/services/adventure_service.dart';
import 'package:huit_deadline/services/control_settings_service.dart';
import 'package:huit_deadline/services/progression_service.dart';
import 'package:huit_deadline/services/stage_progress_service.dart';
import 'package:huit_deadline/game/huit_game.dart';
import 'package:huit_deadline/game/lobby_game.dart';
import 'package:huit_deadline/ui/game_screen.dart';
import 'package:huit_deadline/ui/main_menu_screen.dart';
import 'package:huit_deadline/ui/widgets/audio_settings_dialog.dart';
import 'package:huit_deadline/ui/widgets/control_settings_dialog.dart';

import 'combat_features_test.dart' show mountCombat, ready;

Future<void> flushUi(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 20)),
  );
  await tester.pump(const Duration(milliseconds: 350));
}

Future<LobbyGame> openLobby(WidgetTester tester) async {
  await tester.pumpWidget(const MaterialApp(home: MainMenuScreen()));
  final g =
      tester
              .widget<GameWidget>(
                find.byWidgetPredicate(
                  (w) => w is GameWidget && w.game is LobbyGame,
                ),
              )
              .game
          as LobbyGame;
  for (var i = 0; i < 240 && g.lobbyPlayer?.isMounted != true; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 16));
  }
  expect(g.lobbyPlayer?.isMounted, isTrue);
  return g;
}

Future<HuitDeadlineGame> waitForMatch(WidgetTester tester) async {
  final finder = find.byWidgetPredicate(
    (w) => w is GameWidget && w.game is HuitDeadlineGame,
  );
  HuitDeadlineGame? g;
  for (var i = 0; i < 240; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 16));
    if (finder.evaluate().isNotEmpty) {
      g = tester.widget<GameWidget>(finder).game as HuitDeadlineGame;
    }
    if (g?.player?.isMounted == true && !g!.session.restoring) break;
  }
  expect(g?.player?.isMounted, isTrue);
  return g!;
}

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
    await StageProgressService.instance.resetProgressForTest(
      unlockedMaxIndex: 3,
    );
  });

  test(
    'Legacy gear and perks migrate while unused cards are refunded',
    () async {
      SharedPreferences.setMockInitialValues({
        ProgressionService.storageKey: jsonEncode({
          'coins': 800,
          'trainingPoints': 5,
          'levels': {'armor': 2},
          'equipped': ['armor'],
          'trainingPerks': ['scholarship'],
          'buffs': ['focus'],
        }),
      });
      final s = ProgressionService();
      await s.init();
      expect(s.coins, 850);
      expect(s.trainingPoints, 5);
      expect(s.equipmentOwner(Equipment.armor), PlayerClassType.it);
      expect(s.perkOwner(TrainingPerk.scholarship), PlayerClassType.it);
      expect(s.loadout.buffs, isEmpty);
      expect(s.loadoutFor(PlayerClassType.food).armorLevel, 0);
      final reload = ProgressionService();
      await reload.init();
      expect(reload.coins, 850);
      expect(reload.loadout.buffs, isEmpty);
      expect(reload.equipmentOwner(Equipment.armor), PlayerClassType.it);
    },
  );

  test(
    'A unique gear item must be removed before another class can equip it',
    () async {
      final s = ProgressionService.instance;
      await s.bankRun('wallet', 2000, trainingTotal: 10);
      await s.buyOrUpgrade(Equipment.pen);
      expect(s.equipmentOwner(Equipment.pen), isNull);
      final results = await Future.wait([
        s.toggleEquipment(Equipment.pen, hero: PlayerClassType.it),
        s.toggleEquipment(Equipment.pen, hero: PlayerClassType.food),
      ]);
      expect(results, [true, false]);
      expect(s.loadoutFor(PlayerClassType.food).penLevel, 0);
      await s.toggleEquipment(Equipment.pen, hero: PlayerClassType.it);
      expect(
        await s.toggleEquipment(Equipment.pen, hero: PlayerClassType.food),
        isTrue,
      );
      await s.buyOrUpgrade(Equipment.pen);
      expect(s.equipmentOwner(Equipment.pen), PlayerClassType.food);
      expect(s.loadoutFor(PlayerClassType.food).penLevel, 2);
      await s.buyTrainingPerk(TrainingPerk.scholarship);
      expect(s.loadoutFor(PlayerClassType.food).trainingPerks, isEmpty);
      await s.toggleTrainingPerk(TrainingPerk.scholarship, PlayerClassType.it);
      expect(
        await s.toggleTrainingPerk(
          TrainingPerk.scholarship,
          PlayerClassType.eco,
        ),
        isFalse,
      );
      await s.toggleTrainingPerk(TrainingPerk.scholarship, PlayerClassType.it);
      expect(
        await s.toggleTrainingPerk(
          TrainingPerk.scholarship,
          PlayerClassType.eco,
        ),
        isTrue,
      );
    },
  );

  test(
    'Fresh matches use class gear without consuming coins for cards',
    () async {
      final s = ProgressionService.instance;
      await s.bankRun('wallet', 2000);
      await s.buyOrUpgrade(Equipment.pen);
      await s.toggleEquipment(Equipment.pen, hero: PlayerClassType.food);
      final wallet = s.coins;
      for (final hero in PlayerClassType.values) {
        final run = await s.beginMatch(hero: hero);
        expect(run.buffs, isEmpty);
        expect(run.penLevel, hero == PlayerClassType.food ? 1 : 0);
      }
      expect(s.coins, wallet);
    },
  );

  testWidgets(
    'Resume preserves a crowd, projectile pressure, coffee, shields and drop expiry',
    (tester) async {
      final stage = StageInfo.availableStages.firstWhere((s) => s.id == 'lab');
      final g = await mountCombat(tester, stage: stage);
      g.player!.applyRunUpgrade(RunUpgrade.orbit);
      g.player!.applyRunUpgrade(RunUpgrade.brainpower);
      g.player!.collectItem(DropItemType.coffee);
      g.player!.collectItem(DropItemType.shield);
      g.player!.currentHp = 67;
      final crowd = [
        for (var i = 0; i < 6; i++)
          EnemyComponent(
            position: Vector2(690 + i * 14, 630 + i * 8),
            type: NormalEnemyType.values[i % 3],
            difficultyScale: 1.4,
            isElite: i == 3,
          ),
      ];
      final drop = ItemComponent(
        position: Vector2(890, 640),
        type: DropItemType.coffee,
      )..restoreCheckpoint({'age': 17.3});
      await tester.runAsync(() async {
        await g.world.addAll([...crowd, drop]);
        await g.ready();
      });
      crowd[0].hp = 17;
      crowd[1].slowFor(1);
      g.spawnBullet(
        x: 800,
        y: 550,
        dirX: 0,
        dirY: 1,
        damage: 8,
        speed: 90,
        color: Colors.red,
        maxDistance: 600,
        isEnemyBullet: true,
      );
      g.spawnBullet(
        x: 640,
        y: 640,
        dirX: -1,
        dirY: 0,
        damage: 11,
        speed: 120,
        color: Colors.cyan,
        maxDistance: 500,
        isEnemyBullet: false,
        remainingBounces: 2,
        remainingPierces: 1,
        slowOnHit: true,
      );
      await ready(tester, g);
      g.combatFields.blast(780, 650);
      g.combatFields.update(.001);
      crowd[0].hp = 17;
      g.arena.clock = 4.3;
      g.elapsedSurvivalSeconds = 38;
      g.session.seconds = 38;
      final cp = RunCheckpoint.parse(
        jsonDecode(jsonEncode(g.session.capture().data)),
      )!;
      final before = cp.data['combat'] as Map<String, dynamic>;
      final coffee = (cp.data['temporary'] as Map<String, dynamic>).number(
        'coffee',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      final restored = await mountCombat(tester, stage: stage, checkpoint: cp);
      final after =
          restored.session.capture().data['combat'] as Map<String, dynamic>;
      expect(restored.enemies.length, 6);
      expect(restored.enemies.first.hp, 17);
      expect(restored.enemies.where((e) => e.isElite).length, 1);
      for (var i = 0; i < crowd.length; i++) {
        expect(
          restored.enemies[i].x,
          closeTo(before.records('enemies')[i].number('x'), 1),
        );
        expect(
          restored.enemies[i].y,
          closeTo(before.records('enemies')[i].number('y'), 1),
        );
      }
      expect(restored.activeBullets.length, 2);
      expect(
        after.records('bullets').where((b) => b['enemy'] == true).length,
        1,
      );
      expect(
        after
            .records('bullets')
            .any((b) => b['pierces'] == 1 && b['slow'] == true),
        isTrue,
      );
      expect(
        restored.player!.temporaryState().number('coffee'),
        closeTo(coffee, .03),
      );
      expect(restored.player!.shieldCount, 1);
      expect(restored.player!.currentHp, 67);
      expect(restored.arena.clock, closeTo(4.3, .03));
      expect(restored.combatFields.warningCount, 1);
      expect(
        restored.items.single.checkpoint().number('age'),
        closeTo(17.3, .03),
      );
      restored.items.single.update(.8);
      await ready(tester, restored);
      expect(restored.items, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Boss resumes current HP, attack timer, conduits and hazards', (
    tester,
  ) async {
    final g = await mountCombat(
      tester,
      boss: true,
      stage: StageInfo.availableStages[2],
    );
    g.boss!.takeDamage(50);
    g.combatFields.blast(740, 700);
    g.player!.currentHp = 47;
    final cp = g.session.capture();
    final boss = g.boss!.checkpoint();
    await tester.pumpWidget(const SizedBox.shrink());
    final restored = await mountCombat(
      tester,
      stage: StageInfo.availableStages[2],
      checkpoint: cp,
    );
    expect(restored.boss!.hp, boss['hp']);
    expect(restored.boss!.activeConduits, g.boss?.activeConduits ?? 2);
    expect(restored.boss!.checkpoint()['state'], boss['state']);
    expect(
      restored.boss!.checkpoint()['attackCd'] as num,
      closeTo(boss['attackCd'] as num, .03),
    );
    expect(restored.player!.currentHp, 47);
    expect(restored.combatFields.warningCount, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Old saved matches retain their paid cards while new matches have none',
    (tester) async {
      final original = await mountCombat(tester);
      final saved = RunCheckpoint({
        ...original.session.capture().data,
        'loadout': const MatchLoadout(
          buffs: [RunUpgrade.splitShot, RunUpgrade.ricochet],
        ).toJson(),
      });
      await tester.pumpWidget(const SizedBox.shrink());
      final g = await mountCombat(tester, checkpoint: saved);
      expect(g.player!.upgradeCount, 0);
      expect(g.player!.hasInkStorm, isTrue);
      expect(g.player!.evolved(g.player!.activeWeapon.kind), isTrue);
      expect(g.player!.applyRunUpgrade(RunUpgrade.splitShot), isFalse);
      g.player!.activeWeapon.strategy.executeFire(
        player: g.player!,
        game: g,
        config: g.player!.activeWeapon,
        aimDir: Vector2(1, 0),
      );
      await ready(tester, g);
      expect(g.activeBullets.length, 3);
      expect(ProgressionService.instance.loadout.buffs, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Waiting alone no longer completes kill events; HP failure survives resume',
    (tester) async {
      final g = await mountCombat(tester);
      g.session.activeEvent = RunEvent.deadline;
      g.session.eventLeft = 25;
      g.session.eventStartKills = g.killCount;
      final coins = g.coinCount;
      g.session.update(25);
      expect(g.coinCount, coins);
      expect(g.session.activeEvent, isNull);
      g.session.activeEvent = RunEvent.deadline;
      g.session.eventLeft = 25;
      g.session.eventStartKills = g.killCount;
      g.killCount += 14;
      g.session.update(.1);
      expect(g.session.activeEvent, RunEvent.deadline);
      expect(g.coinCount, coins);
      g.session.update(24.9);
      expect(g.coinCount, coins + RunEvent.deadline.reward);
      g.session.activeEvent = RunEvent.cram;
      g.session.eventLeft = 25;
      g.session.recordHpLoss(g.player!.maxHp * .26);
      final cp = g.session.capture();
      await tester.pumpWidget(const SizedBox.shrink());
      final restored = await mountCombat(tester, checkpoint: cp);
      restored.killCount += 10;
      restored.session.update(.1);
      expect(restored.session.activeEvent, isNull);
      expect(restored.coinCount, coins + RunEvent.deadline.reward);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Settings cancellation keeps the dialog and accepts overlapping touch controls',
    (tester) async {
      tester.view.physicalSize = const Size(854, 400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: AudioSettingsDialog())),
      );
      await tester.tap(find.byKey(const Key('settings_home_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('confirm_home')), findsOneWidget);
      await tester.tap(find.byKey(const Key('cancel_navigation')));
      await tester.pumpAndSettle();
      expect(find.byType(AudioSettingsDialog), findsOneWidget);
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: ControlSettingsDialog())),
      );
      final move = find.byKey(const ValueKey('edit_control_move'));
      final shoot = find.byKey(const ValueKey('edit_control_shoot'));
      await tester.drag(move, tester.getCenter(shoot) - tester.getCenter(move));
      await tester.pump();
      await tester.tap(find.byKey(const Key('save_control_layout')));
      await tester.pumpAndSettle();
      final settings = ControlSettingsService.instance;
      expect(
        settings
            .rectFor(TouchControl.move, const Size(854, 400))
            .overlaps(
              settings.rectFor(TouchControl.shoot, const Size(854, 400)),
            ),
        isTrue,
      );
    },
  );

  testWidgets(
    'Resume keeps the same offered cards, so leaving cannot reroll a reward',
    (tester) async {
      final g = await mountCombat(tester);
      g.killCount = 20;
      g.update(1 / 60);
      final choices = List<RunUpgrade>.of(g.upgradeChoicesNotifier.value);
      expect(choices.length, 3);
      final cp = g.session.capture();
      await tester.pumpWidget(const SizedBox.shrink());
      final resumed = await mountCombat(tester, checkpoint: cp);
      expect(resumed.upgradeChoicesNotifier.value, choices);
      expect(resumed.chooseRunUpgrade(choices.first), isTrue);
      expect(resumed.session.capture().data['upgradeOffer'], isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final won in [true, false]) {
    testWidgets(
      'Return after ${won ? 'victory skips' : 'defeat keeps'} confirmation',
      (tester) async {
        await openLobby(tester);
        await tester.tap(find.byKey(const Key('lobby_stage_map_button')));
        await flushUi(tester);
        await tester.tap(find.byKey(const Key('stage_node_1-1')));
        await tester.tap(find.byKey(const Key('enter_selected_stage_button')));
        final g = await waitForMatch(tester);
        g.pauseEngine();
        if (won) {
          g.triggerVictory();
        } else {
          g.triggerGameOver();
        }
        await flushUi(tester);
        await tester.tap(find.text('VỀ SẢNH'));
        await flushUi(tester);
        if (!won) {
          expect(find.byKey(const Key('confirm_lobby')), findsOneWidget);
          expect(find.textContaining('Trận đấu đã kết thúc.'), findsOneWidget);
          await tester.tap(find.byKey(const Key('cancel_navigation')));
          await flushUi(tester);
          expect(find.byType(GameScreen), findsOneWidget);
          await tester.tap(find.text('VỀ SẢNH'));
          await flushUi(tester);
          await tester.tap(find.byKey(const Key('confirm_lobby')));
        }
        for (
          var i = 0;
          i < 20 && find.byType(GameScreen).evaluate().isNotEmpty;
          i++
        ) {
          await flushUi(tester);
        }
        expect(find.byKey(const Key('confirm_lobby')), findsNothing);
        expect(find.byType(GameScreen), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'Selecting another map offers resume; phone Back and pause navigation confirm before leaving',
    (tester) async {
      final old = await mountCombat(
        tester,
        hero: PlayerClassType.food,
        stage: StageInfo.availableStages[1],
      );
      old.player!.currentHp = 81;
      old.elapsedSurvivalSeconds = 18;
      old.session.seconds = 18;
      final cp = old.session.capture();
      await tester.runAsync(() => old.session.saveCheckpoint());
      await tester.pumpWidget(const SizedBox.shrink());
      final lobby = await openLobby(tester);
      await tester.tap(find.byKey(const Key('lobby_stage_map_button')));
      await flushUi(tester);
      await tester.tap(find.byKey(const Key('stage_node_1-3')));
      await tester.tap(find.byKey(const Key('enter_selected_stage_button')));
      await flushUi(tester);
      expect(find.byKey(const Key('continue_saved_match')), findsOneWidget);
      expect(find.byKey(const Key('start_new_match')), findsOneWidget);
      await tester.tap(find.byKey(const Key('continue_saved_match')));
      final resumed = await waitForMatch(tester);
      expect(resumed.runId, cp.runId);
      expect(resumed.selectedStage.id, StageInfo.availableStages[1].id);
      expect(resumed.selectedClass.type, PlayerClassType.food);
      expect(resumed.player!.currentHp, 81);
      expect(resumed.elapsedSurvivalSeconds, inInclusiveRange(18, 19));
      await tester.binding.handlePopRoute();
      await flushUi(tester);
      expect(find.byKey(const Key('confirm_lobby')), findsOneWidget);
      expect(resumed.paused, isTrue);
      await tester.tap(find.byKey(const Key('cancel_navigation')));
      await flushUi(tester);
      expect(resumed.paused, isFalse);
      await tester.tap(find.byIcon(Icons.pause_rounded));
      await tester.pump();
      await tester.tap(find.text('VỀ SẢNH'));
      await flushUi(tester);
      await tester.tap(find.byKey(const Key('confirm_lobby')));
      await flushUi(tester);
      await flushUi(tester);
      for (
        var i = 0;
        i < 20 && find.byType(GameScreen).evaluate().isNotEmpty;
        i++
      ) {
        await flushUi(tester);
      }
      expect(find.byType(GameScreen), findsNothing);
      expect(lobby.paused, isFalse);
      expect(
        AdventureService.instance.checkpoint!.stage,
        StageInfo.availableStages[1].id,
      );
      await tester.tap(find.byKey(const Key('lobby_stage_map_button')));
      await flushUi(tester);
      await tester.tap(find.byKey(const Key('stage_node_1-3')));
      await tester.tap(find.byKey(const Key('enter_selected_stage_button')));
      await flushUi(tester);
      await tester.tap(find.byKey(const Key('start_new_match')));
      final fresh = await waitForMatch(tester);
      expect(fresh.selectedStage.id, StageInfo.availableStages[2].id);
      expect(fresh.selectedClass.type, PlayerClassType.it);
      expect(fresh.runId, isNot(cp.runId));
      expect(fresh.elapsedSurvivalSeconds, lessThan(1));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'The character card opens a separate inventory; the shop cannot equip gear',
    (tester) async {
      tester.view.physicalSize = const Size(854, 400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final s = ProgressionService.instance;
      await tester.runAsync(() async {
        await s.bankRun('wallet', 1000);
        await s.buyOrUpgrade(Equipment.pen);
        await s.toggleEquipment(Equipment.pen);
      });
      final lobby = await openLobby(tester);
      await tester.tap(find.byKey(const Key('lobby_inventory_button')));
      await flushUi(tester);
      expect(lobby.paused, isTrue);
      await tester.tap(find.byKey(const Key('inventory_hero_food')));
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('equip_pen')))
            .onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const Key('inventory_hero_it')));
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('equip_pen')));
      await tester.tap(find.byKey(const Key('equip_pen')));
      await flushUi(tester);
      expect(s.equipmentOwner(Equipment.pen), isNull);
      await tester.tap(find.byKey(const Key('inventory_hero_food')));
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('equip_pen')));
      await tester.tap(find.byKey(const Key('equip_pen')));
      await flushUi(tester);
      expect(s.equipmentOwner(Equipment.pen), PlayerClassType.food);
      await tester.tap(find.byKey(const Key('inventory_close')));
      await flushUi(tester);
      expect(lobby.paused, isFalse);
      await tester.tap(find.byKey(const Key('lobby_workshop_button')));
      await flushUi(tester);
      expect(find.byKey(const Key('purchase_pen')), findsOneWidget);
      expect(find.byKey(const Key('equip_pen')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

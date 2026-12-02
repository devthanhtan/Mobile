import 'dart:convert';
import 'dart:math';

import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huit_deadline/game/huit_game.dart';
import 'package:huit_deadline/models/player_class.dart';
import 'package:huit_deadline/models/progression.dart';
import 'package:huit_deadline/services/progression_service.dart';
import 'package:huit_deadline/ui/widgets/workshop_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'performance_regression_test.dart' show waitForGame;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final hero = PlayerClassInfo.getByType(PlayerClassType.it);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'Cumulative checkpoints and concurrent callbacks credit each coin once',
    () async {
      final shop = ProgressionService();
      await Future.wait([
        shop.bankRun('a', 10),
        shop.bankRun('a', 10),
        shop.bankRun('a', 30),
        shop.bankRun('a', 20),
        shop.bankRun('b', 15),
      ]);
      expect(shop.coins, 45);
      final restored = ProgressionService();
      await restored.init();
      expect(restored.coins, 45);
      await restored.bankRun('a', 30);
      expect(restored.coins, 45);
    },
  );

  test(
    'Double purchase cannot overdraw; ownership needs explicit equip',
    () async {
      final shop = ProgressionService();
      expect(await shop.buyOrUpgrade(Equipment.pen), isFalse);
      await shop.bankRun('earned', 120);
      final bought = await Future.wait([
        shop.buyOrUpgrade(Equipment.pen),
        shop.buyOrUpgrade(Equipment.pen),
      ]);
      expect(bought, [true, false]);
      expect(shop.coins, 0);
      expect(shop.level(Equipment.pen), 1);
      expect(
        shop.loadout.statsFor(hero).damageMultiplier,
        hero.damageMultiplier,
      );
      expect(await shop.toggleEquipment(Equipment.pen), isTrue);
      expect(
        shop.loadout.statsFor(hero).damageMultiplier,
        closeTo(1.272, .0001),
      );
      final restored = ProgressionService();
      await restored.init();
      expect(restored.equipped(Equipment.pen), isTrue);
      await restored.toggleEquipment(Equipment.pen);
      expect(restored.level(Equipment.pen), 1);
      expect(restored.equipped(Equipment.pen), isFalse);
    },
  );

  test(
    'Upgrade prices, level cap, three slots and stats remain bounded',
    () async {
      final shop = ProgressionService();
      await shop.bankRun('earned', 3000);
      for (final item in Equipment.values) {
        for (var level = 1; level <= 3; level++) {
          final before = shop.coins;
          expect(await shop.buyOrUpgrade(item), isTrue);
          expect(
            before - shop.coins,
            level == 1 ? item.price : item.costAt(level - 1),
          );
        }
        expect(await shop.buyOrUpgrade(item), isFalse);
        await shop.toggleEquipment(item);
      }
      final stats = shop.loadout.statsFor(hero);
      expect(stats.maxHp, 130);
      expect(stats.damageMultiplier, closeTo(1.416, .0001));
      expect(stats.moveSpeed, closeTo(201.65, .001));
      expect(hero.maxHp, 100); // Shared class data was never mutated.
    },
  );

  test('Draft survives closing/reload; at most two distinct buffs, charged on choice', () async {
    final shop = ProgressionService(random: Random(4));
    await shop.bankRun('earned', 100);
    expect(await shop.revealBuffs(), isTrue);
    final draft = shop.draft;
    expect(draft.toSet().length, 3);
    expect(shop.coins, 100);
    final restored = ProgressionService(random: Random(99));
    await restored.init();
    await restored.revealBuffs();
    expect(restored.draft, draft);
    final first = draft.first;
    expect(await restored.chooseBuff(first), isTrue);
    expect(restored.coins, 75);
    expect(await restored.chooseBuff(first), isFalse);
    await restored.revealBuffs();
    expect(restored.draft.contains(first), isFalse);
    final second = restored.draft.first;
    expect(await restored.chooseBuff(second), isTrue);
    expect(restored.coins, 25);
    expect(await restored.revealBuffs(), isFalse);
    final practice = await restored.beginMatch(practice: true);
    expect(practice.buffs, isEmpty);
    expect(restored.preparedBuffs.length, 2);
    final run = await restored.beginMatch();
    expect(run.buffs.toSet(), {first, second});
    expect(restored.preparedBuffs, isEmpty);
    expect((await restored.beginMatch()).buffs, isEmpty);
    final afterRestart = ProgressionService();
    await afterRestart.init();
    expect(afterRestart.preparedBuffs, isEmpty);
    expect(afterRestart.coins, 25);
  });

  test(
    'Insufficient funds and corrupt saves do not mint currency or items',
    () async {
      SharedPreferences.setMockInitialValues({
        ProgressionService.storageKey: '{broken',
      });
      final shop = ProgressionService();
      await shop.init();
      expect(shop.coins, 0);
      expect(await shop.revealBuffs(), isFalse);
      expect(await shop.toggleEquipment(Equipment.armor), isFalse);
      expect(await shop.chooseBuff(RunUpgrade.vitality), isFalse);
    },
  );

  test(
    'Storage failure leaves wallet/item state unchanged, retry is safe',
    () async {
      var fail = false;
      final shop = ProgressionService(saveRecord: (_) async => !fail);
      await shop.bankRun('earned', 200);
      fail = true;
      expect(await shop.buyOrUpgrade(Equipment.pen), isFalse);
      expect(shop.coins, 200);
      expect(shop.level(Equipment.pen), 0);
      expect(shop.lastError, isNotNull);
      fail = false;
      expect(await shop.buyOrUpgrade(Equipment.pen), isTrue);
      expect(shop.coins, 80);
    },
  );

  for (final size in [
    const Size(854, 400),
    const Size(640, 360),
    const Size(360, 640),
  ]) {
    testWidgets('Shop purchase, equip and buff UI works at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final shop = ProgressionService();
      await shop.bankRun('earned', 1000);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorkshopDialog(hero: hero, service: shop),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('purchase_pen')));
      await tester.tap(find.byKey(const Key('purchase_pen')));
      await tester.pumpAndSettle();
      expect(shop.level(Equipment.pen), 1);
      await tester.ensureVisible(find.byKey(const Key('equip_pen')));
      await tester.tap(find.byKey(const Key('equip_pen')));
      await tester.pumpAndSettle();
      expect(shop.equipped(Equipment.pen), isTrue);
      await tester.ensureVisible(find.byKey(const Key('workshop_tab_1')));
      await tester.tap(find.byKey(const Key('workshop_tab_1')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('reveal_buffs')));
      await tester.tap(find.byKey(const Key('reveal_buffs')));
      await tester.pumpAndSettle();
      final choice = find.byKey(Key('buy_buff_${shop.draft.first.name}'));
      await tester.ensureVisible(choice);
      await tester.tap(choice);
      await tester.pumpAndSettle();
      expect(shop.preparedBuffs.length, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      shop.dispose();
    });
  }

  testWidgets(
    'Live match applies snapshot, banks once and retry keeps only gear',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        ProgressionService.storageKey: jsonEncode({
          'coins': 0,
          'levels': {'pen': 3, 'armor': 3, 'boots': 3},
          'equipped': ['pen', 'armor', 'boots'],
          'buffs': ['vitality', 'reflex'],
        }),
      });
      final shop = ProgressionService();
      final game = HuitDeadlineGame(selectedClass: hero, progression: shop);
      await tester.pumpWidget(MaterialApp(home: GameWidget(game: game)));
      await waitForGame(tester, game);
      game.pauseEngine();
      expect(game.player!.maxHp, 150);
      expect(game.player!.dashCooldownTotal, 7);
      expect(game.player!.damageMultiplier, closeTo(1.416, .0001));
      expect(shop.preparedBuffs, isEmpty);
      expect(game.player!.applyRunUpgrade(RunUpgrade.reflex), isTrue);
      expect(game.player!.dashCooldownTotal, 6);
      game.addCoinsAndScore(coins: 30, scoreBonus: 50);
      game.triggerGameOver();
      await game.banking;
      game.triggerGameOver();
      await game.bankCoins();
      expect(shop.coins, 30);
      game.addCoinsAndScore(coins: 100, scoreBonus: 50);
      expect(game.coinCount, 30);
      game.resetGame();
      await tester.pump();
      await tester.runAsync(() => game.ready());
      expect(game.player!.maxHp, 130);
      expect(game.player!.dashCooldownTotal, 8);
      expect(game.player!.runUpgrade, isNull);
      game.addCoinsAndScore(coins: 10, scoreBonus: 50);
      await game.bankCoins();
      expect(shop.coins, 40);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Quick boss cannot farm permanent currency or consume paid buffs',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        ProgressionService.storageKey: jsonEncode({
          'coins': 60,
          'buffs': ['focus'],
        }),
      });
      final shop = ProgressionService();
      final game = HuitDeadlineGame(
        selectedClass: hero,
        progression: shop,
        quickBossTest: true,
      );
      await tester.pumpWidget(MaterialApp(home: GameWidget(game: game)));
      await waitForGame(tester, game);
      game.pauseEngine();
      expect(game.loadout.buffs, isEmpty);
      game.addCoinsAndScore(coins: 150, scoreBonus: 1500);
      game.triggerVictory();
      await game.banking;
      expect(shop.coins, 60);
      expect(shop.preparedBuffs, [RunUpgrade.focus]);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

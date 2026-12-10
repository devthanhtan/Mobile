import 'dart:convert';

import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huit_deadline/game/huit_game.dart';
import 'package:huit_deadline/models/player_class.dart';
import 'package:huit_deadline/models/progression.dart';
import 'package:huit_deadline/services/progression_service.dart';
import 'package:huit_deadline/services/control_settings_service.dart';
import 'package:huit_deadline/services/adventure_service.dart';
import 'package:huit_deadline/ui/widgets/workshop_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'performance_regression_test.dart' show waitForGame;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final hero = PlayerClassInfo.getByType(PlayerClassType.it);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    ControlSettingsService.useForTesting(ControlSettingsService());
    await ControlSettingsService.instance.init();
    AdventureService.useForTesting(AdventureService());
    await AdventureService.instance.init();
  });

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

  test(
    'Unused shop cards refund once without touching gear or banked runs',
    () async {
      SharedPreferences.setMockInitialValues({
        ProgressionService.storageKey: jsonEncode({
          'inventoryVersion': 2,
          'coins': 100,
          'trainingPoints': 4,
          'levels': {'pen': 2},
          'equipmentOwners': {'pen': 'food'},
          'trainingPerks': ['scholarship'],
          'perkOwners': {'scholarship': 'eco'},
          'runs': {'earned': 30},
          'buffStock': {'focus': 2, 'splitShot': 1},
          'buffLoadouts': {
            'it': ['focus'],
            'food': ['splitShot'],
          },
          'draft': ['vitality', 'reflex', 'agility'],
          'draftPrice': 50,
        }),
      });
      final shop = ProgressionService();
      await shop.init();
      expect(shop.coins, 250);
      expect(shop.trainingPoints, 4);
      expect(shop.level(Equipment.pen), 2);
      expect(shop.equipmentOwner(Equipment.pen), PlayerClassType.food);
      expect(shop.perkOwner(TrainingPerk.scholarship), PlayerClassType.eco);
      for (final hero in PlayerClassType.values) {
        expect((await shop.beginMatch(hero: hero)).buffs, isEmpty);
      }
      final reloaded = ProgressionService();
      await reloaded.init();
      await reloaded.bankRun('earned', 30);
      expect(reloaded.coins, 250);
      final prefs = await SharedPreferences.getInstance();
      final record = jsonDecode(
        prefs.getString(ProgressionService.storageKey)!,
      );
      expect(record['inventoryVersion'], 3);
      for (final key in [
        'buffs',
        'buffStock',
        'buffLoadouts',
        'draft',
        'draftPrice',
      ]) {
        expect(record.containsKey(key), isFalse);
      }
    },
  );

  test(
    'Failed card refund remains retryable and cannot credit twice',
    () async {
      SharedPreferences.setMockInitialValues({
        ProgressionService.storageKey: jsonEncode({
          'inventoryVersion': 2,
          'coins': 10,
          'buffStock': {'focus': 2},
        }),
      });
      final failed = ProgressionService(saveRecord: (_) async => false);
      await failed.init();
      expect(failed.coins, 10);
      expect(failed.lastError, isNotNull);
      expect((await failed.beginMatch()).buffs, isEmpty);
      final retry = ProgressionService();
      await retry.init();
      expect(retry.coins, 110);
      final reload = ProgressionService();
      await reload.init();
      expect(reload.coins, 110);
    },
  );

  test(
    'Insufficient funds and corrupt saves do not mint currency or items',
    () async {
      SharedPreferences.setMockInitialValues({
        ProgressionService.storageKey: '{broken',
      });
      final shop = ProgressionService();
      await shop.init();
      expect(shop.coins, 0);
      expect(await shop.toggleEquipment(Equipment.armor), isFalse);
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
    testWidgets(
      'Shop and inventory keep gear and training items without card sales at $size',
      (tester) async {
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
        expect(find.byKey(const Key('equip_pen')), findsNothing);
        await tester.ensureVisible(find.byKey(const Key('workshop_tab_1')));
        await tester.tap(find.byKey(const Key('workshop_tab_1')));
        await tester.pumpAndSettle();
        expect(find.text('Thẻ hỗ trợ'), findsNothing);
        expect(find.byKey(const Key('reveal_buffs')), findsNothing);
        expect(find.text(TrainingPerk.scholarship.title), findsOneWidget);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: WorkshopDialog(
                key: const ValueKey('inventory'),
                hero: hero,
                service: shop,
                inventory: true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(const Key('equip_pen')));
        await tester.tap(find.byKey(const Key('equip_pen')));
        await tester.pumpAndSettle();
        expect(shop.equipped(Equipment.pen), isTrue);
        await tester.tap(find.byKey(const Key('workshop_tab_1')));
        await tester.pumpAndSettle();
        expect(find.text('Thẻ hỗ trợ'), findsNothing);
        expect(find.text(TrainingPerk.scholarship.title), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        shop.dispose();
      },
    );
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
      expect(game.player!.maxHp, 130);
      expect(game.player!.dashCooldownTotal, 8);
      expect(game.player!.damageMultiplier, closeTo(1.416, .0001));
      expect(game.loadout.buffs, isEmpty);
      expect(game.player!.applyRunUpgrade(RunUpgrade.reflex), isTrue);
      expect(game.player!.dashCooldownTotal, 7);
      game.addCoinsAndScore(coins: 30, scoreBonus: 50);
      game.triggerGameOver();
      await game.banking;
      game.triggerGameOver();
      await game.bankCoins();
      expect(shop.coins, 130);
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
      expect(shop.coins, 140);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

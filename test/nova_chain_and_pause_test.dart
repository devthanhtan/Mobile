import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huit_deadline/components/enemy_component.dart';
import 'package:huit_deadline/game/huit_game.dart';
import 'package:huit_deadline/models/player_class.dart';
import 'package:huit_deadline/models/run_features.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _waitUntilMounted(WidgetTester tester, HuitDeadlineGame game) async {
  for (int i = 0; i < 40 && game.player?.isMounted != true; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 20));
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'NovaBurst chain reaction kills clustered enemies without RangeError',
    (tester) async {
      final game = HuitDeadlineGame(
        selectedClass: PlayerClassInfo.getByType(PlayerClassType.it),
        runMode: RunMode.sandbox,
      );
      await tester.pumpWidget(MaterialApp(home: GameWidget(game: game)));
      await _waitUntilMounted(tester, game);
      expect(game.player?.isMounted, isTrue);

      game.player!.applyRunUpgrade(RunUpgrade.novaBurst);

      // Đặt 6 quái yếu sát nhau để kích hoạt nổ dây chuyền liên hoàn
      final spawned = <EnemyComponent>[];
      for (int i = 0; i < 6; i++) {
        final enemy = EnemyComponent(
          position: Vector2(640 + i * 18.0, 640),
          type: NormalEnemyType.email,
        );
        spawned.add(enemy);
        game.world.add(enemy);
      }
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump(const Duration(milliseconds: 40));
      for (final e in spawned) {
        e.hp = 5.0; // Đảm bảo 1 vụ nổ (14 ST) giết ngay quái kế bên -> nổ dây chuyền
      }

      // Hạ con quái đầu tiên -> kích hoạt chuỗi nổ liên hoàn không được phép văng RangeError
      spawned.first.takeDamage(10.0, Vector2(1, 0));
      await tester.pump(const Duration(milliseconds: 40));

      expect(spawned.every((e) => e.isDead), isTrue);
      expect(game.enemies.isEmpty, isTrue);
      expect(game.killCount, greaterThanOrEqualTo(6));
    },
  );

  testWidgets(
    'Overlapping pause reasons always resume cleanly when all overlays close',
    (tester) async {
      final game = HuitDeadlineGame(
        selectedClass: PlayerClassInfo.getByType(PlayerClassType.food),
        runMode: RunMode.standard,
      );
      await tester.pumpWidget(MaterialApp(home: GameWidget(game: game)));
      await _waitUntilMounted(tester, game);

      game.addPauseReason('boss_dialogue');
      game.addPauseReason('settings');
      expect(game.isPausedByUi, isTrue);
      expect(game.paused, isTrue);

      // Đóng sai thứ tự vẫn giữ tạm dừng cho đến khi lớp cuối cùng đóng
      game.removePauseReason('boss_dialogue');
      expect(game.isPausedByUi, isTrue);
      expect(game.paused, isTrue);

      game.removePauseReason('settings');
      expect(game.isPausedByUi, isFalse);
      expect(game.paused, isFalse);
    },
  );
}

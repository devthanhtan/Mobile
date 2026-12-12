import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huit_deadline/game/lobby_game.dart';
import 'package:huit_deadline/main.dart';
import 'package:huit_deadline/models/player_class.dart';
import 'package:huit_deadline/models/stage_info.dart';
import 'package:huit_deadline/services/audio_settings_service.dart';
import 'package:huit_deadline/services/stage_progress_service.dart';
import 'package:huit_deadline/ui/game_screen.dart';
import 'package:huit_deadline/ui/main_menu_screen.dart';
import 'package:huit_deadline/ui/splash_screen.dart';
import 'package:huit_deadline/ui/cutscene_screen.dart';
import 'package:huit_deadline/ui/widgets/audio_settings_dialog.dart';
import 'package:huit_deadline/ui/widgets/game_help_dialog.dart';
import 'package:huit_deadline/ui/widgets/stage_map_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:huit_deadline/services/progression_service.dart';
import 'package:huit_deadline/services/control_settings_service.dart';
import 'package:huit_deadline/services/adventure_service.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({CutsceneScreen.introSeenKey: true});
    await AudioSettingsService.instance.init();
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({CutsceneScreen.introSeenKey: true});
    ProgressionService.useForTesting(ProgressionService());
    await ProgressionService.instance.init();
    ControlSettingsService.useForTesting(ControlSettingsService());
    await ControlSettingsService.instance.init();
    AdventureService.useForTesting(AdventureService());
    await AdventureService.instance.init();
  });
  for (final inMatch in [false, true]) {
    testWidgets(
      'Settings returns ${inMatch ? 'match and lobby' : 'lobby'} to initial Play screen and clears routes',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          CutsceneScreen.introSeenKey: true,
          GameHelpDialog.seenKey: true,
        });
        tester.view.physicalSize = const Size(854, 400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(const HuitDeadlineApp());
        await _playAndWaitForLobby(tester);
        final lobby =
            tester
                    .widget<GameWidget>(
                      find.byWidgetPredicate((widget) => widget is GameWidget),
                    )
                    .game
                as FlameGame;
        if (inMatch) {
          await tester.tap(find.byKey(const Key('lobby_stage_map_button')));
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(const Key('enter_selected_stage_button')),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));
          expect(find.byType(GameScreen), findsOneWidget);
        }
        final previousGame =
            tester
                    .widget<GameWidget>(
                      find.byWidgetPredicate((widget) => widget is GameWidget),
                    )
                    .game
                as FlameGame;
        await _waitForReady(tester, previousGame);
        if (inMatch) {
          await tester.tap(find.byKey(const Key('game_pause_button')));
          await tester.pump();
          await tester.tap(find.byKey(const Key('pause_settings_button')));
        } else {
          await tester.tap(find.byKey(const Key('lobby_audio_settings_button')));
        }
        await tester.pumpAndSettle();
        expect(previousGame.paused, isTrue);
        await tester.tap(find.byKey(const Key('settings_home_button')));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.byKey(const Key('confirm_home')));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pumpAndSettle();
        expect(find.byType(SplashScreen), findsOneWidget);
        expect(find.byType(MainMenuScreen, skipOffstage: false), findsNothing);
        expect(find.byType(GameScreen, skipOffstage: false), findsNothing);
        expect(
          Navigator.of(tester.element(find.byType(SplashScreen))).canPop(),
          isFalse,
        );
        expect(lobby.isRemoved, isTrue);
        expect(previousGame.isRemoved, isTrue);
        expect(lobby.paused, isTrue);
        expect(previousGame.paused, isTrue);
        await _playAndWaitForLobby(tester);
        expect(find.byType(MainMenuScreen), findsOneWidget);
        expect(find.byType(GameHelpDialog), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'Android Exit calls SystemNavigator.pop once and retains audio preferences',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      SharedPreferences.setMockInitialValues({
        CutsceneScreen.introSeenKey: true,
        GameHelpDialog.seenKey: true,
      });
      final calls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          calls.add(call.method);
          return null;
        },
      );
      addTearDown(() async {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
        AudioSettingsService.instance.didChangeAppLifecycleState(
          AppLifecycleState.resumed,
        );
        await AudioSettingsService.instance.prepareSfx();
      });
      tester.view.physicalSize = const Size(854, 400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const HuitDeadlineApp());
      await _waitForHome(tester);
      await tester.tap(find.byKey(const Key('splash_audio_settings_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settings_home_button')), findsNothing);
      final audio = AudioSettingsService.instance;
      final musicEnabled = audio.musicEnabled;
      final sfxEnabled = audio.sfxEnabled;
      await tester.tap(find.byKey(const Key('settings_exit_button')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const Key('confirm_exit')));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pumpAndSettle();
      expect(
        calls.where((method) => method == 'SystemNavigator.pop').length,
        1,
      );
      expect(audio.musicEnabled, musicEnabled);
      expect(audio.sfxEnabled, sfxEnabled);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Settings navigation fits small screens with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => AudioSettingsDialog.show(context),
              child: const Text('Settings'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('settings_home_button')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(
      find.byKey(const Key('close_audio_settings_button')),
    );
    await tester.tap(find.byKey(const Key('close_audio_settings_button')));
    await tester.pumpAndSettle();
  });

  for (final completeGuide in [false, true]) {
    testWidgets(
      'First Play shows help once, persists after ${completeGuide ? "completion" : "close"} and skips it after reopening',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          CutsceneScreen.introSeenKey: true,
        });
        tester.view.physicalSize = const Size(854, 400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            home: const SplashScreen(),
            routes: {'/start': (_) => const SplashScreen()},
          ),
        );
        expect(find.byKey(const Key('splash_help_button')), findsNothing);
        await tester.tap(find.byKey(const Key('splash_play_button')));
        await tester.pumpAndSettle();
        expect(find.byType(GameHelpDialog), findsOneWidget);
        expect(find.byType(MainMenuScreen), findsNothing);
        expect(find.text('HƯỚNG DẪN 1/4'), findsOneWidget);
        await tester.tap(find.byKey(const Key('help_next')));
        await tester.pumpAndSettle();
        expect(find.text('HƯỚNG DẪN 2/4'), findsOneWidget);
        await tester.tap(find.byKey(const Key('help_previous')));
        await tester.pumpAndSettle();
        expect(find.text('HƯỚNG DẪN 1/4'), findsOneWidget);
        if (completeGuide) {
          for (var step = 0; step < 3; step++) {
            await tester.tap(find.byKey(const Key('help_next')));
            await tester.pumpAndSettle();
          }
          await tester.tap(find.byKey(const Key('help_next')));
        } else {
          await tester.tap(find.byKey(const Key('help_close')));
        }
        await _waitForLobby(tester);
        expect(find.byType(GameHelpDialog), findsNothing);
        expect(find.byType(MainMenuScreen), findsOneWidget);
        expect(
          (await SharedPreferences.getInstance()).getBool(
            GameHelpDialog.seenKey,
          ),
          isTrue,
        );
        Navigator.of(tester.element(find.byType(MainMenuScreen)))
            .pushNamedAndRemoveUntil('/start', (_) => false);
        await tester.pump();
        await _waitForHome(tester);
        await tester.tap(find.byKey(const Key('splash_play_button')));
        await _waitForLobby(tester);
        expect(find.byType(GameHelpDialog), findsNothing);
        // A fresh widget tree represents the next app launch; storage is retained.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(const MaterialApp(home: SplashScreen()));
        await tester.tap(find.byKey(const Key('splash_play_button')));
        await _waitForLobby(tester);
        expect(find.byType(GameHelpDialog), findsNothing);
        // The internal ? still allows experienced players to replay the guide.
        await tester.tap(find.byKey(const Key('lobby_help_button')));
        await tester.pumpAndSettle();
        expect(find.text('HƯỚNG DẪN 1/4'), findsOneWidget);
        await tester.tap(find.byKey(const Key('help_close')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'Help fits small screens, supports all pages, and closing does not mark completed',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        CutsceneScreen.introSeenKey: true,
      });
      tester.view.physicalSize = const Size(320, 320);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      bool? result;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await GameHelpDialog.show(context);
                },
                child: const Text('Help'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Help'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byKey(const Key('help_next')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      await tester.tap(find.byKey(const Key('help_close')));
      await tester.pumpAndSettle();
      expect(result, isFalse);
      expect(
        (await SharedPreferences.getInstance()).getBool(GameHelpDialog.seenKey),
        isNot(true),
      );
    },
  );

  testWidgets(
    'Splash has 1 Play button + Audio Settings, enters walkable Lobby, and Portal opens 1-1..1-4 Stage Map',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        CutsceneScreen.introSeenKey: true,
      });
      tester.view.physicalSize = const Size(854, 400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const HuitDeadlineApp());
      await _waitForHome(tester);

      expect(find.byType(SplashScreen), findsOneWidget);
      final playBtn = find.byKey(const Key('splash_play_button'));
      final audioBtn = find.byKey(const Key('splash_audio_settings_button'));
      expect(playBtn, findsOneWidget);
      expect(audioBtn, findsOneWidget);

      // Mở Cài đặt âm thanh ở góc phải màn hình chờ
      await tester.tap(audioBtn);
      await tester.pumpAndSettle();
      expect(find.byType(AudioSettingsDialog), findsOneWidget);

      // Tắt nhạc nền và kiểm tra trạng thái
      final bgmSwitch = find.byKey(const Key('bgm_toggle_switch'));
      await tester.tap(bgmSwitch);
      await tester.pump();
      expect(AudioSettingsService.instance.musicEnabled, isFalse);

      // Kéo giảm âm lượng hiệu ứng SFX
      final sfxSlider = find.byKey(const Key('sfx_volume_slider'));
      await tester.drag(sfxSlider, const Offset(-80, 0));
      await tester.pump();
      expect(AudioSettingsService.instance.sfxVolume, lessThan(0.85));

      await tester.tap(find.byKey(const Key('close_audio_settings_button')));
      await tester.pumpAndSettle();

      // Nhấn nút CHƠI để vào Sảnh chờ có thể di chuyển
      await tester.tap(playBtn);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(GameHelpDialog), findsOneWidget);
      for (var step = 0; step < 4; step++) {
        await tester.tap(find.byKey(const Key('help_next')));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(
        (await SharedPreferences.getInstance()).getBool(GameHelpDialog.seenKey),
        isTrue,
      );
      for (
        var i = 0;
        i < 20 && find.byType(MainMenuScreen).evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.byType(MainMenuScreen), findsOneWidget);
      expect(find.byKey(const Key('lobby_interact_button')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Walkable Lobby switches hero near teammate spot and opens 1-1..1-4 Stage Map at Portal',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        CutsceneScreen.introSeenKey: true,
      });
      tester.view.physicalSize = const Size(854, 400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late LobbyGame lobbyGame;
      final openCount = <int>[];
      lobbyGame = LobbyGame(onPortalEntered: () => openCount.add(1));

      await tester.pumpWidget(
        MaterialApp(home: MainMenuScreen(lobbyGameOverride: lobbyGame)),
      );

      for (int i = 0; i < 60; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump(const Duration(milliseconds: 16));
        if (lobbyGame.lobbyPlayer != null && lobbyGame.lobbyPlayer!.isMounted) {
          break;
        }
      }
      expect(lobbyGame.lobbyPlayer, isNotNull);

      // Di chuyển tới chỗ đồng đội Thực Phẩm và đổi nhân vật
      final foodSpot = LobbyGame.heroSpotPositions[PlayerClassType.food]!;
      lobbyGame.lobbyPlayer!.position.setFrom(foodSpot + Vector2(20, 0));
      await tester.pump(const Duration(milliseconds: 30));
      expect(
        lobbyGame.nearbyInteractionNotifier.value.hero?.type,
        equals(PlayerClassType.food),
      );

      await tester.tap(find.byKey(const Key('lobby_interact_button')));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
      expect(lobbyGame.selectedClass.type, equals(PlayerClassType.food));

      // Di chuyển tới cổng vào màn ở trên cùng
      lobbyGame.lobbyPlayer!.position.setFrom(LobbyGame.portalPosition);
      await tester.pump(const Duration(milliseconds: 30));
      expect(lobbyGame.nearbyInteractionNotifier.value.isPortal, isTrue);
      expect(openCount.length, equals(1));
    },
  );

  testWidgets(
    'StageMapDialog locks unreached stages and unlocks 1-2 after completing 1-1',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        CutsceneScreen.introSeenKey: true,
      });
      await StageProgressService.instance.resetProgressForTest(
        unlockedMaxIndex: 0,
      );
      tester.view.physicalSize = const Size(854, 400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () async {
                    final picked = await StageMapDialog.show(
                      context,
                      selectedClass: PlayerClassInfo.getByType(
                        PlayerClassType.it,
                      ),
                      initialStage: StageInfo.defaultStage,
                    );
                    if (picked != null && context.mounted) {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => GameScreen(
                            selectedClass: PlayerClassInfo.getByType(
                              PlayerClassType.it,
                            ),
                            selectedStage: picked,
                          ),
                        ),
                      );
                    }
                  },
                  child: const Text('OPEN MAP'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('OPEN MAP'));
      await tester.pumpAndSettle();

      expect(find.byType(StageMapDialog), findsOneWidget);
      expect(find.byKey(const Key('stage_node_1-1')), findsOneWidget);
      expect(find.byKey(const Key('stage_node_1-2')), findsOneWidget);
      expect(find.byKey(const Key('stage_node_1-3')), findsOneWidget);
      expect(find.byKey(const Key('stage_node_1-4')), findsOneWidget);

      // Trước khi thắng 1-1: chọn 1-2 sẽ bị khóa
      await tester.tap(find.byKey(const Key('stage_node_1-2')));
      await tester.pumpAndSettle();
      expect(find.text('ĐANG KHÓA'), findsOneWidget);
      expect(find.textContaining('Cần hoàn thành Màn 1-1'), findsOneWidget);

      // Sau khi hoàn thành Màn 1-1: Màn 1-2 tự động mở khóa, 1-3 vẫn khóa
      await StageProgressService.instance.markStageCompleted(
        StageInfo.availableStages[0],
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('CHIẾN 1-2'), findsOneWidget);

      await tester.tap(find.byKey(const Key('enter_selected_stage_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(GameScreen), findsOneWidget);
      expect(find.textContaining('1-2'), findsOneWidget);
      expect(find.textContaining('02:00'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

Future<void> _waitForReady(WidgetTester tester, FlameGame game) async {
  for (var i = 0; i < 60 && !game.isMounted; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 16));
  }
  expect(game.isMounted, isTrue);
  await tester.runAsync(() => game.ready());
}

Future<void> _playAndWaitForLobby(WidgetTester tester) async {
  await _waitForHome(tester);
  await tester.tap(find.byKey(const Key('splash_play_button')));
  for (
    var i = 0;
    i < 100 &&
        find.byType(GameHelpDialog).evaluate().isEmpty &&
        find.byType(MainMenuScreen).evaluate().isEmpty;
    i++
  ) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 16));
  }
  if (find.byType(GameHelpDialog).evaluate().isNotEmpty) {
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const Key('help_close')));
  }
  await _waitForLobby(tester);
}

Future<void> _waitForLobby(WidgetTester tester) async {
  for (
    var i = 0;
    i < 50 && find.byType(MainMenuScreen).evaluate().isEmpty;
    i++
  ) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(find.byType(MainMenuScreen), findsOneWidget);
  final game =
      tester
              .widget<GameWidget>(
                find.byWidgetPredicate((widget) => widget is GameWidget),
              )
              .game
          as FlameGame;
  await _waitForReady(tester, game);
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _waitForHome(WidgetTester tester) async {
  for (var i = 0; i < 150; i++) {
    if (find.byKey(const Key('splash_play_button')).evaluate().isNotEmpty) {
      await tester.pump(const Duration(milliseconds: 400));
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 16));
  }
  fail('Startup did not reveal Play');
}

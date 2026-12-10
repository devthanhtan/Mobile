import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huit_deadline/constants.dart';
import 'package:huit_deadline/main.dart';
import 'package:huit_deadline/services/audio_settings_service.dart';
import 'package:huit_deadline/services/progression_service.dart';
import 'package:huit_deadline/services/control_settings_service.dart';
import 'package:huit_deadline/services/adventure_service.dart';
import 'package:huit_deadline/ui/splash_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Hold a real image read: progress must wait for data, not a timer.
class ControlledStartupAssets extends CachingAssetBundle {
  final reached = Completer<void>();
  final release = Completer<void>();
  bool failOnce;
  ControlledStartupAssets({this.failOnce = false});

  @override
  Future<ByteData> load(String key) async {
    if (key == GameConstants.lobbyBgAsset) {
      if (!reached.isCompleted) reached.complete();
      await release.future;
      if (failOnce) {
        failOnce = false;
        throw StateError('Simulated image read failure');
      }
    }
    return rootBundle.load(key);
  }
}

Future<void> waitForStartup(WidgetTester tester, bool Function() ready) async {
  for (var i = 0; i < 150; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 16));
    if (ready()) return;
  }
  fail(
    'Startup did not reach expected UI state: ${tester.widgetList<Text>(find.byType(Text)).map((w) => w.data).toList()}',
  );
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await AudioSettingsService.instance.init();
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({
      ProgressionService.storageKey: jsonEncode({'coins': 177}),
    });
    ProgressionService.useForTesting(ProgressionService());
    await ProgressionService.instance.init();
    ControlSettingsService.useForTesting(ControlSettingsService());
    await ControlSettingsService.instance.init();
    AdventureService.useForTesting(AdventureService());
    await AdventureService.instance.init();
  });

  for (final size in [
    const Size(640, 360),
    const Size(854, 400),
    const Size(820, 360),
  ]) {
    testWidgets('Real loading progress and HUIT home fit $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final assets = ControlledStartupAssets();
      await tester.pumpWidget(
        DefaultAssetBundle(bundle: assets, child: const HuitDeadlineApp()),
      );
      await waitForStartup(tester, () => assets.reached.isCompleted);
      expect(find.byKey(const Key('startup_loading_panel')), findsOneWidget);
      expect(find.byKey(const Key('splash_play_button')), findsNothing);
      expect(
        find.byKey(const Key('splash_audio_settings_button')),
        findsNothing,
      );
      final bar = tester.widget<LinearProgressIndicator>(
        find.byKey(const Key('startup_progress_bar')),
      );
      expect(bar.value, allOf(greaterThan(0), lessThan(1)));
      await tester.pump(const Duration(seconds: 3));
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byKey(const Key('startup_progress_bar')),
            )
            .value,
        bar.value,
      );
      expect(find.byKey(const Key('splash_play_button')), findsNothing);
      expect(
        tester.getRect(find.byKey(const Key('startup_loading_panel'))).bottom,
        lessThanOrEqualTo(size.height),
      );

      assets.release.complete();
      await waitForStartup(
        tester,
        () => find.byKey(const Key('splash_play_button')).evaluate().isNotEmpty,
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const Key('startup_loading_panel')), findsNothing);
      expect(find.byKey(const Key('splash_play_button')), findsOneWidget);
      expect(find.byKey(const Key('splash_help_button')), findsNothing);
      expect(
        find.byKey(const Key('splash_audio_settings_button')),
        findsOneWidget,
      );
      final button = tester.getRect(
        find.byKey(const Key('splash_play_button')),
      );
      // Lowest hero pixel measured in approved 1672x941 artwork, after BoxFit.cover.
      final scale = size.width / 1672;
      final heroBottom = 618 * scale - (941 * scale - size.height) / 2;
      expect(button.top - heroBottom, greaterThan(12));
      expect(ProgressionService.instance.coins, 177);
      final image = tester.widgetList<Image>(find.byType(Image)).where((image) {
        return image.image is AssetImage &&
            (image.image as AssetImage).assetName ==
                GameConstants.splashBgAsset;
      });
      expect(image.length, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('Failed resource stays on loading and retry reaches home', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(820, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final assets = ControlledStartupAssets(failOnce: true);
    await tester.pumpWidget(
      DefaultAssetBundle(bundle: assets, child: const HuitDeadlineApp()),
    );
    await waitForStartup(tester, () => assets.reached.isCompleted);
    assets.release.complete();
    await waitForStartup(
      tester,
      () => find.byKey(const Key('startup_retry_button')).evaluate().isNotEmpty,
    );
    expect(find.byKey(const Key('splash_play_button')), findsNothing);
    await tester.tap(find.byKey(const Key('startup_retry_button')));
    await waitForStartup(
      tester,
      () => find.byKey(const Key('splash_play_button')).evaluate().isNotEmpty,
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('startup_retry_button')), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Returning to /start shows home without loading again', (
    tester,
  ) async {
    final assets = ControlledStartupAssets();
    assets.release.complete();
    await tester.pumpWidget(
      DefaultAssetBundle(bundle: assets, child: const HuitDeadlineApp()),
    );
    await waitForStartup(
      tester,
      () => find.byKey(const Key('splash_play_button')).evaluate().isNotEmpty,
    );
    await tester.pump(const Duration(milliseconds: 400));
    final context = tester.element(find.byType(SplashScreen));
    Navigator.of(context).pushNamedAndRemoveUntil('/start', (_) => false);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('startup_loading_panel')), findsNothing);
    expect(find.byKey(const Key('splash_play_button')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Removing loading screen during a read does not setState after dispose',
    (tester) async {
      final assets = ControlledStartupAssets();
      await tester.pumpWidget(
        DefaultAssetBundle(bundle: assets, child: const HuitDeadlineApp()),
      );
      await waitForStartup(tester, () => assets.reached.isCompleted);
      await tester.pumpWidget(const SizedBox.shrink());
      assets.release.complete();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );
}

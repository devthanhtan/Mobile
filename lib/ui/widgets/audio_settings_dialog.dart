import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../constants.dart';
import '../../services/audio_settings_service.dart';

enum SettingsAction { home, exit }

/// Shared settings: sound controls and explicit navigation actions.
class AudioSettingsDialog extends StatelessWidget {
  final bool showReturnToStart;
  const AudioSettingsDialog({super.key, this.showReturnToStart = true});

  static Future<SettingsAction?> show(
    BuildContext context, {
    bool showReturnToStart = true,
  }) async {
    final navigator = Navigator.of(context, rootNavigator: true);
    final action = await showDialog<SettingsAction>(
      context: context,
      builder: (_) => AudioSettingsDialog(showReturnToStart: showReturnToStart),
    );
    if (action == SettingsAction.home && navigator.mounted) {
      navigator.pushNamedAndRemoveUntil('/start', (_) => false);
    } else if (action == SettingsAction.exit) {
      await AudioSettingsService.instance.suspendForExit();
      await SystemNavigator.pop();
    }
    return action;
  }

  @override
  Widget build(BuildContext context) {
    final audio = AudioSettingsService.instance;
    return Dialog(
      backgroundColor: GameConstants.cardColor,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: GameConstants.cardBorderColor, width: 2),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          child: ListenableBuilder(
            listenable: audio,
            builder: (context, _) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.tune_rounded,
                      color: GameConstants.accentColor,
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'CÀI ĐẶT',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                          letterSpacing: .6,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const Key('close_audio_settings_button'),
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close, color: Colors.white70),
                      tooltip: 'Đóng',
                    ),
                  ],
                ),
                const Divider(color: Colors.white12, height: 14),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final sound = _soundControls(audio);
                    final actions = _actions(context);
                    if (constraints.maxWidth >= 520) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 3, child: sound),
                          const SizedBox(width: 16),
                          Expanded(flex: 2, child: actions),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [sound, const SizedBox(height: 14), actions],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _soundControls(AudioSettingsService audio) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      _AudioChannelControl(
        switchKey: const Key('bgm_toggle_switch'),
        sliderKey: const Key('bgm_volume_slider'),
        icon: audio.musicEnabled
            ? Icons.music_note_rounded
            : Icons.music_off_rounded,
        label: 'Nhạc nền',
        enabled: audio.musicEnabled,
        volume: audio.musicVolume,
        accentColor: GameConstants.accentColor,
        onToggle: audio.setMusicEnabled,
        onVolumeChanged: audio.setMusicVolume,
      ),
      const SizedBox(height: 10),
      _AudioChannelControl(
        switchKey: const Key('sfx_toggle_switch'),
        sliderKey: const Key('sfx_volume_slider'),
        icon: audio.sfxEnabled
            ? Icons.volume_up_rounded
            : Icons.volume_off_rounded,
        label: 'Hiệu ứng âm thanh',
        enabled: audio.sfxEnabled,
        volume: audio.sfxVolume,
        accentColor: GameConstants.dashCyanColor,
        onToggle: audio.setSfxEnabled,
        onVolumeChanged: audio.setSfxVolume,
      ),
    ],
  );

  Widget _actions(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (showReturnToStart) ...[
        OutlinedButton(
          key: const Key('settings_home_button'),
          onPressed: () => Navigator.of(context).pop(SettingsAction.home),
          style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
          child: const Row(
            children: [
              Icon(Icons.home_rounded, size: 20),
              SizedBox(width: 8),
              Expanded(child: Text('Về màn hình đầu')),
            ],
          ),
        ),
        const Text(
          'Rời trận sẽ kết thúc lượt chơi hiện tại.',
          style: TextStyle(color: Colors.white70, fontSize: 11),
        ),
        const SizedBox(height: 8),
      ],
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) ...[
        OutlinedButton(
          key: const Key('settings_exit_button'),
          onPressed: () => Navigator.of(context).pop(SettingsAction.exit),
          style: OutlinedButton.styleFrom(
            foregroundColor: GameConstants.pixelDangerRed,
          ),
          child: const Row(
            children: [
              Icon(Icons.exit_to_app_rounded, size: 20),
              SizedBox(width: 8),
              Expanded(child: Text('Thoát game')),
            ],
          ),
        ),
      ],
    ],
  );
}

class _AudioChannelControl extends StatelessWidget {
  final Key switchKey;
  final Key sliderKey;
  final IconData icon;
  final String label;
  final bool enabled;
  final double volume;
  final Color accentColor;
  final ValueChanged<bool> onToggle;
  final ValueChanged<double> onVolumeChanged;

  const _AudioChannelControl({
    required this.switchKey,
    required this.sliderKey,
    required this.icon,
    required this.label,
    required this.enabled,
    required this.volume,
    required this.accentColor,
    required this.onToggle,
    required this.onVolumeChanged,
  });

  @override
  Widget build(BuildContext context) {
    final pct = (volume * 100).round();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.30),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: enabled ? accentColor.withValues(alpha: 0.4) : Colors.white12,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                icon,
                color: enabled ? accentColor : Colors.white38,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: enabled ? Colors.white : Colors.white54,
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
              ),
              Text(
                enabled ? '$pct%' : 'Tắt',
                style: TextStyle(
                  color: enabled ? accentColor : Colors.white38,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
              const SizedBox(width: 6),
              Switch(
                key: switchKey,
                value: enabled,
                activeThumbColor: accentColor,
                onChanged: onToggle,
              ),
            ],
          ),
          SizedBox(
            height: 28,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: enabled ? accentColor : Colors.white24,
                inactiveTrackColor: Colors.white12,
                thumbColor: enabled ? accentColor : Colors.white38,
                trackHeight: 4,
              ),
              child: Slider(
                key: sliderKey,
                value: volume,
                onChanged: enabled ? onVolumeChanged : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

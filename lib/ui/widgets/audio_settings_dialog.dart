import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../constants.dart';
import '../../services/audio_settings_service.dart';
import '../../services/control_settings_service.dart';
import 'control_settings_dialog.dart';
import 'game_help_dialog.dart';
import 'navigation_dialog.dart';

enum SettingsAction { home, exit, lobby }

class AudioSettingsDialog extends StatefulWidget {
  const AudioSettingsDialog({
    super.key,
    this.showReturnToStart = true,
    this.showReturnToLobby = false,
  });
  final bool showReturnToStart, showReturnToLobby;
  static Future<SettingsAction?> show(
    BuildContext context, {
    bool showReturnToStart = true,
    bool showReturnToLobby = false,
    Future<bool> Function()? beforeNavigation,
  }) async {
    final navigator = Navigator.of(context, rootNavigator: true);
    final action = await showDialog<SettingsAction>(
      context: context,
      builder: (_) => AudioSettingsDialog(
        showReturnToStart: showReturnToStart,
        showReturnToLobby: showReturnToLobby,
      ),
    );
    if (action == null) return null;
    if (beforeNavigation != null && !await beforeNavigation()) return null;
    if (action == SettingsAction.home && navigator.mounted) {
      navigator.pushNamedAndRemoveUntil('/start', (_) => false);
    } else if (action == SettingsAction.exit) {
      await AudioSettingsService.instance.suspendForExit();
      await SystemNavigator.pop();
    }
    return action;
  }

  @override
  State<AudioSettingsDialog> createState() => _AudioSettingsDialogState();
}

class _AudioSettingsDialogState extends State<AudioSettingsDialog> {
  int tab = 0;
  Future<void> leave(SettingsAction action) async {
    final destination = action.name;
    final title = switch (action) {
      SettingsAction.home => 'Về màn hình chính?',
      SettingsAction.exit => 'Thoát game?',
      SettingsAction.lobby => 'Về sảnh chờ?',
    };
    final note = widget.showReturnToLobby
        ? ' Trận đang chơi sẽ được lưu để tiếp tục sau.'
        : '';
    final ok = await confirmGameNavigation(
      context,
      destination: destination,
      title: title,
      message:
          'Bạn có muốn ${switch (action) {
            SettingsAction.home => 'về màn hình chờ có nút Chơi',
            SettingsAction.exit => 'thoát game',
            SettingsAction.lobby => 'về sảnh chờ',
          }} không?$note',
      confirmLabel: switch (action) {
        SettingsAction.home => 'Về màn hình chính',
        SettingsAction.exit => 'Thoát game',
        SettingsAction.lobby => 'Về sảnh chờ',
      },
    );
    if (ok && mounted) Navigator.of(context).pop(action);
  }

  Widget actions() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      if (widget.showReturnToLobby)
        nav('Về sảnh chờ', Icons.meeting_room_rounded, SettingsAction.lobby),
      if (widget.showReturnToStart)
        nav('Màn hình chính', Icons.home_rounded, SettingsAction.home),
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
        nav('Thoát game', Icons.exit_to_app_rounded, SettingsAction.exit),
    ],
  );
  Widget nav(String label, IconData icon, SettingsAction action) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: OutlinedButton.icon(
      key: ValueKey('settings_${action.name}_button'),
      onPressed: () => leave(action),
      style: OutlinedButton.styleFrom(
        foregroundColor: action == SettingsAction.exit
            ? GameConstants.pixelDangerRed
            : Colors.white70,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        alignment: Alignment.centerLeft,
      ),
      icon: Icon(icon, size: 18),
      label: Text(label, style: const TextStyle(fontSize: 11)),
    ),
  );
  Widget tabs({bool vertical = false}) {
    final children = [
      for (var i = 0; i < 2; i++)
        Padding(
          padding: const EdgeInsets.all(3),
          child: TextButton.icon(
            key: ValueKey('settings_tab_$i'),
            onPressed: () => setState(() => tab = i),
            style: TextButton.styleFrom(
              backgroundColor: tab == i
                  ? const Color(0xFF29364C)
                  : Colors.transparent,
              foregroundColor: tab == i
                  ? GameConstants.pixelGold
                  : Colors.white60,
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
            ),
            icon: Icon(
              i == 0 ? Icons.volume_up_rounded : Icons.sports_esports_rounded,
              size: 18,
            ),
            label: Text(
              i == 0 ? 'Âm thanh' : 'Điều khiển',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
          ),
        ),
    ];
    return vertical
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          )
        : Row(children: children.map((w) => Expanded(child: w)).toList());
  }

  Widget controls() => ListenableBuilder(
    listenable: ControlSettingsService.instance,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile.adaptive(
          key: const Key('settings_auto_aim_switch'),
          contentPadding: EdgeInsets.zero,
          activeThumbColor: GameConstants.pixelCyan,
          title: const Text(
            'Ngắm tự động',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          subtitle: const Text(
            'Tắt để kéo nút Bắn và tự chọn hướng.',
            style: TextStyle(fontSize: 12, color: Colors.white60),
          ),
          value: ControlSettingsService.instance.autoAimEnabled,
          onChanged: ControlSettingsService.instance.setAutoAim,
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          key: const Key('open_control_editor'),
          style: FilledButton.styleFrom(
            backgroundColor: GameConstants.pixelGold,
            foregroundColor: GameConstants.pixelInk,
          ),
          onPressed: () => ControlSettingsDialog.show(context),
          icon: const Icon(Icons.open_with_rounded),
          label: const Text('Sắp xếp nút chơi'),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Text(
            'Kéo vị trí, đổi kích thước và đặt chồng nút theo cách bạn quen tay.',
            style: TextStyle(fontSize: 12, color: Colors.white60),
          ),
        ),
        OutlinedButton.icon(
          key: const Key('settings_help_button'),
          style: OutlinedButton.styleFrom(
            foregroundColor: GameConstants.pixelCyan,
          ),
          onPressed: () => GameHelpDialog.show(context),
          icon: const Icon(Icons.help_outline_rounded),
          label: const Text('Xem hướng dẫn chơi'),
        ),
      ],
    ),
  );
  Widget sound() => ListenableBuilder(
    listenable: AudioSettingsService.instance,
    builder: (context, _) {
      final audio = AudioSettingsService.instance;
      return Column(
        children: [
          _AudioChannelControl(
            switchKey: const Key('bgm_toggle_switch'),
            sliderKey: const Key('bgm_volume_slider'),
            icon: Icons.music_note_rounded,
            label: 'Nhạc nền',
            enabled: audio.musicEnabled,
            volume: audio.musicVolume,
            accentColor: GameConstants.pixelGold,
            onToggle: audio.setMusicEnabled,
            onVolumeChanged: audio.setMusicVolume,
          ),
          const SizedBox(height: 12),
          _AudioChannelControl(
            switchKey: const Key('sfx_toggle_switch'),
            sliderKey: const Key('sfx_volume_slider'),
            icon: Icons.volume_up_rounded,
            label: 'Tiếng vũ khí và hiệu ứng',
            enabled: audio.sfxEnabled,
            volume: audio.sfxVolume,
            accentColor: GameConstants.pixelCyan,
            onToggle: audio.setSfxEnabled,
            onVolumeChanged: audio.setSfxVolume,
          ),
        ],
      );
    },
  );
  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: GameConstants.pixelInk,
    insetPadding: const EdgeInsets.all(12),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
      side: const BorderSide(color: GameConstants.pixelCyan, width: 2),
    ),
    child: SizedBox(
      width: 800,
      height: math.min(470, MediaQuery.sizeOf(context).height - 24),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.settings_rounded,
                  color: GameConstants.pixelGold,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'CÀI ĐẶT',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('close_audio_settings_button'),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, color: Colors.white70),
                ),
              ],
            ),
            const Divider(color: Colors.white12, height: 12),
            Expanded(
              child: LayoutBuilder(
                builder: (context, c) {
                  if (c.maxWidth < 550) {
                    return SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          tabs(),
                          const SizedBox(height: 10),
                          tab == 0 ? sound() : controls(),
                          const SizedBox(height: 12),
                          actions(),
                        ],
                      ),
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: 162,
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              tabs(vertical: true),
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child: Divider(color: Colors.white12),
                              ),
                              actions(),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 18),
                      Expanded(
                        child: SingleChildScrollView(
                          child: tab == 0 ? sound() : controls(),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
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

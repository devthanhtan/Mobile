import 'package:flutter/material.dart';

import '../../constants.dart';
import '../../services/control_settings_service.dart';

/// Chỉ dựng trong cài đặt; kéo thả thay đổi bản nháp, Lưu mới ghi xuống máy.
class ControlSettingsDialog extends StatefulWidget {
  const ControlSettingsDialog({super.key});
  static Future<void> show(BuildContext context) => showDialog<void>(
    context: context,
    useSafeArea: false,
    builder: (_) => const ControlSettingsDialog(),
  );
  static IconData icon(TouchControl id) => switch (id) {
    TouchControl.move => Icons.open_with_rounded,
    TouchControl.shoot => Icons.my_location_rounded,
    TouchControl.skill => Icons.auto_awesome_rounded,
    TouchControl.dash => Icons.bolt_rounded,
    TouchControl.weapon => Icons.swap_horiz_rounded,
  };
  @override
  State<ControlSettingsDialog> createState() => _ControlSettingsDialogState();
}

class _ControlSettingsDialogState extends State<ControlSettingsDialog> {
  final settings = ControlSettingsService.instance;
  late Map<TouchControl, ControlPlacement> draft;
  TouchControl selected = TouchControl.move;
  bool saving = false;
  String? error;
  @override
  void initState() {
    super.initState();
    draft = Map.of(settings.layout);
  }

  void _resize(double scale, Size size) {
    final old = settings.rectFor(selected, size, draft: draft);
    final side = selected.baseSize * scale;
    final next = Rect.fromCenter(center: old.center, width: side, height: side);
    setState(() {
      draft[selected] = ControlSettingsService.placement(next, size, scale);
      error = null;
    });
  }

  Future<void> _save(Size size) async {
    setState(() => saving = true);
    final saved = await settings.saveLayout(draft);
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        saving = false;
        error = 'Chưa lưu được. Hãy thử lại.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => Dialog.fullscreen(
    backgroundColor: GameConstants.pixelInk,
    child: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          return Stack(
            children: [
              const Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(painter: _ControlGridPainter()),
                ),
              ),
              for (final id in TouchControl.values)
                Positioned.fromRect(
                  rect: settings.rectFor(id, size, draft: draft),
                  child: GestureDetector(
                    key: ValueKey('edit_control_${id.name}'),
                    onTap: () => setState(() => selected = id),
                    onPanStart: (_) => setState(() {
                      selected = id;
                      error = null;
                    }),
                    onPanUpdate: (details) {
                      final rect = settings.rectFor(id, size, draft: draft);
                      final scale = draft[id]?.scale ?? 1;
                      setState(
                        () => draft[id] = ControlSettingsService.placement(
                          rect.shift(details.delta),
                          size,
                          scale,
                        ),
                      );
                    },
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selected == id
                            ? const Color(0xFF263846)
                            : GameConstants.cardColor,
                        border: Border.all(
                          color: selected == id
                              ? GameConstants.pixelGold
                              : GameConstants.pixelCyan,
                          width: 3,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            ControlSettingsDialog.icon(id),
                            color: GameConstants.pixelCyan,
                            size: 25,
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: FittedBox(
                              child: Text(
                                id == TouchControl.weapon ? 'Đổi VK' : id.title,
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: ColoredBox(
                  color: GameConstants.cardColor,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            IconButton(
                              key: const Key('close_control_editor'),
                              onPressed: saving
                                  ? null
                                  : () => Navigator.of(context).pop(),
                              tooltip: 'Hủy',
                              icon: const Icon(Icons.close_rounded),
                            ),
                            DropdownButton<TouchControl>(
                              key: const Key('control_selector'),
                              value: selected,
                              items: [
                                for (final id in TouchControl.values)
                                  DropdownMenuItem(
                                    value: id,
                                    child: Text(
                                      id.title,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                              ],
                              onChanged: saving
                                  ? null
                                  : (v) => setState(() => selected = v!),
                            ),
                            const SizedBox(width: 8),
                            const Text('Cỡ', style: TextStyle(fontSize: 12)),
                            Expanded(
                              child: Slider(
                                activeColor: GameConstants.pixelCyan,
                                key: const Key('control_size_slider'),
                                min: ControlSettingsService.minScale,
                                max: ControlSettingsService.maxScale,
                                value: draft[selected]?.scale ?? 1,
                                divisions: 12,
                                label:
                                    '${((draft[selected]?.scale ?? 1) * 100).round()}%',
                                onChanged: saving
                                    ? null
                                    : (v) => _resize(v, size),
                              ),
                            ),
                            TextButton(
                              key: const Key('reset_control_layout'),
                              style: TextButton.styleFrom(
                                foregroundColor: GameConstants.pixelGold,
                              ),
                              onPressed: saving
                                  ? null
                                  : () => setState(() {
                                      draft.clear();
                                      error = null;
                                    }),
                              child: const Text(
                                'Mặc định',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                            const SizedBox(width: 4),
                            FilledButton(
                              key: const Key('save_control_layout'),
                              style: FilledButton.styleFrom(
                                backgroundColor: GameConstants.pixelCyan,
                                foregroundColor: GameConstants.pixelInk,
                              ),
                              onPressed: saving ? null : () => _save(size),
                              child: const Text('Lưu'),
                            ),
                          ],
                        ),
                        Text(
                          error ?? 'Kéo nút để đổi vị trí • Chọn nút và chỉnh cỡ • Lưu để áp dụng',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11,
                            color: error == null
                                ? Colors.white70
                                : GameConstants.pixelDangerRed,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _ControlGridPainter extends CustomPainter {
  const _ControlGridPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF24303D)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 32) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 88; y < size.height; y += 32) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_ControlGridPainter oldDelegate) => false;
}

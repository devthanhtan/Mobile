import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../components/honor_aura.dart';
import '../../constants.dart';
import '../../models/player_class.dart';
import '../../models/run_features.dart';
import '../../models/stage_info.dart';
import '../../services/adventure_service.dart';
import '../../services/stage_progress_service.dart';

class AdventureDialog extends StatefulWidget {
  const AdventureDialog({super.key});
  static Future<RunMode?> show(BuildContext context) async {
    await AdventureService.instance.init();
    await StageProgressService.instance.init();
    if (!context.mounted) return null;
    return showDialog<RunMode>(
      context: context,
      builder: (_) => const AdventureDialog(),
    );
  }

  @override
  State<AdventureDialog> createState() => _AdventureDialogState();
}

class _AdventureDialogState extends State<AdventureDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController glow = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  )..repeat();
  final aura = HonorAuraArt();
  int tab = 0;
  @override
  void dispose() {
    glow.dispose();
    super.dispose();
  }

  Widget text(String value, {Color color = Colors.white70, double size = 12}) =>
      Text(
        value,
        style: TextStyle(color: color, fontSize: size),
      );
  Widget badge() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(
        height: 124,
        width: 160,
        child: AnimatedBuilder(
          animation: glow,
          builder: (_, child) => CustomPaint(
            painter: _HonorPreview(aura, glow.value * 7),
            child: child,
          ),
          child: Center(
            child: Image.asset(
              PlayerClassInfo.availableClasses.first.spriteAssetPath,
              height: 68,
              filterQuality: FilterQuality.none,
            ),
          ),
        ),
      ),
      const Text(
        'VINH DỰ HUIT',
        style: TextStyle(
          color: GameConstants.pixelGold,
          fontWeight: FontWeight.bold,
          fontSize: 14,
        ),
      ),
      const SizedBox(height: 6),
      if (AdventureService.instance.unlocked(Achievement.threeClasses))
        SwitchListTile.adaptive(
          key: const Key('honor_cosmetic_switch'),
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: text('Mang hào quang', size: 11),
          value: AdventureService.instance.honorEquipped,
          onChanged: AdventureService.instance.equipHonor,
        )
      else
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: text(
            'Thắng bằng cả ba lớp để nhận huy chương và hào quang.',
            size: 11,
          ),
        ),
    ],
  );
  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: GameConstants.pixelInk,
    insetPadding: const EdgeInsets.all(12),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
      side: const BorderSide(color: GameConstants.pixelGold, width: 2),
    ),
    child: SizedBox(
      width: 860,
      height: math.min(480, MediaQuery.sizeOf(context).height - 24),
      child: ListenableBuilder(
        listenable: Listenable.merge([
          AdventureService.instance,
          StageProgressService.instance,
        ]),
        builder: (context, _) => Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.emoji_events_rounded,
                    color: GameConstants.pixelGold,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'HỒ SƠ SINH VIÊN',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('close_adventure_dialog'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, color: Colors.white70),
                  ),
                ],
              ),
              const Divider(color: Colors.white12, height: 10),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, c) {
                    final narrow = c.maxWidth < 550;
                    final pages = Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            for (var i = 0; i < 3; i++)
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.all(3),
                                  child: TextButton(
                                    key: ValueKey('adventure_tab_$i'),
                                    onPressed: () => setState(() => tab = i),
                                    style: TextButton.styleFrom(
                                      backgroundColor: tab == i
                                          ? const Color(0xFF29364C)
                                          : Colors.transparent,
                                      foregroundColor: tab == i
                                          ? GameConstants.pixelGold
                                          : Colors.white60,
                                    ),
                                    child: Text(
                                      ['Thành tựu', 'Tiến hóa', 'Thử thách'][i],
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: SingleChildScrollView(
                            child: tab == 0
                                ? awards(showBadge: narrow)
                                : tab == 1
                                ? collection()
                                : challenges(),
                          ),
                        ),
                      ],
                    );
                    if (narrow) return pages;
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: 170,
                          child: SingleChildScrollView(child: badge()),
                        ),
                        const SizedBox(width: 18),
                        Expanded(child: pages),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  Widget panel(Widget child, {Color border = Colors.white12}) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFF20283E),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: border),
    ),
    child: child,
  );
  Widget awards({required bool showBadge}) {
    final service = AdventureService.instance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        text(
          '${Achievement.values.where(service.unlocked).length} / ${Achievement.values.length} thành tựu',
          color: GameConstants.pixelGold,
        ),
        const SizedBox(height: 8),
        for (final id in Achievement.values)
          panel(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  service.unlocked(id)
                      ? Icons.military_tech_rounded
                      : Icons.lock_outline_rounded,
                  color: service.unlocked(id)
                      ? GameConstants.pixelGold
                      : Colors.white38,
                  size: 30,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        id.title,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 5),
                      text(id.description, size: 11),
                      if (service.unlocked(id))
                        Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: text(
                            'Đã đạt',
                            color: GameConstants.pixelCyan,
                            size: 10,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            border: service.unlocked(id)
                ? GameConstants.pixelGold.withValues(alpha: .5)
                : Colors.white12,
          ),
        if (showBadge) badge(),
      ],
    );
  }

  Widget collection() {
    final service = AdventureService.instance;
    final active = WeaponEvolution.activeEvolutions;
    final discoveredCount = active
        .where((e) => service.discoveries.contains(e.name))
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        text(
          '$discoveredCount / ${active.length} tiến hóa đã khám phá',
          color: GameConstants.pixelCyan,
        ),
        const SizedBox(height: 8),
        for (final e in active)
          panel(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  service.discoveries.contains(e.name)
                      ? Icons.auto_awesome_rounded
                      : Icons.lock_outline_rounded,
                  color: e.color,
                  size: 26,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.title,
                        style: TextStyle(
                          color: e.color,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 5),
                      text('${e.first.title} + ${e.second.title}', size: 11),
                      const SizedBox(height: 4),
                      text(e.description, size: 10),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget challenges() {
    final progress = StageProgressService.instance;
    final count = StageInfo.availableStages
        .where(progress.isStageCompleted)
        .length;
    final unlocked = progress.campaignCompleted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        text(
          unlocked
              ? 'Đã hoàn thành cả bốn màn. Chọn một thử thách.'
              : 'Hoàn thành đủ bốn màn để mở • $count/4',
          color: GameConstants.pixelGold,
        ),
        const SizedBox(height: 10),
        for (final mode in [RunMode.sandbox, RunMode.resit, RunMode.lightPack])
          panel(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      mode == RunMode.sandbox
                          ? Icons.science_rounded
                          : mode == RunMode.resit
                          ? Icons.timer_rounded
                          : Icons.backpack_outlined,
                      color: mode == RunMode.sandbox
                          ? GameConstants.pixelEmerald
                          : GameConstants.pixelCyan,
                      size: 26,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      mode.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                text(mode.description),
                if (mode != RunMode.sandbox) ...[
                  const SizedBox(height: 8),
                  text(record(mode), size: 10),
                ],
                const SizedBox(height: 10),
                FilledButton(
                  key: ValueKey('challenge_${mode.name}'),
                  onPressed: (unlocked || mode == RunMode.sandbox)
                      ? () => Navigator.of(context).pop(mode)
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: mode == RunMode.sandbox
                        ? GameConstants.pixelEmerald
                        : GameConstants.pixelGold,
                    foregroundColor: GameConstants.pixelInk,
                  ),
                  child: Text(
                    mode == RunMode.sandbox
                        ? 'Vào Phòng Test Buff'
                        : (unlocked ? 'Chọn màn chơi' : 'Chưa mở khóa'),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  String record(RunMode mode) {
    final rows = <String>[];
    for (final stage in StageInfo.availableStages) {
      final r = AdventureService.instance.best(mode, stage.id);
      if (r != null) {
        rows.add(
          '${stage.stageCode}: ${r['score']} điểm • ${(r['seconds'] as num).round()} giây',
        );
      }
    }
    return rows.isEmpty ? 'Chưa có kỷ lục' : rows.join('\n');
  }
}

class _HonorPreview extends CustomPainter {
  final HonorAuraArt art;
  final double time;
  _HonorPreview(this.art, this.time);
  @override
  void paint(Canvas canvas, Size size) =>
      art.draw(canvas, Offset(size.width * .5, size.height * .5), 66, time);
  @override
  bool shouldRepaint(_HonorPreview old) => time != old.time;
}

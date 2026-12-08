import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../constants.dart';
import '../../models/player_class.dart';
import '../../models/progression.dart';
import '../../models/stage_info.dart';
import '../../services/progression_service.dart';
import '../../services/stage_progress_service.dart';

/// Shop, equipped slots and next-match cards share one paused, responsive view.
class WorkshopDialog extends StatefulWidget {
  const WorkshopDialog({super.key, required this.hero, this.service});
  final PlayerClassInfo hero;
  final ProgressionService? service;

  static Future<void> show(BuildContext context, PlayerClassInfo hero) =>
      showDialog<void>(
        context: context,
        builder: (_) => WorkshopDialog(hero: hero),
      );

  @override
  State<WorkshopDialog> createState() => _WorkshopDialogState();
}

class _WorkshopDialogState extends State<WorkshopDialog> {
  late final ProgressionService shop =
      widget.service ?? ProgressionService.instance;
  bool _busy = true;
  int _tab = 0;
  String? _message;
  static const _gold = GameConstants.pixelGold;
  static const _cyan = GameConstants.pixelCyan;

  @override
  void initState() {
    super.initState();
    _busy = !shop.isReady;
    if (_busy) {
      shop.init().then((_) {
        if (mounted) setState(() => _busy = false);
      });
    }
  }

  Future<void> _act(Future<bool> Function() action, String success) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final ok = await action();
    if (mounted) {
      setState(() {
        _busy = false;
        _message = ok
            ? success
            : shop.lastError ?? 'Chưa đủ xu hoặc lựa chọn không còn hợp lệ.';
      });
    }
  }

  String _npcGreetingByProgress() {
    final progress = StageProgressService.instance;
    final stages = StageInfo.availableStages;
    if (progress.isStageCompleted(stages[3])) {
      return 'NPC Cố vấn HUIT: "Chúc mừng đã vượt qua cả học kì! Hãy nâng tối đa trang bị & ĐRL nhé!"';
    }
    if (progress.isStageCompleted(stages[2])) {
      return 'NPC Cố vấn HUIT: "Chỉ còn ải cuối Thi Cuối Kì 1-4! Nhớ đổi Điểm Rèn Luyện lấy đồ xịn!"';
    }
    if (progress.isStageCompleted(stages[1])) {
      return 'NPC Cố vấn HUIT: "Qua Giữa kì rồi! Ải tới là Phòng Lab Bảo vệ Đồ án 1-3, chuẩn bị kỹ nhé!"';
    }
    if (progress.isStageCompleted(stages[0])) {
      return 'NPC Cố vấn HUIT: "Vượt qua Kiểm tra 1-1 rồi! Tiếp theo là Thư viện Thi Giữa kì 1-2!"';
    }
    return 'NPC Cố vấn HUIT: "Mới vào giấc mơ ngày đầu kì hả? Dùng Điểm Cộng & ĐRL nâng cấp nhé!"';
  }

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: GameConstants.cardColor,
    insetPadding: const EdgeInsets.all(12),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: const BorderSide(color: _cyan, width: 2),
    ),
    child: SizedBox(
      width: 850,
      height: math.min(560, MediaQuery.sizeOf(context).height - 24),
      child: ListenableBuilder(
        listenable: shop,
        builder: (context, _) => Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              Row(
                children: [
                  Image.asset(
                    'assets/images/${GameConstants.npcAdvisorPath}',
                    width: 30,
                    height: 30,
                    filterQuality: FilterQuality.none,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'TRUNG TÂM HỖ TRỢ SINH VIÊN',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          _npcGreetingByProgress(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.monetization_on_rounded,
                    color: _gold,
                    size: 18,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${shop.coins} ĐC',
                    key: const Key('wallet_balance'),
                    style: const TextStyle(
                      color: _gold,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Icon(
                    Icons.military_tech_rounded,
                    color: _cyan,
                    size: 18,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '${shop.trainingPoints} ĐRL',
                    key: const Key('training_balance'),
                    style: const TextStyle(
                      color: _cyan,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                  IconButton(
                    key: const Key('workshop_close'),
                    tooltip: 'Đóng',
                    onPressed: _busy ? null : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, color: Colors.white70),
                  ),
                ],
              ),
              const Divider(color: Colors.white12, height: 12),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final content = _content();
                    if (constraints.maxWidth < 580) {
                      return SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _heroPanel(),
                            const SizedBox(height: 12),
                            content,
                          ],
                        ),
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 205,
                          child: SingleChildScrollView(child: _heroPanel()),
                        ),
                        const SizedBox(width: 14),
                        Expanded(child: SingleChildScrollView(child: content)),
                      ],
                    );
                  },
                ),
              ),
              if (_message != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    _message!,
                    style: const TextStyle(color: _gold, fontSize: 12),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _heroPanel() {
    final stats = shop.loadout.statsFor(widget.hero);
    return _panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Image.asset(
                widget.hero.spriteAssetPath,
                width: 48,
                height: 48,
                filterQuality: FilterQuality.none,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.hero.name,
                  style: TextStyle(
                    color: widget.hero.themeColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'TRANG BỊ ĐANG MANG',
            style: TextStyle(color: Colors.white70, fontSize: 11),
          ),
          const SizedBox(height: 6),
          Row(
            children: Equipment.values
                .map(
                  (item) => Expanded(
                    child: Container(
                      margin: const EdgeInsets.all(3),
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.black26,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: shop.equipped(item) ? _cyan : Colors.white12,
                        ),
                      ),
                      child: Column(
                        children: [
                          Opacity(
                            opacity: shop.equipped(item) ? 1 : .25,
                            child: _gearImage(item, 38),
                          ),
                          Text(
                            shop.equipped(item)
                                ? 'Cấp ${shop.level(item)}'
                                : 'Trống',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 12),
          _stat('Máu tối đa', '${stats.maxHp.round()} HP'),
          _stat('Chất Xám tối đa', '${stats.maxBrainpower.round()} CX'),
          _stat(
            'Hệ số sát thương',
            '×${stats.damageMultiplier.toStringAsFixed(2)}',
          ),
          _stat('Tốc độ chạy', stats.moveSpeed.toStringAsFixed(0)),
          _stat('Hồi Dash', '${stats.dashCooldown.toStringAsFixed(0)} giây'),
          const SizedBox(height: 8),
          Text(
            'Thông số vào trận • gồm ${shop.preparedBuffs.length}/2 buff đã chuẩn bị.',
            style: const TextStyle(color: Colors.white54, fontSize: 11),
          ),
          const SizedBox(height: 8),
          const Text(
            'Đồ mua dùng lâu dài. Buff dùng một trận. Áp dụng cho cả 3 sinh viên.',
            style: TextStyle(color: Colors.white70, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _stat(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ),
        Text(
          value,
          style: const TextStyle(color: _cyan, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );

  Widget _content() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(child: _tabButton('Trang bị', 0, Icons.shield_rounded)),
          const SizedBox(width: 6),
          Expanded(
            child: _tabButton('Buff', 1, Icons.style_rounded),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _tabButton('Vật phẩm ĐRL', 2, Icons.military_tech_rounded),
          ),
        ],
      ),
      const SizedBox(height: 10),
      if (_tab == 0) ...[
        const Text(
          'Dùng Điểm Cộng: Mua → Trang bị → Nâng cấp (tối đa cấp 3)',
          style: TextStyle(color: Colors.white70, fontSize: 12),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, c) => Wrap(
            spacing: 8,
            runSpacing: 8,
            children: Equipment.values
                .map(
                  (item) => SizedBox(
                    width: c.maxWidth >= 420
                        ? (c.maxWidth - 16) / 3
                        : c.maxWidth,
                    child: _equipmentCard(item),
                  ),
                )
                .toList(),
          ),
        ),
      ] else if (_tab == 2) ...[
        const Text(
          'Vật phẩm cao cấp đổi bằng Điểm Rèn Luyện (rớt từ Balo Boss) — hiệu lực vĩnh viễn!',
          style: TextStyle(color: Colors.white70, fontSize: 12),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, c) => Wrap(
            spacing: 8,
            runSpacing: 8,
            children: TrainingPerk.values.map((perk) {
              final owned = shop.hasTrainingPerk(perk);
              final canBuy = !owned && shop.trainingPoints >= perk.trainingCost;
              return SizedBox(
                width: c.maxWidth >= 420
                    ? (c.maxWidth - 16) / 3
                    : c.maxWidth,
                child: _panel(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(
                        Icons.military_tech_rounded,
                        color: _cyan,
                        size: 28,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        perk.title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        perk.effect,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: _gold, fontSize: 11.5),
                      ),
                      const SizedBox(height: 10),
                      ElevatedButton(
                        onPressed: (!_busy && canBuy)
                            ? () => _act(
                                () => shop.buyTrainingPerk(perk),
                                'Đã mở khóa ${perk.title}!',
                              )
                            : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: owned ? Colors.white12 : _cyan,
                          foregroundColor: GameConstants.pixelInk,
                        ),
                        child: Text(
                          owned ? 'ĐÃ SỞ HỮU' : '${perk.trainingCost} ĐRL',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ] else ...[
        _panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'CHUẨN BỊ ${shop.preparedBuffs.length}/2 BUFF',
                style: const TextStyle(
                  color: _gold,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Chọn tối đa 2 thẻ khác nhau. Chỉ trừ xu khi chọn thẻ.\n'
                'Dùng một trận • Hạ 70 quái nhận thêm 1 buff miễn phí.',
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
              for (final buff in shop.preparedBuffs)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    '✓ ${buff.title} • ${buff.description}',
                    style: const TextStyle(color: _cyan, fontSize: 12),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (shop.preparedBuffs.length < 2 && shop.draft.isEmpty)
          _button(
            key: const Key('reveal_buffs'),
            label: 'Xem 3 thẻ • chọn 1 với ${shop.buffPrice} xu',
            enabled: shop.coins >= shop.buffPrice,
            onTap: () =>
                _act(shop.revealBuffs, 'Chọn một thẻ bên dưới để mua.'),
          ),
        if (shop.preparedBuffs.length < 2 && shop.coins < shop.buffPrice)
          Text(
            'Cần thêm ${shop.buffPrice - shop.coins} xu để mua buff.',
            style: const TextStyle(color: _gold, fontSize: 12),
          ),
        if (shop.draft.isNotEmpty)
          LayoutBuilder(
            builder: (context, c) => Wrap(
              spacing: 8,
              runSpacing: 8,
              children: shop.draft
                  .map(
                    (buff) => SizedBox(
                      width: c.maxWidth >= 420
                          ? (c.maxWidth - 16) / 3
                          : c.maxWidth,
                      child: _panel(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 36),
                              child: Row(
                                children: [
                                  Icon(buff.icon, color: _cyan, size: 18),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      buff.title,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 34),
                              child: Text(
                                buff.description,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            _button(
                              key: Key('buy_buff_${buff.name}'),
                              label: '${shop.buffPrice} xu',
                              enabled: shop.coins >= shop.buffPrice,
                              onTap: () => _act(
                                () => shop.chooseBuff(buff),
                                'Đã chuẩn bị buff cho trận tiếp theo.',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        if (shop.preparedBuffs.length == 2)
          const Text(
            'Đã sẵn sàng! Đóng cửa hàng và chọn Màn chơi.',
            style: TextStyle(color: _cyan, fontWeight: FontWeight.bold),
          ),
      ],
    ],
  );

  Widget _equipmentCard(Equipment item) {
    final level = shop.level(item);
    final price = level == 0 ? item.price : item.costAt(level);
    return _panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: _gearImage(item, 68)),
          const SizedBox(height: 6),
          Text(
            item.title,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            level == 0
                ? 'Chưa sở hữu'
                : 'Cấp $level/3 • ${shop.equipped(item) ? "Đang mang" : "Chưa mang"}',
            style: const TextStyle(color: _gold, fontSize: 11),
          ),
          const SizedBox(height: 6),
          Text(
            item.bonus(level == 0 ? 1 : level),
            style: const TextStyle(color: _cyan, fontSize: 12),
          ),
          if (level > 0 && level < 3)
            Text(
              'Lên cấp: ${item.bonus(level + 1)}',
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
          const SizedBox(height: 10),
          if (level < 3)
            _button(
              key: Key('purchase_${item.name}'),
              label: '${level == 0 ? "Mua" : "Nâng cấp"} • $price xu',
              enabled: shop.coins >= price,
              onTap: () => _act(
                () => shop.buyOrUpgrade(item),
                level == 0
                    ? 'Đã mua. Nhấn Trang bị để sử dụng.'
                    : 'Đã nâng cấp ${item.title}.',
              ),
            ),
          if (level < 3 && shop.coins < price)
            Text(
              'Thiếu ${price - shop.coins} xu',
              style: const TextStyle(color: Colors.white54, fontSize: 11),
            ),
          if (level == 3)
            const Text(
              'ĐÃ ĐẠT CẤP TỐI ĐA',
              style: TextStyle(color: _gold, fontSize: 11),
            ),
          if (level > 0)
            OutlinedButton(
              key: Key('equip_${item.name}'),
              onPressed: _busy
                  ? null
                  : () => _act(
                      () => shop.toggleEquipment(item),
                      shop.equipped(item)
                          ? 'Đã tháo trang bị.'
                          : 'Đã trang bị.',
                    ),
              style: OutlinedButton.styleFrom(foregroundColor: _cyan),
              child: Text(shop.equipped(item) ? 'Tháo ra' : 'Trang bị'),
            ),
        ],
      ),
    );
  }

  Widget _tabButton(String label, int index, IconData icon) =>
      OutlinedButton.icon(
        key: Key('workshop_tab_$index'),
        style: OutlinedButton.styleFrom(
          foregroundColor: _tab == index ? _gold : Colors.white70,
          backgroundColor: _tab == index ? Colors.white10 : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
        ),
        onPressed: () => setState(() {
          _tab = index;
          _message = null;
        }),
        icon: Icon(icon, size: 18),
        label: Text(label, style: const TextStyle(fontSize: 12)),
      );

  Widget _button({
    Key? key,
    required String label,
    required bool enabled,
    required VoidCallback onTap,
  }) => ElevatedButton(
    key: key,
    onPressed: !_busy && enabled ? onTap : null,
    style: ElevatedButton.styleFrom(
      backgroundColor: _gold,
      foregroundColor: Colors.black,
      disabledForegroundColor: Colors.white38,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
    ),
    child: Text(
      label,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
    ),
  );

  Widget _gearImage(Equipment item, double size) => Image.asset(
    item.asset,
    width: size,
    height: size,
    cacheWidth: 128,
    filterQuality: FilterQuality.none,
  );

  Widget _panel(Widget child) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: Colors.black26,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: Colors.white12),
    ),
    child: child,
  );
}

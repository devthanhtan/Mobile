import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../constants.dart';
import '../../models/player_class.dart';
import '../../models/progression.dart';
import '../../services/progression_service.dart';

/// Cửa hàng mua/nâng cấp; Kho chỉ quản lý đồ đang sở hữu.
class WorkshopDialog extends StatefulWidget {
  const WorkshopDialog({
    super.key,
    required this.hero,
    this.service,
    this.inventory = false,
  });
  final PlayerClassInfo hero;
  final ProgressionService? service;
  final bool inventory;
  static Future<void> show(BuildContext context, PlayerClassInfo hero) =>
      showDialog<void>(
        context: context,
        builder: (_) => WorkshopDialog(hero: hero),
      );
  static Future<void> showInventory(
    BuildContext context,
    PlayerClassInfo hero,
  ) => showDialog<void>(
    context: context,
    builder: (_) => WorkshopDialog(hero: hero, inventory: true),
  );
  @override
  State<WorkshopDialog> createState() => _WorkshopDialogState();
}

class _WorkshopDialogState extends State<WorkshopDialog> {
  late final shop = widget.service ?? ProgressionService.instance;
  late PlayerClassInfo hero = widget.hero;
  bool busy = true;
  int tab = 0;
  String? message;
  static const gold = GameConstants.pixelGold,
      cyan = GameConstants.pixelCyan,
      ink = GameConstants.pixelInk;
  @override
  void initState() {
    super.initState();
    busy = !shop.isReady;
    if (busy) {
      shop.init().then((_) {
        if (mounted) setState(() => busy = false);
      });
    }
  }

  Future<void> act(Future<bool> Function() action, String success) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = null;
    });
    final ok = await action();
    if (!mounted) return;
    setState(() {
      busy = false;
      message = ok
          ? success
          : shop.lastError ?? 'Chưa đủ tiền hoặc vật phẩm đang được sử dụng.';
    });
  }

  String tag(PlayerClassType h) => switch (h) {
    PlayerClassType.it => 'IT',
    PlayerClassType.food => 'Thực phẩm',
    PlayerClassType.eco => 'Kinh tế',
  };
  Widget label(
    String value, {
    Color color = Colors.white70,
    double size = 12,
  }) => Text(
    value,
    style: TextStyle(color: color, fontSize: size),
    maxLines: 3,
    overflow: TextOverflow.ellipsis,
  );
  Widget button(
    String value,
    VoidCallback? onTap, {
    Key? key,
    bool selected = false,
  }) => FilledButton(
    key: key,
    onPressed: busy ? null : onTap,
    style: FilledButton.styleFrom(
      backgroundColor: selected ? cyan : gold,
      foregroundColor: ink,
      padding: const EdgeInsets.symmetric(horizontal: 8),
    ),
    child: Text(
      value,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
    ),
  );
  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: ink,
    insetPadding: const EdgeInsets.all(12),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
      side: const BorderSide(color: cyan, width: 2),
    ),
    child: SizedBox(
      width: 880,
      height: math.min(540, MediaQuery.sizeOf(context).height - 24),
      child: ListenableBuilder(
        listenable: shop,
        builder: (context, _) => Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    widget.inventory
                        ? Icons.backpack_rounded
                        : Icons.storefront_rounded,
                    color: gold,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.inventory ? 'KHO NHÂN VẬT' : 'CỬA HÀNG',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        if (message != null)
                          Text(
                            message!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: gold, fontSize: 10),
                          ),
                      ],
                    ),
                  ),
                  Text(
                    '${shop.coins} xu',
                    key: const Key('wallet_balance'),
                    style: const TextStyle(color: gold, fontSize: 12),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '${shop.trainingPoints} ĐRL',
                    key: const Key('training_balance'),
                    style: const TextStyle(color: cyan, fontSize: 12),
                  ),
                  IconButton(
                    key: Key(
                      widget.inventory ? 'inventory_close' : 'workshop_close',
                    ),
                    onPressed: busy ? null : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, color: Colors.white70),
                  ),
                ],
              ),
              const Divider(color: Colors.white12, height: 10),
              if (widget.inventory) ...[
                SizedBox(
                  height: 42,
                  child: Row(
                    children: [
                      for (final h in PlayerClassInfo.availableClasses)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: ChoiceChip(
                              key: ValueKey('inventory_hero_${h.type.name}'),
                              selected: hero.type == h.type,
                              onSelected: busy
                                  ? null
                                  : (_) => setState(() {
                                      hero = h;
                                      message = null;
                                    }),
                              avatar: Image.asset(
                                h.spriteAssetPath,
                                filterQuality: FilterQuality.none,
                              ),
                              label: Text(
                                tag(h.type),
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Builder(
                  builder: (_) {
                    final stats = shop.loadoutFor(hero.type).statsFor(hero);
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: label(
                        'HP ${stats.maxHp.round()}   •   Chất Xám ${stats.maxBrainpower.round()}   •   Sát thương ×${stats.damageMultiplier.toStringAsFixed(2)}   •   Tốc độ ${stats.moveSpeed.round()}',
                        color: hero.themeColor,
                        size: 11,
                      ),
                    );
                  },
                ),
              ] else
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: label(
                    'Mua hoặc nâng cấp tại đây. Bấm khung nhân vật ở sảnh để mở Kho và trang bị.',
                  ),
                ),
              Row(
                children: [
                  for (var i = 0; i < 2; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: TextButton(
                          key: ValueKey('workshop_tab_$i'),
                          onPressed: () => setState(() {
                            tab = i;
                            message = null;
                          }),
                          style: TextButton.styleFrom(
                            foregroundColor: tab == i ? gold : Colors.white54,
                            backgroundColor: tab == i
                                ? const Color(0xFF29334C)
                                : Colors.transparent,
                          ),
                          child: Text(
                            ['Trang bị', 'Vật phẩm ĐRL'][i],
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (tab == 0)
                        grid([
                          for (final item in Equipment.values) gear(item),
                        ], height: widget.inventory ? 166 : 196),
                      if (tab == 1)
                        grid([
                          for (final perk in TrainingPerk.values)
                            perkCard(perk),
                        ], height: widget.inventory ? 166 : 196),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  Widget grid(List<Widget> children, {double height = 196}) => LayoutBuilder(
    builder: (_, c) {
      final cols = c.maxWidth >= 580
          ? 3
          : c.maxWidth >= 330
          ? 2
          : 1;
      return GridView.count(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: cols,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        mainAxisExtent: height,
        children: children,
      );
    },
  );
  Widget card({
    required Widget image,
    required String title,
    required String description,
    required String detail,
    required Widget action,
  }) => Container(
    padding: EdgeInsets.all(widget.inventory ? 8 : 10),
    decoration: BoxDecoration(
      color: const Color(0xFF20283E),
      border: Border.all(color: Colors.white12),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: widget.inventory ? 34 : 42,
          child: Center(child: image),
        ),
        SizedBox(height: widget.inventory ? 4 : 6),
        SizedBox(
          height: widget.inventory ? 28 : 32,
          child: Text(
            title,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        SizedBox(
          height: widget.inventory ? 28 : 32,
          child: Center(
            child: label(
              description,
              color: cyan,
              size: widget.inventory ? 10 : 11,
            ),
          ),
        ),
        Expanded(child: Center(child: label(detail, size: 9))),
        SizedBox(height: widget.inventory ? 32 : 34, child: action),
      ],
    ),
  );
  Widget gear(Equipment item) {
    final level = shop.level(item),
        owner = shop.equipmentOwner(item),
        mine = shop.equipped(item, hero: hero.type);
    final owned = level > 0, other = owner != null && owner != hero.type;
    final price = owned ? item.costAt(level) : item.price;
    return card(
      image: Image.asset(
        item.asset,
        height: 48,
        filterQuality: FilterQuality.none,
      ),
      title: item.title,
      description: owned ? 'Cấp $level • ${item.bonus(level)}' : item.bonus(1),
      detail: widget.inventory
          ? (owner == null
                ? (owned ? 'Đang ở trong kho' : 'Chưa sở hữu')
                : 'Đang ở ${tag(owner)} • tháo trước khi chuyển')
          : (owned
                ? 'Nâng cấp dùng chung cho món đồ'
                : 'Mua xong được đưa vào kho'),
      action: widget.inventory
          ? button(
              mine
                  ? 'Tháo ra'
                  : other
                  ? 'Đang ở ${tag(owner)}'
                  : owned
                  ? 'Trang bị'
                  : 'Chưa sở hữu',
              owned && !other
                  ? () => act(
                      () => shop.toggleEquipment(item, hero: hero.type),
                      mine
                          ? 'Đã tháo vào kho.'
                          : 'Đã trang bị cho ${tag(hero.type)}.',
                    )
                  : null,
              key: ValueKey('equip_${item.name}'),
              selected: mine,
            )
          : button(
              level >= Equipment.maxLevel
                  ? 'Đã tối đa'
                  : owned
                  ? 'Nâng cấp • $price xu'
                  : 'Mua • $price xu',
              level < Equipment.maxLevel && shop.coins >= price
                  ? () => act(
                      () => shop.buyOrUpgrade(item),
                      owned
                          ? 'Đã nâng cấp trang bị.'
                          : 'Đã mua. Mở Kho để trang bị.',
                    )
                  : null,
              key: ValueKey('purchase_${item.name}'),
            ),
    );
  }

  Widget perkCard(TrainingPerk perk) {
    final owned = shop.hasTrainingPerk(perk),
        owner = shop.perkOwner(perk),
        mine = owner == hero.type,
        other = owner != null && owner != hero.type;
    return card(
      image: const Icon(Icons.military_tech_rounded, color: gold, size: 42),
      title: perk.title,
      description: perk.effect,
      detail: widget.inventory
          ? (owner == null
                ? 'Chọn nhân vật để sử dụng.'
                : 'Đang ở ${tag(owner)}')
          : 'Dùng lâu dài • trang bị trong Kho',
      action: widget.inventory
          ? button(
              mine
                  ? 'Tháo ra'
                  : other
                  ? 'Đang ở ${tag(owner)}'
                  : owned
                  ? 'Trang bị'
                  : 'Chưa sở hữu',
              owned && !other
                  ? () => act(
                      () => shop.toggleTrainingPerk(perk, hero.type),
                      mine ? 'Đã tháo vật phẩm.' : 'Đã trang bị vật phẩm.',
                    )
                  : null,
              key: ValueKey('equip_perk_${perk.name}'),
              selected: mine,
            )
          : button(
              owned ? 'Đã sở hữu' : '${perk.trainingCost} ĐRL',
              !owned && shop.trainingPoints >= perk.trainingCost
                  ? () => act(
                      () => shop.buyTrainingPerk(perk),
                      'Đã mua. Mở Kho để trang bị.',
                    )
                  : null,
              key: ValueKey('purchase_perk_${perk.name}'),
            ),
    );
  }
}

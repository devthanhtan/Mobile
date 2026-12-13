import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/player_class.dart';
import '../models/progression.dart';

/// One atomic JSON record; all writes serialize and publish only after saving.
/// No polling, timers, or disk writes inside the combat update loop.
class ProgressionService extends ChangeNotifier {
  ProgressionService({this.saveRecord});
  static ProgressionService _instance = ProgressionService();
  static ProgressionService get instance => _instance;
  @visibleForTesting
  static void useForTesting(ProgressionService service) => _instance = service;
  static const storageKey = 'huit_progression_v1';
  final Future<bool> Function(String)? saveRecord;
  SharedPreferences? _prefs;
  Future<void>? _initializing;
  bool _ready = false;
  bool get isReady => _ready;
  Future<void> _tail = Future.value();
  Map<String, dynamic> _data = {};
  String? lastError;

  int get coins => _number(_data['coins']);
  int get trainingPoints => _number(_data['trainingPoints']);
  bool hasTrainingPerk(TrainingPerk perk) =>
      (_data['trainingPerks'] as List? ?? []).contains(perk.name);
  List<TrainingPerk> get ownedTrainingPerks =>
      List.unmodifiable(TrainingPerk.values.where(hasTrainingPerk));
  int level(Equipment item) =>
      _number((_data['levels'] as Map?)?[item.name]).clamp(0, 3);
  PlayerClassType? equipmentOwner(Equipment item) =>
      _owner('equipmentOwners', item.name);
  PlayerClassType? perkOwner(TrainingPerk perk) =>
      _owner('perkOwners', perk.name);
  PlayerClassType? _owner(String group, String name) {
    final value = (_data[group] as Map?)?[name];
    return PlayerClassType.values.where((h) => h.name == value).firstOrNull;
  }

  bool equipped(Equipment item, {PlayerClassType hero = PlayerClassType.it}) =>
      level(item) > 0 && equipmentOwner(item) == hero;
  static int _number(dynamic value) =>
      value is int ? value.clamp(0, 1000000000) : 0;

  Future<void> init() => _ready ? Future.value() : _initializing ??= _load();
  Future<void> _load() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      final decoded = jsonDecode(_prefs!.getString(storageKey) ?? '{}');
      if (decoded is Map<String, dynamic>) {
        // Reject malformed structure rather than throwing later in the UI.
        if ((decoded['levels'] == null || decoded['levels'] is Map) &&
            [
              'equipped',
              'buffs',
              'draft',
            ].every((k) => decoded[k] == null || decoded[k] is List) &&
            (decoded['runs'] == null || decoded['runs'] is Map)) {
          _data = decoded;
          if (decoded['inventoryVersion'] != 3) {
            final next = Map<String, dynamic>.from(decoded);
            final stock = decoded['buffStock'];
            final unused = decoded['inventoryVersion'] == 2 && stock is Map
                ? RunUpgrade.values.fold<int>(
                    0,
                    (sum, b) => sum + _number(stock[b.name]).clamp(0, 9),
                  )
                : RunUpgrade.values
                      .where(
                        (b) =>
                            (decoded['buffs'] as List? ?? []).contains(b.name),
                      )
                      .length;
            if (decoded['inventoryVersion'] != 2) {
              next['equipmentOwners'] = {
                for (final name in decoded['equipped'] as List? ?? [])
                  name: PlayerClassType.it.name,
              };
              next['perkOwners'] = {
                for (final perk in ownedTrainingPerks)
                  perk.name: PlayerClassType.it.name,
              };
            }
            // Hoàn 50 xu/thẻ còn tồn; lưu cùng phiên bản để không hoàn trùng.
            next['inventoryVersion'] = 3;
            next['coins'] = coins + unused * 50;
            for (final key in [
              'equipped',
              'buffs',
              'buffStock',
              'buffLoadouts',
              'draft',
              'draftPrice',
            ]) {
              next.remove(key);
            }
            if (!await _save(next))
              throw StateError('Inventory migration failed');
          }
        }
      }
    } catch (_) {
      lastError = 'Chưa đọc được dữ liệu. Hãy mở lại game.';
    }
    _ready = true;
    notifyListeners();
  }

  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _tail.then((_) async {
      await init();
      return action();
    });
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<bool> _save(Map<String, dynamic> next) async {
    try {
      final encoded = jsonEncode(next);
      final saved = saveRecord != null
          ? await saveRecord!(encoded)
          : _prefs != null && await _prefs!.setString(storageKey, encoded);
      if (!saved) {
        throw StateError('Storage unavailable');
      }
      _data = next;
      lastError = null;
      notifyListeners();
      return true;
    } catch (_) {
      lastError = 'Không lưu được. Xu chưa bị trừ, hãy thử lại.';
      notifyListeners();
      return false;
    }
  }

  MatchLoadout get loadout => loadoutFor(PlayerClassType.it);
  MatchLoadout loadoutFor(PlayerClassType hero) => MatchLoadout(
    penLevel: equipped(Equipment.pen, hero: hero) ? level(Equipment.pen) : 0,
    armorLevel: equipped(Equipment.armor, hero: hero)
        ? level(Equipment.armor)
        : 0,
    bootsLevel: equipped(Equipment.boots, hero: hero)
        ? level(Equipment.boots)
        : 0,
    trainingPerks: ownedTrainingPerks
        .where((p) => perkOwner(p) == hero)
        .toList(),
  );

  Future<bool> buyTrainingPerk(TrainingPerk perk) => _serial(() async {
    lastError = null;
    if (hasTrainingPerk(perk) || trainingPoints < perk.trainingCost) {
      return false;
    }
    final perks = List<String>.from(_data['trainingPerks'] as List? ?? []);
    perks.add(perk.name);
    return _save({
      ..._data,
      'trainingPoints': trainingPoints - perk.trainingCost,
      'trainingPerks': perks,
    });
  });

  Future<bool> buyOrUpgrade(Equipment item) => _serial(() async {
    lastError = null;
    final owned = level(item);
    final cost = owned == 0 ? item.price : item.costAt(owned);
    if (owned >= Equipment.maxLevel || coins < cost) return false;
    final levels = Map<String, dynamic>.from(_data['levels'] as Map? ?? {});
    levels[item.name] = owned + 1;
    return _save({..._data, 'coins': coins - cost, 'levels': levels});
  });

  Future<bool> toggleEquipment(
    Equipment item, {
    PlayerClassType hero = PlayerClassType.it,
  }) => _serial(() async {
    lastError = null;
    if (level(item) == 0) return false;
    final owner = equipmentOwner(item);
    if (owner != null && owner != hero) {
      lastError =
          'Tháo ${item.title} ở nhân vật ${PlayerClassInfo.getByType(owner).name} trước.';
      notifyListeners();
      return false;
    }
    final owners = Map<String, dynamic>.from(
      _data['equipmentOwners'] as Map? ?? {},
    );
    if (owner == hero) {
      owners.remove(item.name);
    } else {
      owners[item.name] = hero.name;
    }
    return _save({..._data, 'equipmentOwners': owners});
  });
  Future<bool> toggleTrainingPerk(
    TrainingPerk perk,
    PlayerClassType hero,
  ) => _serial(() async {
    lastError = null;
    if (!hasTrainingPerk(perk)) return false;
    final owner = perkOwner(perk);
    if (owner != null && owner != hero) {
      lastError =
          'Vật phẩm đang ở ${PlayerClassInfo.getByType(owner).name}. Hãy tháo trước.';
      notifyListeners();
      return false;
    }
    final owners = Map<String, dynamic>.from(_data['perkOwners'] as Map? ?? {});
    if (owner == hero) {
      owners.remove(perk.name);
    } else {
      owners[perk.name] = hero.name;
    }
    return _save({..._data, 'perkOwners': owners});
  });
  Future<MatchLoadout> beginMatch({
    PlayerClassType hero = PlayerClassType.it,
  }) => _serial(() async => loadoutFor(hero));

  /// Cumulative checkpoints make death, back, lifecycle and dispose idempotent.
  Future<bool> bankRun(String runId, int total, {int trainingTotal = 0}) {
    if (total <= 0 && trainingTotal <= 0) return Future.value(true);
    return _serial(() async {
      final runs = Map<String, dynamic>.from(_data['runs'] as Map? ?? {});
      final tRuns = Map<String, dynamic>.from(
        _data['trainingRuns'] as Map? ?? {},
      );
      final previous = _number(runs[runId]);
      final prevTraining = _number(tRuns[runId]);
      final coinDelta = total > previous ? total - previous : 0;
      final trainingDelta = trainingTotal > prevTraining
          ? trainingTotal - prevTraining
          : 0;
      if (coinDelta == 0 && trainingDelta == 0) return true;
      if (coinDelta > 0) runs[runId] = total;
      if (trainingDelta > 0) tRuns[runId] = trainingTotal;
      while (runs.length > 32) {
        runs.remove(runs.keys.first);
      }
      while (tRuns.length > 32) {
        tRuns.remove(tRuns.keys.first);
      }
      return _save({
        ..._data,
        'coins': coins + coinDelta,
        'trainingPoints': trainingPoints + trainingDelta,
        'runs': runs,
        'trainingRuns': tRuns,
      });
    });
  }
}

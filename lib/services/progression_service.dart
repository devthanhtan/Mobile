import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/player_class.dart';
import '../models/progression.dart';

/// One atomic JSON record; all writes serialize and publish only after saving.
/// No polling, timers, or disk writes inside the combat update loop.
class ProgressionService extends ChangeNotifier {
  ProgressionService({Random? random, this.saveRecord})
    : _random = random ?? Random();
  static ProgressionService _instance = ProgressionService();
  static ProgressionService get instance => _instance;
  @visibleForTesting
  static void useForTesting(ProgressionService service) => _instance = service;
  static const storageKey = 'huit_progression_v1';
  final Random _random;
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
  List<TrainingPerk> get ownedTrainingPerks => List.unmodifiable(
    TrainingPerk.values.where(hasTrainingPerk),
  );
  int level(Equipment item) =>
      _number((_data['levels'] as Map?)?[item.name]).clamp(0, 3);
  bool equipped(Equipment item) =>
      (_data['equipped'] as List? ?? []).contains(item.name) && level(item) > 0;
  List<RunUpgrade> _buffs(String key) => List.unmodifiable(
    RunUpgrade.values.where(
      (b) => (_data[key] as List? ?? []).contains(b.name),
    ),
  );
  List<RunUpgrade> get preparedBuffs => _buffs('buffs');
  List<RunUpgrade> get draft => _buffs('draft');
  int get buffPrice => preparedBuffs.isEmpty ? 25 : 50;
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

  MatchLoadout get loadout => MatchLoadout(
    penLevel: equipped(Equipment.pen) ? level(Equipment.pen) : 0,
    armorLevel: equipped(Equipment.armor) ? level(Equipment.armor) : 0,
    bootsLevel: equipped(Equipment.boots) ? level(Equipment.boots) : 0,
    buffs: preparedBuffs,
    trainingPerks: ownedTrainingPerks,
  );

  Future<bool> buyTrainingPerk(TrainingPerk perk) => _serial(() async {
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
    final owned = level(item);
    final cost = owned == 0 ? item.price : item.costAt(owned);
    if (owned >= Equipment.maxLevel || coins < cost) return false;
    final levels = Map<String, dynamic>.from(_data['levels'] as Map? ?? {});
    levels[item.name] = owned + 1;
    return _save({..._data, 'coins': coins - cost, 'levels': levels});
  });

  Future<bool> toggleEquipment(Equipment item) => _serial(() async {
    if (level(item) == 0) return false;
    final slots = List<String>.from(_data['equipped'] as List? ?? []);
    if (equipped(item)) {
      slots.remove(item.name);
    } else {
      slots.add(item.name);
    }
    return _save({..._data, 'equipped': slots});
  });

  /// Closing/reopening cannot reroll a paid offer for free.
  Future<bool> revealBuffs() => _serial(() async {
    if (preparedBuffs.length >= 2 || coins < buffPrice) return false;
    if (draft.isNotEmpty) return true;
    final options =
        RunUpgrade.values.where((b) => !preparedBuffs.contains(b)).toList()
          ..shuffle(_random);
    return _save({
      ..._data,
      'draft': options.take(3).map((b) => b.name).toList(),
    });
  });

  Future<bool> chooseBuff(RunUpgrade buff) => _serial(() async {
    if (preparedBuffs.length >= 2 ||
        preparedBuffs.contains(buff) ||
        !draft.contains(buff) ||
        coins < buffPrice) {
      return false;
    }
    return _save({
      ..._data,
      'coins': coins - buffPrice,
      'buffs': [...preparedBuffs.map((b) => b.name), buff.name],
      'draft': <String>[],
    });
  });

  /// Consume only when a real match loads. A retry starts without paid buffs.
  Future<MatchLoadout> beginMatch({bool practice = false}) => _serial(() async {
    final snapshot = loadout;
    if (practice) {
      return MatchLoadout(
        penLevel: snapshot.penLevel,
        armorLevel: snapshot.armorLevel,
        bootsLevel: snapshot.bootsLevel,
        trainingPerks: snapshot.trainingPerks,
      );
    }
    if (snapshot.buffs.isEmpty) return snapshot;
    if (!await _save({..._data, 'buffs': <String>[], 'draft': <String>[]})) {
      throw StateError('Không lưu được buff. Hãy thử lại.');
    }
    return snapshot;
  });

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

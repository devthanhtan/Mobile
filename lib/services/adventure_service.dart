import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/player_class.dart';
import '../models/run_features.dart';

/// Thành tựu và checkpoint; chỉ ghi theo mốc, không ghi từng khung hình.
class AdventureService extends ChangeNotifier {
  static AdventureService _instance = AdventureService();
  static AdventureService get instance => _instance;
  @visibleForTesting
  static void useForTesting(AdventureService service) => _instance = service;
  static const storageKey = 'huit_adventure_v1';
  SharedPreferences? _prefs;
  Future<void>? _initializing;
  Future<void> _tail = Future.value();
  bool _ready = false;
  String? _activeRun;
  Map<String, dynamic> _data = {};
  String? lastError;
  RunCheckpoint? get checkpoint {
    try {
      return RunCheckpoint.parse(_data['checkpoint']);
    } catch (_) {
      return null;
    }
  }

  bool unlocked(Achievement id) =>
      (_data['achievements'] as List? ?? []).contains(id.name);
  bool get honorEquipped =>
      _data['honor'] == true && unlocked(Achievement.threeClasses);
  List<String> get discoveries =>
      List<String>.from(_data['evolutions'] as List? ?? []);
  Map<String, dynamic>? best(RunMode mode, String stage) {
    final row = (_data['records'] as Map?)?['${mode.name}_$stage'];
    return row is Map ? Map<String, dynamic>.from(row) : null;
  }

  Future<void> init() => _ready ? Future.value() : (_initializing ??= _load());
  Future<void> _load() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      final value = jsonDecode(_prefs!.getString(storageKey) ?? '{}');
      if (value is Map<String, dynamic> &&
          [
            'achievements',
            'evolutions',
            'heroes',
            'finished',
          ].every((k) => value[k] == null || value[k] is List) &&
          (value['records'] == null || value['records'] is Map)) {
        _data = value;
      }
    } catch (_) {
      lastError = 'Chưa đọc được hồ sơ.';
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
      if (_prefs == null ||
          !await _prefs!.setString(storageKey, jsonEncode(next))) {
        throw StateError('save');
      }
      _data = next;
      lastError = null;
      notifyListeners();
      return true;
    } catch (_) {
      lastError = 'Chưa lưu được trận. Hãy thử lại.';
      notifyListeners();
      return false;
    }
  }

  void beginRun(String runId) => _activeRun = runId;
  Future<bool> saveCheckpoint(RunCheckpoint cp) => _serial(() async {
    if (_activeRun != cp.runId ||
        (_data['finished'] as List? ?? []).contains(cp.runId)) {
      return false;
    }
    return _save({..._data, 'checkpoint': cp.data});
  });
  Future<bool> discardCheckpoint() =>
      _serial(() => _save({..._data, 'checkpoint': null}));
  Future<bool> equipHonor(bool enabled) => _serial(
    () => _save({
      ..._data,
      'honor': enabled && unlocked(Achievement.threeClasses),
    }),
  );
  Future<bool> discover(WeaponEvolution evolution) => _serial(() async {
    final found = {...discoveries, evolution.name};
    if (found.length == discoveries.length) return true;
    final awards = Set<String>.from(_data['achievements'] as List? ?? []);
    if (found.length >= 3) awards.add(Achievement.inventor.name);
    return _save({
      ..._data,
      'evolutions': found.toList(),
      'achievements': awards.toList(),
    });
  });
  Future<bool> finish({
    required String runId,
    required PlayerClassType hero,
    required String stage,
    required RunMode mode,
    required bool won,
    required bool flawless,
    required int score,
    required double seconds,
  }) => _serial(() async {
    final finished = List<String>.from(_data['finished'] as List? ?? []);
    if (finished.contains(runId)) return true;
    finished.add(runId);
    if (finished.length > 64) finished.removeAt(0);
    final awards = Set<String>.from(_data['achievements'] as List? ?? []);
    final heroes = Set<String>.from(_data['heroes'] as List? ?? []);
    final records = Map<String, dynamic>.from(_data['records'] as Map? ?? {});
    if (won) {
      awards.add(Achievement.firstWin.name);
      heroes.add(hero.name);
      if (heroes.length == 3) awards.add(Achievement.threeClasses.name);
      if (flawless) awards.add(Achievement.flawless.name);
      final key = '${mode.name}_$stage';
      final old = records[key] is Map ? records[key] as Map : const {};
      records[key] = {
        'score': score > (old['score'] as num? ?? 0)
            ? score
            : (old['score'] ?? 0),
        'seconds': old['seconds'] is num && (old['seconds'] as num) < seconds
            ? old['seconds']
            : seconds,
      };
    }
    return _save({
      ..._data,
      'finished': finished,
      'heroes': heroes.toList(),
      'achievements': awards.toList(),
      'records': records,
      'checkpoint': checkpoint?.runId == runId ? null : _data['checkpoint'],
    });
  });
}

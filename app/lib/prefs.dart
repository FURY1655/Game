import 'package:shared_preferences/shared_preferences.dart';

/// Saved settings and local match stats.
class Prefs {
  static SharedPreferences? _p;

  static Future<void> init() async {
    try {
      _p = await SharedPreferences.getInstance();
    } catch (_) {}
  }

  static String get name => _p?.getString('name') ?? 'Player';
  static set name(String v) => _p?.setString('name', v);

  static String get level => _p?.getString('level') ?? 'normal';
  static set level(String v) => _p?.setString('level', v);

  static String get rule => _p?.getString('rule') ?? 'draw';
  static set rule(String v) => _p?.setString('rule', v);

  static int get target => _p?.getInt('target') ?? 101;
  static set target(int v) => _p?.setInt('target', v);

  static int stat(String key) => _p?.getInt('stat_$key') ?? 0;
  static void bump(String key) => _p?.setInt('stat_$key', stat(key) + 1);

  /// Records a finished match. [online] = against a person.
  static void recordMatch({required bool won, required bool online}) {
    final kind = online ? 'online' : 'bot';
    bump('${kind}_${won ? 'won' : 'lost'}');
    final streakKey = '${kind}_streak';
    final best = '${kind}_best_streak';
    if (won) {
      final s = stat(streakKey) + 1;
      _p?.setInt('stat_$streakKey', s);
      if (s > stat(best)) _p?.setInt('stat_$best', s);
    } else {
      _p?.setInt('stat_$streakKey', 0);
    }
  }
}

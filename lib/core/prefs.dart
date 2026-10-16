import 'package:shared_preferences/shared_preferences.dart';

/// Centralized persistence keys (settings / session / profile / outbox).
/// Privileges (is_admin) are never persisted — the server is the truth.
class Prefs {
  static const lang = 'ym.lang';
  static const theme = 'ym.theme'; // light|dark|system
  static const radius = 'ym.radius';
  static const visible = 'ym.visible';
  static const crashOn = 'ym.crashOn';
  static const loggedIn = 'ym.loggedIn';
  static const role = 'ym.role'; // rider|mechanic|tow
  static const name = 'ym.name';
  static const phone = 'ym.phone';
  static const username = 'ym.username';
  static const riding = 'ym.riding';
  static const contacts = 'ym.contacts';
  static const favs = 'ym.favs';
  static const offline = 'ym.offline';
  static const bike = 'ym.bike';
  static const responded = 'ym.responded'; // SOS ids I said "I'm coming" to

  static Future<SharedPreferences> get _p => SharedPreferences.getInstance();

  static Future<void> setStr(String k, String v) async =>
      (await _p).setString(k, v);
  static Future<void> setBool(String k, bool v) async =>
      (await _p).setBool(k, v);
  static Future<void> setDouble(String k, double v) async =>
      (await _p).setDouble(k, v);
  static Future<void> setList(String k, List<String> v) async =>
      (await _p).setStringList(k, v);
  static Future<void> remove(String k) async => (await _p).remove(k);
}

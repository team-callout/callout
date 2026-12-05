import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/alert_type.dart';

class SettingsStore extends ChangeNotifier {
  SettingsStore(this._prefs) {
    _onboarded = _prefs.getBool(_kOnboarded) ?? false;
    _notificationsEnabled = _prefs.getBool(_kNotifications) ?? false;
    _dailySchedule = _prefs.getBool(_kDaily) ?? false;
    final d = _prefs.getStringList(_kDefaults);
    if (d != null) _defaultAlerts = AlertType.setFromCodes(d);
  }

  static const _kOnboarded = 'settings.onboarded';
  static const _kNotifications = 'settings.notificationsEnabled';
  static const _kDefaults = 'settings.defaultAlerts';
  static const _kDaily = 'settings.dailySchedule';

  final SharedPreferences _prefs;

  bool _onboarded = false;
  bool _notificationsEnabled = false;
  bool _dailySchedule = false;

  /// 기본값 '앞 경기 끝남'만 켜기 — 킥오프에서 확정 예정
  Set<AlertType> _defaultAlerts = {AlertType.prevBoutEnded};

  bool get onboarded => _onboarded;
  bool get notificationsEnabled => _notificationsEnabled;
  bool get dailySchedule => _dailySchedule;
  Set<AlertType> get defaultAlerts => Set.unmodifiable(_defaultAlerts);

  Future<void> setOnboarded(bool v) async {
    _onboarded = v;
    notifyListeners();
    await _prefs.setBool(_kOnboarded, v);
  }

  Future<void> setNotificationsEnabled(bool v) async {
    _notificationsEnabled = v;
    notifyListeners();
    await _prefs.setBool(_kNotifications, v);
  }

  Future<void> setDailySchedule(bool v) async {
    _dailySchedule = v;
    notifyListeners();
    await _prefs.setBool(_kDaily, v);
  }

  Future<void> toggleDefault(AlertType t) async {
    final next = {..._defaultAlerts};
    if (!next.remove(t)) next.add(t);
    _defaultAlerts = next;
    notifyListeners();
    await _prefs.setStringList(_kDefaults, AlertType.codesOf(next));
  }
}

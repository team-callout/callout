import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/alert_type.dart';

class SettingsStore extends ChangeNotifier {
  SettingsStore(this._prefs)
      : _onboarded = _prefs.getBool(_kOnboarded) ?? false,
        _notificationsEnabled = _prefs.getBool(_kNotificationsEnabled) ?? false,
        _dailySchedule = _prefs.getBool(_kDailySchedule) ?? false {
    final savedDefaults = _prefs.getStringList(_kDefaultAlerts);
    if (savedDefaults != null) {
      _defaultAlerts = AlertType.setFromCodes(savedDefaults);
    }
  }

  static const _kOnboarded = 'settings.onboarded';
  static const _kNotificationsEnabled = 'settings.notificationsEnabled';
  static const _kDefaultAlerts = 'settings.defaultAlerts';
  static const _kDailySchedule = 'settings.dailySchedule';

  final SharedPreferences _prefs;

  bool _onboarded;
  bool _notificationsEnabled;
  bool _dailySchedule;

  /// 기본값 '앞 경기 끝남'만 켜기 — 킥오프에서 확정 예정
  Set<AlertType> _defaultAlerts = {AlertType.prevBoutEnded};

  bool get onboarded => _onboarded;
  bool get notificationsEnabled => _notificationsEnabled;
  bool get dailySchedule => _dailySchedule;
  Set<AlertType> get defaultAlerts => Set.unmodifiable(_defaultAlerts);

  Future<void> setOnboarded(bool value) {
    _onboarded = value;
    return _notifyAndSaveBool(_kOnboarded, value);
  }

  Future<void> setNotificationsEnabled(bool value) {
    _notificationsEnabled = value;
    return _notifyAndSaveBool(_kNotificationsEnabled, value);
  }

  Future<void> setDailySchedule(bool value) {
    _dailySchedule = value;
    return _notifyAndSaveBool(_kDailySchedule, value);
  }

  Future<void> toggleDefault(AlertType type) async {
    final next = {..._defaultAlerts};
    if (!next.remove(type)) next.add(type);
    _defaultAlerts = next;
    notifyListeners();
    await _prefs.setStringList(_kDefaultAlerts, AlertType.codesOf(next));
  }

  Future<void> _notifyAndSaveBool(String key, bool value) async {
    notifyListeners();
    await _prefs.setBool(key, value);
  }
}

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/progress.dart';

class ProgressStore {
  const ProgressStore(this._prefs);

  static const _key = 'progress';
  static const _backupKey = 'progress_unreadable';

  final SharedPreferences _prefs;

  Progress load() {
    final raw = _prefs.getString(_key);
    if (raw == null) return Progress();
    try {
      return Progress.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (error) {
      // Keep the unreadable data so it can be recovered, and let the game start.
      debugPrint('Saved progress could not be read: $error');
      _prefs.setString(_backupKey, raw);
      return Progress();
    }
  }

  Future<void> save(Progress progress) => _prefs.setString(_key, jsonEncode(progress.toJson()));
}

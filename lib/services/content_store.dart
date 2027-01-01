/**
 * Per-title playback memory (last season/episode, etc.).
 *
 * Older versions opened a separate Hive box *named after each title*
 * (`Hive.openBox(title)`). That created one file per title, broke on titles
 * containing characters that are illegal in file names ("Mission: Impossible",
 * "AC/DC", ...) and crashed with "Box has already been closed" when two
 * screens shared the same box and one of them closed it.
 *
 * [ContentStore] is a lightweight, namespaced view on a single shared box.
 * It exposes the small subset of the Box API the UI uses, and close() is a
 * no-op so a screen can never close storage another screen still uses.
 *
 * Part of MovieDex - MIT Licensed
 */

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:moviedex/services/hive_helper.dart';

class ContentStore {
  static const String boxName = 'content_progress';

  final Box<dynamic> _box;
  final String _prefix;

  ContentStore._(this._box, this._prefix);

  /// Opens the store for one title. Never throws.
  static Future<ContentStore?> open({
    required int id,
    required String type,
    String? legacyTitle,
  }) async {
    try {
      final box = await HiveHelper.openBox<dynamic>(boxName);
      final store = ContentStore._(box, '$type:$id:');
      if (legacyTitle != null && legacyTitle.isNotEmpty) {
        await store._migrateLegacyBox(legacyTitle);
      }
      return store;
    } catch (e) {
      debugPrint('ContentStore.open failed: $e');
      return null;
    }
  }

  bool get isOpen => _box.isOpen;

  dynamic get(String key, {dynamic defaultValue}) {
    if (!_box.isOpen) return defaultValue;
    return _box.get('$_prefix$key', defaultValue: defaultValue);
  }

  bool containsKey(String key) =>
      _box.isOpen && _box.containsKey('$_prefix$key');

  Future<void> put(String key, dynamic value) async {
    if (!_box.isOpen) return;
    await _box.put('$_prefix$key', value);
  }

  Future<void> delete(String key) async {
    if (!_box.isOpen) return;
    await _box.delete('$_prefix$key');
  }

  /// Intentionally a no-op: the underlying box is shared app-wide.
  Future<void> close() async {}

  /// Copies season/episode from the old per-title box, then deletes it.
  Future<void> _migrateLegacyBox(String title) async {
    if (containsKey('season') || containsKey('episode')) return;
    final legacyName = title.toLowerCase();
    // Old box names could contain characters Hive can't use as a file name.
    if (!RegExp(r'^[a-z0-9 _\-.]+$').hasMatch(legacyName) ||
        legacyName.length > 200) {
      return;
    }
    try {
      if (!await Hive.boxExists(legacyName)) return;
      final legacy = await Hive.openBox(legacyName);
      for (final key in const ['season', 'episode']) {
        final value = legacy.get(key);
        if (value != null) await put(key, value);
      }
      await legacy.deleteFromDisk();
    } catch (e) {
      debugPrint('Legacy box migration for "$title" skipped: $e');
    }
  }
}

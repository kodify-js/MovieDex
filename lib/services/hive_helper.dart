/**
 * Safe Hive helpers.
 *
 * Hive boxes can become corrupted when the OS kills the app in the middle of
 * a write (very common right after a phone restart or a low-memory kill).
 * Opening a corrupted box throws, which used to crash the app on start-up.
 * [HiveHelper.openBox] retries with crash recovery and, as a last resort,
 * deletes and recreates the box so the app can always start.
 *
 * Part of MovieDex - MIT Licensed
 */

import 'dart:io' show FileSystemException;

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

class HiveHelper {
  HiveHelper._();

  static final Map<String, Future<Box<dynamic>>> _opening = {};

  /// Opens (or returns the already open) box [name].
  ///
  /// Concurrent callers share one open operation, a type mismatch never
  /// throws (the already-open box is returned), and corrupted boxes are
  /// recreated instead of crashing the app.
  static Future<Box<T>> openBox<T>(String name) async {
    final key = name.toLowerCase();
    if (Hive.isBoxOpen(key)) {
      return Hive.box<T>(key);
    }
    final pending = _opening[key];
    if (pending != null) {
      return (await pending) as Box<T>;
    }

    final future = _openWithRecovery<T>(key);
    _opening[key] = future;
    try {
      return await future;
    } finally {
      _opening.remove(key);
    }
  }

  static Future<Box<T>> _openWithRecovery<T>(String name) async {
    try {
      return await Hive.openBox<T>(name, crashRecovery: true);
    } on FileSystemException catch (e) {
      // In use by another running copy, or unreadable right now. The data is
      // not corrupted, so never delete it.
      debugPrint('Hive box "$name" is unavailable: $e');
      rethrow;
    } catch (e) {
      debugPrint('Hive box "$name" failed to open ($e) – recreating it');
      try {
        await Hive.deleteBoxFromDisk(name);
      } catch (deleteError) {
        debugPrint('Could not delete corrupted box "$name": $deleteError');
      }
      return Hive.openBox<T>(name);
    }
  }

  /// Synchronous access to an already opened box, or null.
  static Box<T>? boxIfOpen<T>(String name) {
    final key = name.toLowerCase();
    if (!Hive.isBoxOpen(key)) return null;
    try {
      return Hive.box<T>(key);
    } catch (_) {
      return null;
    }
  }

  /// The always-available settings box (opened in main()).
  static Box<dynamic>? get settings => boxIfOpen<dynamic>('settings');

  /// Reads a value from the settings box with a type-safe fallback.
  static T setting<T>(String key, T defaultValue) {
    final value = settings?.get(key);
    return value is T ? value : defaultValue;
  }
}

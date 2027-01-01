import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:moviedex/services/settings_service.dart';

/// Applies the app-wide orientation policy (call on start-up, after leaving a
/// player and after changing the setting).
///
/// Phones (shortest side < 600dp) stay in portrait when
/// "Lock portrait on phones" is enabled; tablets, foldables and desktops may
/// rotate freely.
Future<void> applyOrientationPolicy() async {
  if (!locksPlayerOrientation) return;
  try {
    final view = PlatformDispatcher.instance.implicitView;
    final shortestSide = view == null
        ? 0.0
        : view.physicalSize.shortestSide / view.devicePixelRatio;
    final isPhone = shortestSide > 0 && shortestSide < 600;
    if (isPhone && SettingsService.instance.lockPortraitOnPhones) {
      await SystemChrome.setPreferredOrientations(
          [DeviceOrientation.portraitUp]);
    } else {
      await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
  } catch (e) {
    debugPrint('Could not apply orientation policy: $e');
  }
}

/// Whether players turn the screen here.
bool get locksPlayerOrientation =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

/// Hides the system bars and, with [landscape], turns phones sideways.
Future<void> enterPlayerUi({bool landscape = true}) async {
  try {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (landscape && locksPlayerOrientation) {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }
  } catch (e) {
    debugPrint('Could not enter full screen: $e');
  }
}

/// Restores system UI and orientation after a full-screen player closes.
Future<void> restoreUiAfterPlayer() async {
  try {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual,
        overlays: SystemUiOverlay.values);
  } catch (_) {}
  await applyOrientationPolicy();
}

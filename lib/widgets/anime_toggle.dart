import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:moviedex/services/settings_service.dart';
import 'package:moviedex/widgets/glass.dart';
import 'package:moviedex/widgets/motion.dart';

/// Turns anime mode on and off for Home, Discover and Search.
class AnimeToggle extends StatelessWidget {
  const AnimeToggle({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = SettingsService.instance;
    final accent = Theme.of(context).colorScheme.primary;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final on = settings.animeMode;
        final onAccent =
            ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
                ? Colors.white
                : const Color(0xFF111113);
        return Tooltip(
          message: on ? 'Turn off anime mode' : 'Show only anime',
          child: Semantics(
            button: true,
            toggled: on,
            child: Pressable(
              child: InkWell(
                borderRadius: BorderRadius.circular(24),
                onTap: () {
                  HapticFeedback.selectionClick();
                  settings.setAnimeMode(!on);
                },
                // 48dp target around a smaller pill.
                child: SizedBox(
                  height: 48,
                  child: Center(
                    widthFactor: 1,
                    child: AnimatedContainer(
                      duration: Motion.of(context, Motion.medium),
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: on ? accent : const Color(0x2EFFFFFF),
                        borderRadius: BorderRadius.circular(17),
                      ),
                      child: Center(
                        widthFactor: 1,
                        child: Text(
                          'Anime',
                          maxLines: 1,
                          // The pill has a fixed height.
                          textScaler: MediaQuery.textScalerOf(context)
                              .clamp(maxScaleFactor: 1.3),
                          style: TextStyle(
                            color: on ? onAccent : Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

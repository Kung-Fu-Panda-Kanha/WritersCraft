import 'package:flutter/material.dart';
import '../state/app_state.dart';
import 'music_library_page.dart';

/// Sleek modal soundtrack sheet opened directly from the Floating Music Pill
/// or Studio Tools without leaving your active writing project.
class SoundtrackSheet {
  static Future<void> show(BuildContext context, AppState appState) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final prefs = appState.prefs;
        final cs = Theme.of(ctx).colorScheme;
        return Container(
          height: MediaQuery.of(ctx).size.height * 0.78,
          decoration: BoxDecoration(
            color: Color(prefs.themePreset.cardHex).withOpacity(0.98),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            border: Border.all(color: cs.primary.withOpacity(0.3)),
          ),
          child: Column(
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(top: 10, bottom: 4),
                  decoration: BoxDecoration(
                    color: cs.onSurface.withOpacity(0.22),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              Expanded(
                child: MusicLibraryPage(appState: appState),
              ),
            ],
          ),
        );
      },
    );
  }
}

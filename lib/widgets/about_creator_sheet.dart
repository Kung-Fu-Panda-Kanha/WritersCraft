import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/app_update_service.dart';
import '../state/app_state.dart';

/// Subtle, unobtrusive About & Creator Trademark sheet for NovelCraft™
/// featuring direct clickable Instagram & Telegram links for Panda.
class AboutCreatorSheet extends StatelessWidget {
  final AppState appState;

  const AboutCreatorSheet({super.key, required this.appState});

  static const String creatorPenName = 'Panda';
  static const String instagramUrl =
      'https://www.instagram.com/the_big_fat_panda_po?avpt=cmR1anNjMnJ6a3do';
  static const String telegramUrl = 'https://t.me/The_Big_Fat_Panda_Po';

  static Future<void> show(BuildContext context, AppState appState) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => AboutCreatorSheet(appState: appState),
    );
  }

  Future<void> _openOrCopyLink(
    BuildContext context,
    String label,
    String url,
  ) async {
    final uri = Uri.parse(url);
    try {
      final launched =
          await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (launched) return;
    } catch (_) {}
    await Clipboard.setData(ClipboardData(text: url));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Copied $label link: $url')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final prefs = appState.prefs;
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: Color(prefs.themePreset.cardHex).withOpacity(0.97),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.auto_stories_rounded, color: colorScheme.primary),
              const SizedBox(width: 10),
              const Text(
                'About Writer\'s Craft™',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withOpacity(0.3),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                const Text(
                  "Writer's Craft™",
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  'Created by $creatorPenName',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Version ${AppUpdateService.currentVersion} · © 2026 $creatorPenName. All rights reserved.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: colorScheme.onSurface.withOpacity(0.6),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              dense: true,
              leading: Icon(Icons.system_update_rounded, color: colorScheme.primary),
              title: const Text('Check for Updates',
                  style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text(
                'Installed v${AppUpdateService.currentVersion} · Checks GitHub Releases',
              ),
              trailing: const Icon(Icons.refresh_rounded, size: 17),
              onTap: () async {
                final messenger = ScaffoldMessenger.of(context);
                final info = await AppUpdateService.checkForUpdate(force: true);
                if (!context.mounted) return;
                if (info != null) {
                  Navigator.pop(context);
                  await AppUpdateService.showUpdateDialog(context, info);
                } else {
                  messenger.showSnackBar(
                    const SnackBar(
                      content: Text(
                        "You're on the latest version (v${AppUpdateService.currentVersion})",
                      ),
                    ),
                  );
                }
              },
            ),
          ),
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              dense: true,
              leading:
                  const Icon(Icons.camera_alt_outlined, color: Colors.pinkAccent),
              title: const Text('Instagram',
                  style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text(
                instagramUrl,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11),
              ),
              trailing: Icon(Icons.open_in_new_rounded,
                  size: 16, color: colorScheme.primary),
              onTap: () => _openOrCopyLink(context, 'Instagram', instagramUrl),
            ),
          ),
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              dense: true,
              leading:
                  const Icon(Icons.send_rounded, color: Colors.lightBlueAccent),
              title: const Text('Telegram',
                  style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text(
                't.me/The_Big_Fat_Panda_Po',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11),
              ),
              trailing: Icon(Icons.open_in_new_rounded,
                  size: 16, color: colorScheme.primary),
              onTap: () => _openOrCopyLink(context, 'Telegram', telegramUrl),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Tap either card to open directly',
            style: TextStyle(
              fontSize: 11,
              color: colorScheme.onSurface.withOpacity(0.5),
            ),
          ),
        ],
      ),
    );
  }
}

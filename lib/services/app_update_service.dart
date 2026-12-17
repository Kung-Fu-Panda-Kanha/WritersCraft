import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class AppUpdateInfo {
  final String latestVersion;
  final String releaseTitle;
  final String releaseNotes;
  final String apkDownloadUrl;
  final String releasePageUrl;

  const AppUpdateInfo({
    required this.latestVersion,
    required this.releaseTitle,
    required this.releaseNotes,
    required this.apkDownloadUrl,
    required this.releasePageUrl,
  });
}

/// Zero-dependency GitHub Releases In-App Update Checker & First-Launch "What's New" sheet.
class AppUpdateService {
  static const String currentVersion = '1.3.5';
  static const int currentBuildNumber = 89;
  static const String githubOwner = 'Kung-Fu-Panda-Kanha';
  static const String githubRepo = 'WritersCraft';

  static bool _checkedThisSession = false;

  static const List<(String, String)> whatsNewHighlights = [
    (
      'Studio Neural Voices for Shiori & Full-Cast Reader',
      'Writer\'s Craft now uses Google\'s studio-grade neural voices (Leda for Shiori, Charon for Narrator, plus Aoede, Puck, Orus, Kore, Zephyr, and Fenrir for characters) with lookahead audio streaming and automatic offline fallback.',
    ),
    (
      'More Human Book Narrator Voice',
      'Upgraded the Book Reader voice engine to auto-select HD neural device voices, breathe naturally between sentences, strip symbols/emojis, and use realistic audiobook prosody.',
    ),
    (
      '12-Week Writing Activity Heatmap',
      'Track your daily writing consistency, active days, and best single-day word count in a clean GitHub-style intensity grid inside Studio Settings.',
    ),
    (
      'Shiori Adaptive Memory & Plot-Hole Checker',
      'Shiori now studies your tastes, humor, and writing habits as you chat—adapting to you over time with a transparent Memory Notebook (backed up with your profile) plus 1-tap Plot-Hole checks.',
    ),
    (
      'Portable Offline Backups + v1.1.00 Polish',
      'Export and restore full .json snapshots of your works & profile offline right from Studio Settings, alongside the flush Craft AI composer and clean 3-icon upper dock.',
    ),
  ];

  /// Compares two semantic version strings (e.g. "4.7.0" vs "4.6.1").
  /// Returns true if [remote] is strictly newer than [local].
  static bool isNewerVersion(String remote, String local) {
    List<int> parse(String v) {
      final clean = v.trim().replaceFirst(RegExp(r'^[vV]'), '').split('+').first;
      return clean
          .split('.')
          .map((part) => int.tryParse(part.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
          .toList();
    }

    final r = parse(remote);
    final l = parse(local);
    // Treat legacy pre-release 4.x tags as older than Final Release 1.x–3.x builds.
    if (r.isNotEmpty && l.isNotEmpty && r[0] == 4 && l[0] >= 1 && l[0] < 4) {
      return false;
    }
    final maxLen = r.length > l.length ? r.length : l.length;
    for (int i = 0; i < maxLen; i++) {
      final rv = i < r.length ? r[i] : 0;
      final lv = i < l.length ? l[i] : 0;
      if (rv > lv) return true;
      if (rv < lv) return false;
    }
    return false;
  }

  /// Checks GitHub Releases for a newer version.
  /// Returns [AppUpdateInfo] if an update is available, or null if up-to-date/offline.
  static Future<AppUpdateInfo?> checkForUpdate({bool force = false}) async {
    if (!force && _checkedThisSession) return null;
    _checkedThisSession = true;

    HttpClient? client;
    try {
      client = HttpClient()..connectionTimeout = const Duration(seconds: 7);
      final uri = Uri.parse(
        'https://api.github.com/repos/$githubOwner/$githubRepo/releases/latest',
      );
      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      req.headers.set(HttpHeaders.userAgentHeader, 'WritersCraft/$currentVersion');
      final res = await req.close().timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;

      final body = await res.transform(utf8.decoder).join();
      final data = jsonDecode(body);
      if (data is! Map<String, dynamic>) return null;

      final tag = (data['tag_name'] as String? ?? '').trim();
      if (tag.isEmpty || !isNewerVersion(tag, currentVersion)) return null;

      final releasePageUrl = (data['html_url'] as String? ??
              'https://github.com/$githubOwner/$githubRepo/releases/latest')
          .trim();
      String apkUrl = releasePageUrl;
      final assets = data['assets'];
      if (assets is List) {
        for (final asset in assets) {
          if (asset is Map) {
            final name = (asset['name'] as String? ?? '').toLowerCase();
            final dl = (asset['browser_download_url'] as String? ?? '').trim();
            if (name.endsWith('.apk') && dl.isNotEmpty) {
              apkUrl = dl;
              break;
            }
          }
        }
      }

      final cleanVersion = tag.replaceFirst(RegExp(r'^[vV]'), '');
      final title = (data['name'] as String? ?? "Writer's Craft v$cleanVersion").trim();
      final notes = (data['body'] as String? ?? '').trim();

      return AppUpdateInfo(
        latestVersion: cleanVersion,
        releaseTitle: title.isEmpty ? "Writer's Craft v$cleanVersion" : title,
        releaseNotes: notes.isEmpty
            ? 'New improvements, refinements, and fixes are ready to install.'
            : notes,
        apkDownloadUrl: apkUrl,
        releasePageUrl: releasePageUrl,
      );
    } catch (_) {
      return null;
    } finally {
      client?.close(force: true);
    }
  }

  static Future<void> showUpdateDialog(
    BuildContext context,
    AppUpdateInfo info,
  ) async {
    if (!context.mounted) return;
    final cs = Theme.of(context).colorScheme;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 16),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        decoration: BoxDecoration(
          color: Theme.of(ctx).cardTheme.color ?? cs.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Theme.of(ctx).dividerColor),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: cs.primary.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.system_update_rounded, color: cs.primary, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Update Available',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        'v$currentVersion → v${info.latestVersion}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: cs.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 200),
              child: SingleChildScrollView(
                child: Text(
                  info.releaseNotes,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: cs.onSurface.withOpacity(0.82),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Installs right over your current app — all novels and settings stay safe.',
              style: TextStyle(
                fontSize: 11.5,
                color: cs.onSurface.withOpacity(0.55),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Later'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      final uri = Uri.parse(info.apkDownloadUrl);
                      await launchUrl(uri, mode: LaunchMode.externalApplication);
                    },
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: const Text('Download Update'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static Future<void> showWhatsNewSheet(BuildContext context) async {
    if (!context.mounted) return;
    final cs = Theme.of(context).colorScheme;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 16),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        decoration: BoxDecoration(
          color: Theme.of(ctx).cardTheme.color ?? cs.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Theme.of(ctx).dividerColor),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: cs.primary.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.auto_awesome_rounded, color: cs.primary, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "What's New in Writer's Craft",
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        'Version $currentVersion',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: cs.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ...whatsNewHighlights.map(
              (item) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: cs.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.$1,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            item.$2,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.4,
                              color: cs.onSurface.withOpacity(0.68),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Start Writing'),
            ),
          ],
        ),
      ),
    );
  }
}

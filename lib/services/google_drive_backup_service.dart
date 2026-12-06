import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:google_sign_in/google_sign_in.dart';
import '../models/novel_models.dart';

class DriveBackupBundle {
  final List<NovelProject> novels;
  final Map<String, dynamic>? profile;
  final DateTime? exportedAt;

  const DriveBackupBundle({
    required this.novels,
    this.profile,
    this.exportedAt,
  });

  int get totalWords => novels.fold<int>(0, (s, n) => s + n.totalWordCount);
}

class GoogleBackupAccount {
  final String displayName;
  final String email;
  final String? photoUrl;
  DateTime? lastBackupAt;

  GoogleBackupAccount({
    required this.displayName,
    required this.email,
    this.photoUrl,
    this.lastBackupAt,
  });
}

/// Zero-server cloud backup using the user's own Google Account and private
/// Google Drive `appDataFolder`, with hard timeouts, scope verification,
/// rolling previous-backup safety copy, and local JSON export/import helpers.
class GoogleDriveBackupService {
  static const _backupFileName = 'novelcraft_library_backup.json';
  static const _prevBackupFileName = 'novelcraft_library_backup_prev.json';
  static const _driveAppDataScope =
      'https://www.googleapis.com/auth/drive.appdata';
  static const _netTimeout = Duration(seconds: 20);

  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: <String>['email', _driveAppDataScope],
  );

  GoogleSignInAccount? _currentUser;

  /// Automatically restores an existing Google Sign-In session on app startup.
  Future<GoogleBackupAccount?> restoreSession() async {
    try {
      final account = await _googleSignIn
          .signInSilently(suppressErrors: true)
          .timeout(const Duration(seconds: 10));
      if (account == null) return null;
      _currentUser = account;
      return GoogleBackupAccount(
        displayName: account.displayName ?? account.email.split('@').first,
        email: account.email,
        photoUrl: account.photoUrl,
      );
    } catch (_) {
      return null;
    }
  }

  Future<GoogleBackupAccount?> signIn() async {
    final account =
        await _googleSignIn.signIn().timeout(const Duration(seconds: 45));
    if (account == null) return null;
    _currentUser = account;
    try {
      await _googleSignIn
          .requestScopes([_driveAppDataScope])
          .timeout(const Duration(seconds: 20));
    } catch (_) {}
    return GoogleBackupAccount(
      displayName: account.displayName ?? account.email.split('@').first,
      email: account.email,
      photoUrl: account.photoUrl,
    );
  }

  Future<void> signOut() async {
    try {
      await _googleSignIn.signOut().timeout(const Duration(seconds: 10));
    } catch (_) {}
    _currentUser = null;
  }

  Future<Map<String, String>> _authHeaders({bool forceRefresh = false}) async {
    GoogleSignInAccount? user = _currentUser;
    if (forceRefresh && user != null) {
      try {
        await user.clearAuthCache().timeout(const Duration(seconds: 8));
      } catch (_) {}
    }
    user ??= await _googleSignIn
        .signInSilently(suppressErrors: true)
        .timeout(const Duration(seconds: 12));
    user ??= await _googleSignIn
        .signIn()
        .timeout(const Duration(seconds: 35));
    if (user == null) {
      throw Exception('Google sign-in was cancelled.');
    }
    _currentUser = user;
    try {
      final headers = await user.authHeaders.timeout(const Duration(seconds: 15));
      if (headers.isEmpty) {
        throw Exception('Google authentication token was empty. Please sign out and sign in again.');
      }
      return headers;
    } on TimeoutException {
      throw Exception('Google sign-in timed out. Check your internet and try again.');
    }
  }

  Future<String?> _findFileId(
    Map<String, String> headers,
    String fileName,
  ) async {
    final client = HttpClient()..connectionTimeout = _netTimeout;
    try {
      final uri = Uri.parse(
        'https://www.googleapis.com/drive/v3/files'
        '?spaces=appDataFolder'
        '&orderBy=modifiedTime%20desc'
        '&q=name%3D%27$fileName%27%20and%20trashed%3Dfalse'
        '&fields=files(id,name,modifiedTime,size)',
      );
      final req = await client.getUrl(uri).timeout(_netTimeout);
      headers.forEach((k, v) => req.headers.set(k, v));
      final resp = await req.close().timeout(_netTimeout);
      final body = await resp.transform(utf8.decoder).join().timeout(_netTimeout);
      if (resp.statusCode == 401 || resp.statusCode == 403) {
        throw Exception(
          'Google Drive permission expired (${resp.statusCode}). Tap Disconnect and sign in again.',
        );
      }
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw Exception('Drive lookup failed (${resp.statusCode}).');
      }
      final data = jsonDecode(body) as Map<String, dynamic>;
      final files = data['files'] as List<dynamic>? ?? [];
      if (files.isEmpty) return null;
      return (files.first as Map<String, dynamic>)['id'] as String?;
    } on TimeoutException {
      throw Exception('Google Drive timed out. Check your internet connection and retry.');
    } finally {
      client.close(force: true);
    }
  }

  Future<String?> _downloadFileContent(
    Map<String, String> headers,
    String fileId,
  ) async {
    final client = HttpClient()..connectionTimeout = _netTimeout;
    try {
      final uri = Uri.parse(
        'https://www.googleapis.com/drive/v3/files/$fileId?alt=media',
      );
      final req = await client.getUrl(uri).timeout(_netTimeout);
      headers.forEach((k, v) => req.headers.set(k, v));
      final resp = await req.close().timeout(_netTimeout);
      final body = await resp.transform(utf8.decoder).join().timeout(_netTimeout);
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw Exception('Drive download failed (${resp.statusCode}).');
      }
      return body.trim().isEmpty ? null : body;
    } on TimeoutException {
      throw Exception('Download from Google Drive timed out. Please retry.');
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _uploadFileContent(
    Map<String, String> headers,
    String fileName,
    String jsonPayload, {
    String? existingId,
  }) async {
    final client = HttpClient()..connectionTimeout = _netTimeout;
    try {
      if (existingId != null) {
        final uri = Uri.parse(
          'https://www.googleapis.com/upload/drive/v3/files/$existingId?uploadType=media',
        );
        final req = await client.patchUrl(uri).timeout(_netTimeout);
        headers.forEach((k, v) => req.headers.set(k, v));
        req.headers.set('Content-Type', 'application/json; charset=utf-8');
        req.add(utf8.encode(jsonPayload));
        final resp = await req.close().timeout(_netTimeout);
        final body = await resp.transform(utf8.decoder).join().timeout(_netTimeout);
        if (resp.statusCode < 200 || resp.statusCode >= 300) {
          throw Exception('Drive backup update failed (${resp.statusCode}): $body');
        }
      } else {
        const boundary = 'novelcraft_drive_boundary_2026';
        final metadata = jsonEncode({
          'name': fileName,
          'parents': ['appDataFolder'],
        });
        final multipartBody = '--$boundary\r\n'
            'Content-Type: application/json; charset=UTF-8\r\n\r\n'
            '$metadata\r\n'
            '--$boundary\r\n'
            'Content-Type: application/json; charset=UTF-8\r\n\r\n'
            '$jsonPayload\r\n'
            '--$boundary--';

        final uri = Uri.parse(
          'https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart',
        );
        final req = await client.postUrl(uri).timeout(_netTimeout);
        headers.forEach((k, v) => req.headers.set(k, v));
        req.headers.set('Content-Type', 'multipart/related; boundary=$boundary');
        req.add(utf8.encode(multipartBody));
        final resp = await req.close().timeout(_netTimeout);
        final body = await resp.transform(utf8.decoder).join().timeout(_netTimeout);
        if (resp.statusCode < 200 || resp.statusCode >= 300) {
          throw Exception('Drive backup create failed (${resp.statusCode}): $body');
        }
      }
    } on TimeoutException {
      throw Exception('Upload to Google Drive timed out. Please retry.');
    } finally {
      client.close(force: true);
    }
  }

  /// Serializes library + profile to a portable JSON string (used for both Drive and local file backups).
  static String encodeBackupPayload(
    List<NovelProject> novels, {
    Map<String, dynamic>? profile,
  }) {
    return jsonEncode({
      'version': 2,
      'exportedAt': DateTime.now().toIso8601String(),
      if (profile != null) 'profile': profile,
      'novels': novels.map((n) => n.toJson()).toList(),
    });
  }

  /// Parses a backup JSON string (v1 list or v2 bundle) into a [DriveBackupBundle].
  static DriveBackupBundle? parseBackupPayload(String body) {
    if (body.trim().isEmpty) return null;
    final decoded = jsonDecode(body);
    if (decoded is List) {
      final novels = decoded
          .map((e) => NovelProject.fromJson(e as Map<String, dynamic>))
          .toList();
      return DriveBackupBundle(novels: novels);
    }
    if (decoded is Map<String, dynamic>) {
      final novelsRaw = decoded['novels'] as List<dynamic>? ?? [];
      final novels = novelsRaw
          .map((e) => NovelProject.fromJson(e as Map<String, dynamic>))
          .toList();
      final profileRaw = decoded['profile'];
      final exportedAtRaw = decoded['exportedAt'] as String?;
      return DriveBackupBundle(
        novels: novels,
        profile: profileRaw is Map<String, dynamic> ? profileRaw : null,
        exportedAt: exportedAtRaw != null ? DateTime.tryParse(exportedAtRaw) : null,
      );
    }
    return null;
  }

  static bool _looksLikeStarterOnly(List<NovelProject> novels) {
    if (novels.isEmpty) return true;
    if (novels.length == 1 &&
        novels.first.title.trim() == 'The Glass Horizon' &&
        novels.first.totalWordCount <= 160) {
      return true;
    }
    return false;
  }

  /// Uploads the complete library + Author Profile JSON into Google Drive appDataFolder.
  /// Protects against accidental auto-backup overwrites after a fresh reinstall and
  /// maintains a rolling previous-backup safety copy (`_prevBackupFileName`).
  Future<void> backupLibrary(
    List<NovelProject> novels, {
    Map<String, dynamic>? profile,
    bool isAuto = false,
  }) async {
    Map<String, String> headers = await _authHeaders();
    String? existingId;
    try {
      existingId = await _findFileId(headers, _backupFileName);
    } catch (e) {
      if (e.toString().contains('401')) {
        headers = await _authHeaders(forceRefresh: true);
        existingId = await _findFileId(headers, _backupFileName);
      } else {
        rethrow;
      }
    }

    // Safety check: if an existing cloud backup exists, inspect it before overwriting
    if (existingId != null) {
      try {
        final existingRaw = await _downloadFileContent(headers, existingId);
        if (existingRaw != null) {
          final existingBundle = parseBackupPayload(existingRaw);
          if (existingBundle != null && existingBundle.novels.isNotEmpty) {
            final cloudHasRealWork = !_looksLikeStarterOnly(existingBundle.novels);
            final localIsStarterOnly = _looksLikeStarterOnly(novels);
            if (isAuto && cloudHasRealWork && localIsStarterOnly) {
              // Never let auto-backup overwrite real cloud works with a fresh reinstall starter!
              return;
            }
            // Keep rolling previous-version safety copy when cloud had real work
            if (cloudHasRealWork) {
              final prevId = await _findFileId(headers, _prevBackupFileName);
              await _uploadFileContent(
                headers,
                _prevBackupFileName,
                existingRaw,
                existingId: prevId,
              );
            }
          }
        }
      } catch (_) {}
    }

    final jsonPayload = encodeBackupPayload(novels, profile: profile);
    await _uploadFileContent(
      headers,
      _backupFileName,
      jsonPayload,
      existingId: existingId,
    );
  }

  /// Restores the latest library & Author Profile from Google Drive.
  /// If the primary backup only has the starter sample (e.g. accidental overwrite),
  /// automatically checks the rolling previous-version safety backup too!
  Future<DriveBackupBundle?> restoreLibrary() async {
    Map<String, String> headers = await _authHeaders();
    String? mainId;
    try {
      mainId = await _findFileId(headers, _backupFileName);
    } catch (e) {
      if (e.toString().contains('401')) {
        headers = await _authHeaders(forceRefresh: true);
        mainId = await _findFileId(headers, _backupFileName);
      } else {
        rethrow;
      }
    }

    DriveBackupBundle? mainBundle;
    if (mainId != null) {
      final raw = await _downloadFileContent(headers, mainId);
      if (raw != null) {
        mainBundle = parseBackupPayload(raw);
      }
    }

    // If primary backup is missing or only has the default starter sample, check safety copy
    if (mainBundle == null || _looksLikeStarterOnly(mainBundle.novels)) {
      try {
        final prevId = await _findFileId(headers, _prevBackupFileName);
        if (prevId != null) {
          final prevRaw = await _downloadFileContent(headers, prevId);
          if (prevRaw != null) {
            final prevBundle = parseBackupPayload(prevRaw);
            if (prevBundle != null &&
                prevBundle.novels.isNotEmpty &&
                !_looksLikeStarterOnly(prevBundle.novels)) {
              return prevBundle;
            }
          }
        }
      } catch (_) {}
    }

    return mainBundle;
  }
}

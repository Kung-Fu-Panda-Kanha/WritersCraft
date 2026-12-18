import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import '../models/novel_models.dart';
import '../services/kokoro_voice_service.dart';
import '../state/app_state.dart';

/// Persisted Per-Novel Character & Lore Bible (Characters, Places, Factions, Items).
class LoreBibleSheet extends StatefulWidget {
  final AppState appState;

  const LoreBibleSheet({super.key, required this.appState});

  static Future<void> show(BuildContext context, AppState appState) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => LoreBibleSheet(appState: appState),
    );
  }

  @override
  State<LoreBibleSheet> createState() => _LoreBibleSheetState();
}

class _LoreBibleSheetState extends State<LoreBibleSheet> {
  String _filter = 'All';
  String _query = '';
  static const _categories = ['All', 'Character', 'Place', 'Faction', 'Item'];

  Future<void> _openEditorDialog(NovelProject novel, {LoreEntry? existing}) async {
    String category = existing?.category ?? 'Character';
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final roleCtrl = TextEditingController(text: existing?.role ?? '');
    final traitsCtrl = TextEditingController(text: existing?.traits ?? '');
    final storyCtrl = TextEditingController(text: existing?.backstory ?? '');
    String? portraitPath = existing?.portraitPath;
    int? selectedVoiceSid = existing?.kokoroVoiceSid;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(existing == null ? 'New Lore Entry' : 'Edit ${existing.name}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 6,
                  children: _categories.skip(1).map((cat) {
                    return ChoiceChip(
                      label: Text(cat, style: const TextStyle(fontSize: 11.5)),
                      selected: category == cat,
                      onSelected: (_) => setDlg(() => category = cat),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    GestureDetector(
                      onTap: () async {
                        final res = await FilePicker.platform
                            .pickFiles(type: FileType.image);
                        final f = res?.files.single;
                        if (f?.path == null || f!.size > 8 * 1024 * 1024) return;
                        final docs = await getApplicationDocumentsDirectory();
                        final dir = Directory(
                            '${docs.path}${Platform.pathSeparator}NovelCraft${Platform.pathSeparator}Lore');
                        if (!await dir.exists()) await dir.create(recursive: true);
                        final ext =
                            (f.extension?.isNotEmpty ?? false) ? f.extension! : 'jpg';
                        final dest =
                            '${dir.path}${Platform.pathSeparator}lore_${DateTime.now().millisecondsSinceEpoch}.$ext';
                        await File(f.path!).copy(dest);
                        setDlg(() => portraitPath = dest);
                      },
                      child: CircleAvatar(
                        radius: 26,
                        backgroundImage: (portraitPath != null &&
                                File(portraitPath!).existsSync())
                            ? ResizeImage(
                                FileImage(File(portraitPath!)),
                                width: 200,
                              )
                            : null,
                        child: (portraitPath == null ||
                                !File(portraitPath!).existsSync())
                            ? const Icon(Icons.add_a_photo_outlined, size: 18)
                            : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: nameCtrl,
                        autofocus: true,
                        decoration: const InputDecoration(
                          labelText: 'Name',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: roleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Role / Title (e.g., Protagonist, Capital City)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: traitsCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Key Traits / Tags',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: storyCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Backstory / Lore Notes',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                if (category == 'Character') ...[
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int?>(
                          value: selectedVoiceSid,
                          isDense: true,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Character Voice (Kokoro & Cloud)',
                            prefixIcon: Icon(Icons.record_voice_over_rounded, size: 18),
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: const [
                            DropdownMenuItem<int?>(value: null, child: Text('Auto (Match Gender/Age)', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem<int?>(value: 26, child: Text('George UK · Cloud Orus', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem<int?>(value: 16, child: Text('Michael US · Cloud Charon', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem<int?>(value: 18, child: Text('Puck · Cloud Puck (Youth M)', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem<int?>(value: 17, child: Text('Onyx · Cloud Fenrir (Deep M)', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem<int?>(value: 21, child: Text('Emma · Cloud Aoede (Warm F)', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem<int?>(value: 10, child: Text('Sky · Cloud Kore (Youth F)', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem<int?>(value: 39, child: Text('Nezumi JP · Cloud Leda', overflow: TextOverflow.ellipsis)),
                          ],
                          onChanged: (v) => setDlgState(() => selectedVoiceSid = v),
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton.filledTonal(
                        tooltip: 'Preview Voice',
                        icon: const Icon(Icons.play_arrow_rounded, size: 20),
                        onPressed: () async {
                          final msg = await widget.appState.tts.previewCharacterVoice(
                            kokoroSid: selectedVoiceSid,
                            characterName: nameCtrl.text.trim(),
                            appVoiceEngine: widget.appState.prefs.appVoiceEngine,
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(msg),
                                duration: const Duration(seconds: 2),
                              ),
                            );
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          actions: [
            if (existing != null)
              TextButton(
                onPressed: () {
                  widget.appState.removeLoreEntry(novel, existing.id);
                  Navigator.pop(ctx, false);
                  if (mounted) setState(() {});
                },
                style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
                child: const Text('Delete'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (saved == true && nameCtrl.text.trim().isNotEmpty) {
      HapticFeedback.selectionClick();
      if (existing == null) {
        widget.appState.addLoreEntry(
          novel,
          LoreEntry(
            category: category,
            name: nameCtrl.text.trim(),
            role: roleCtrl.text.trim(),
            traits: traitsCtrl.text.trim(),
            backstory: storyCtrl.text.trim(),
            portraitPath: portraitPath,
            kokoroVoiceSid: category == 'Character' ? selectedVoiceSid : null,
          ),
        );
      } else {
        existing
          ..category = category
          ..name = nameCtrl.text.trim()
          ..role = roleCtrl.text.trim()
          ..traits = traitsCtrl.text.trim()
          ..backstory = storyCtrl.text.trim()
          ..portraitPath = portraitPath
          ..kokoroVoiceSid = category == 'Character' ? selectedVoiceSid : null;
        widget.appState.saveLoreUpdate(novel);
      }
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final novel = widget.appState.activeNovel;
    if (novel == null) return const SizedBox.shrink();
    final prefs = widget.appState.prefs;
    final cs = Theme.of(context).colorScheme;

    final filtered = novel.loreEntries.where((e) {
      if (_filter != 'All' && e.category != _filter) return false;
      if (_query.trim().isNotEmpty) {
        final q = _query.trim().toLowerCase();
        return e.name.toLowerCase().contains(q) ||
            e.role.toLowerCase().contains(q) ||
            e.traits.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    return Container(
      height: MediaQuery.of(context).size.height * 0.84,
      decoration: BoxDecoration(
        color: Color(prefs.themePreset.cardHex).withOpacity(0.98),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
            child: Row(
              children: [
                Icon(Icons.menu_book_rounded, color: cs.primary, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Character & Lore Bible (${novel.loreEntries.length})',
                    style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => _openEditorDialog(novel),
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Add', style: TextStyle(fontSize: 12)),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: 'Search characters, places, traits...',
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                isDense: true,
                filled: true,
                fillColor: cs.onSurface.withOpacity(0.04),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: _categories.map((cat) {
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(cat, style: const TextStyle(fontSize: 11.5)),
                    selected: _filter == cat,
                    onSelected: (_) => setState(() => _filter = cat),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      'No lore entries yet — tap Add to build your cast & world.',
                      style: TextStyle(
                        fontSize: 13,
                        color: cs.onSurface.withOpacity(0.5),
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final entry = filtered[i];
                      final hasPic = entry.portraitPath != null &&
                          File(entry.portraitPath!).existsSync();
                      final Color catAccent;
                      switch (entry.category) {
                        case 'Character':
                          catAccent = const Color(0xFF6366F1);
                          break;
                        case 'Location':
                          catAccent = const Color(0xFF10B981);
                          break;
                        case 'Faction':
                          catAccent = const Color(0xFFF59E0B);
                          break;
                        case 'Magic / Tech':
                          catAccent = const Color(0xFFA855F7);
                          break;
                        case 'Item':
                          catAccent = const Color(0xFF06B6D4);
                          break;
                        default:
                          catAccent = const Color(0xFFF43F5E);
                      }
                      return Material(
                        color: catAccent.withOpacity(0.05),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: catAccent.withOpacity(0.24)),
                        ),
                        child: ListTile(
                          onTap: () => _openEditorDialog(novel, existing: entry),
                          leading: CircleAvatar(
                            backgroundColor: catAccent.withOpacity(0.16),
                            foregroundColor: catAccent,
                            backgroundImage: hasPic
                                ? ResizeImage(
                                    FileImage(File(entry.portraitPath!)),
                                    width: 160,
                                  )
                                : null,
                            child: hasPic
                                ? null
                                : Text(
                                    entry.name.isEmpty
                                        ? '?'
                                        : entry.name[0].toUpperCase(),
                                    style: const TextStyle(fontWeight: FontWeight.w800),
                                  ),
                          ),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  entry.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              if (entry.category == 'Character' && entry.kokoroVoiceSid != null) ...[
                                Container(
                                  margin: const EdgeInsets.only(right: 6),
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: catAccent.withOpacity(0.14),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    KokoroVoiceService.speakerLabelForSid(entry.kokoroVoiceSid!),
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      color: catAccent,
                                    ),
                                  ),
                                ),
                              ],
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: catAccent.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  entry.category.toUpperCase(),
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                    color: catAccent,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          subtitle: Text(
                            [entry.role, entry.traits, entry.backstory]
                                .where((s) => s.trim().isNotEmpty)
                                .join(' · '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurface.withOpacity(0.6),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

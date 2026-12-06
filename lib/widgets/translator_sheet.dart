import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/novel_models.dart';
import '../services/translation_service.dart';
import '../state/app_state.dart';

/// Zero-Backend Multi-Language Translator Sheet:
/// Translates the active page or custom text across 16 languages with 1-tap Copy,
/// Replace Page, or Save as Translated Sub-Page.
class TranslatorSheet extends StatefulWidget {
  final AppState appState;

  const TranslatorSheet({super.key, required this.appState});

  static Future<void> show(BuildContext context, AppState appState) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TranslatorSheet(appState: appState),
    );
  }

  @override
  State<TranslatorSheet> createState() => _TranslatorSheetState();
}

class _TranslatorSheetState extends State<TranslatorSheet> {
  late TextEditingController _sourceCtrl;
  String _targetCode = 'hi';
  String _translated = '';
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final node = widget.appState.activeNodePath?.node;
    _sourceCtrl = TextEditingController(
      text: (node?.plainText ?? '').replaceAll(inlineImageTokenRegex, '').trim(),
    );
  }

  @override
  void dispose() {
    _sourceCtrl.dispose();
    super.dispose();
  }

  Future<void> _translate() async {
    final input = _sourceCtrl.text.trim();
    if (input.isEmpty || _loading) return;
    HapticFeedback.selectionClick();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await TranslationService.translateText(
        text: input,
        targetLangCode: _targetCode,
      );
      if (mounted) {
        setState(() {
          _translated = result;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Could not translate right now (check internet connection): $e';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = widget.appState.prefs;
    final cs = Theme.of(context).colorScheme;
    final node = widget.appState.activeNodePath?.node;
    final targetLang = TranslationService.languages.firstWhere(
      (l) => l.code == _targetCode,
      orElse: () => TranslationService.languages.first,
    );

    return Container(
      height: MediaQuery.of(context).size.height * 0.86,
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
                Icon(Icons.translate_rounded, color: cs.primary, size: 20),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Story Translator',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
              children: [
                // Language selector row
                Row(
                  children: [
                    const Text(
                      'Translate to:',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _targetCode,
                        isDense: true,
                        decoration: InputDecoration(
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                        ),
                        items: TranslationService.languages
                            .map((l) => DropdownMenuItem(
                                  value: l.code,
                                  child: Text('${l.name} (${l.nativeName})',
                                      style: const TextStyle(fontSize: 13)),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _targetCode = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _sourceCtrl,
                  maxLines: 5,
                  decoration: InputDecoration(
                    labelText: 'Source Text (Active Page or Paste Excerpt)',
                    filled: true,
                    fillColor: cs.onSurface.withOpacity(0.04),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _loading ? null : _translate,
                  icon: _loading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.translate_rounded, size: 18),
                  label: Text(_loading
                      ? 'Translating...'
                      : 'Translate to ${targetLang.name}'),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                  ),
                ],
                if (_translated.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cs.onSurface.withOpacity(0.04),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Theme.of(context).dividerColor),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${targetLang.name.toUpperCase()} TRANSLATION',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.1,
                            color: cs.primary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SelectableText(
                          _translated,
                          style: const TextStyle(fontSize: 14.5, height: 1.65),
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () async {
                                await Clipboard.setData(
                                    ClipboardData(text: _translated));
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Translation copied'),
                                    duration: Duration(seconds: 1),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.copy_rounded, size: 15),
                              label: const Text('Copy'),
                            ),
                            if (node != null)
                              FilledButton.tonalIcon(
                                onPressed: () {
                                  widget.appState.addChildNode(
                                    node,
                                    NodeType.unit,
                                    '${node.title} (${targetLang.name})',
                                    initialText: _translated,
                                  );
                                  Navigator.pop(context);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                          'Saved as translated sub-page (${targetLang.name})'),
                                    ),
                                  );
                                },
                                icon: const Icon(Icons.note_add_outlined, size: 15),
                                label: const Text('Save as Sub-Page'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

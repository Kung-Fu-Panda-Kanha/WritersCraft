import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../state/app_state.dart';

/// Futuristic Obsidian Glass 4-Digit Studio PIN Lock Screen for Writer's Craft.
/// Features glowing accent dots, wrong-PIN shake feedback, haptics, and Auto-Lock toggle.
class PinLockOverlay extends StatefulWidget {
  final String expectedPin;
  final VoidCallback onUnlocked;

  const PinLockOverlay({
    super.key,
    required this.expectedPin,
    required this.onUnlocked,
  });

  /// Upgraded Obsidian sheet to enable, change, disable PIN, or toggle Auto-Lock.
  static Future<void> showPinSetupDialog(
    BuildContext context,
    AppState appState,
  ) async {
    final hasPin = (appState.prefs.studioPin ?? '').length == 4;
    final pinCtrl = TextEditingController();
    bool autoLock = appState.prefs.autoLockOnBackground;

    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final cs = Theme.of(ctx).colorScheme;
          return Container(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
            ),
            decoration: BoxDecoration(
              color: Color(appState.prefs.themePreset.cardHex).withOpacity(0.98),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
              border: Border.all(color: cs.primary.withOpacity(0.3)),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: cs.onSurface.withOpacity(0.22),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: cs.primary.withOpacity(0.16),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          hasPin ? Icons.shield_rounded : Icons.lock_outline_rounded,
                          color: cs.primary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              hasPin ? 'Studio Vault PIN (Active)' : 'Enable Studio Vault PIN',
                              style: const TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'Protect your novels, poems & journals with a 4-digit PIN',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: cs.onSurface.withOpacity(0.55),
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
                  const SizedBox(height: 16),
                  TextField(
                    controller: pinCtrl,
                    keyboardType: TextInputType.number,
                    maxLength: 4,
                    obscureText: true,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 22,
                      letterSpacing: 12,
                      fontWeight: FontWeight.w800,
                    ),
                    decoration: InputDecoration(
                      labelText: hasPin ? 'Enter New 4-Digit PIN' : 'Set 4-Digit PIN',
                      filled: true,
                      fillColor: cs.surfaceContainerHighest.withOpacity(0.25),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Auto-Lock When Minimized',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Locks Writer\'s Craft whenever you switch apps',
                      style: TextStyle(fontSize: 11.5),
                    ),
                    value: autoLock,
                    onChanged: (v) {
                      setModalState(() => autoLock = v);
                      appState.updatePreferences(autoLockOnBackground: v);
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (hasPin) ...[
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(ctx, 'disable'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.redAccent,
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: const Text('Disable'),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          onPressed: () => Navigator.pop(ctx, 'save'),
                          icon: const Icon(Icons.check_rounded, size: 18),
                          label: Text(hasPin ? 'Update PIN' : 'Enable PIN Lock'),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    if (action == 'disable') {
      appState.updatePreferences(clearStudioPin: true);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Studio Vault PIN disabled')),
        );
      }
    } else if (action == 'save' && pinCtrl.text.trim().length == 4) {
      appState.updatePreferences(studioPin: pinCtrl.text.trim());
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('4-Digit Studio Vault PIN active')),
        );
      }
    }
  }

  @override
  State<PinLockOverlay> createState() => _PinLockOverlayState();
}

class _PinLockOverlayState extends State<PinLockOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shakeCtrl;
  String _entered = '';
  bool _wrong = false;

  @override
  void initState() {
    super.initState();
    _shakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
  }

  @override
  void dispose() {
    _shakeCtrl.dispose();
    super.dispose();
  }

  void _tapDigit(String d) {
    if (_entered.length >= 4) return;
    HapticFeedback.lightImpact();
    setState(() {
      _wrong = false;
      _entered += d;
    });
    if (_entered.length == 4) {
      if (_entered == widget.expectedPin) {
        HapticFeedback.mediumImpact();
        widget.onUnlocked();
      } else {
        HapticFeedback.heavyImpact();
        _shakeCtrl.forward(from: 0.0);
        setState(() {
          _wrong = true;
          _entered = '';
        });
      }
    }
  }

  void _backspace() {
    if (_entered.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() => _entered = _entered.substring(0, _entered.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: const Color(0xFF07080C),
      body: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -0.45),
            radius: 1.1,
            colors: [
              cs.primary.withOpacity(0.14),
              const Color(0xFF07080C),
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: cs.primary.withOpacity(0.14),
                      border: Border.all(
                        color: (_wrong ? Colors.redAccent : cs.primary)
                            .withOpacity(0.55),
                        width: 1.4,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: (_wrong ? Colors.redAccent : cs.primary)
                              .withOpacity(0.28),
                          blurRadius: 22,
                        ),
                      ],
                    ),
                    child: Icon(
                      _wrong ? Icons.lock_reset_rounded : Icons.shield_outlined,
                      size: 30,
                      color: _wrong ? Colors.redAccent : cs.primary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    "Writer's Craft Vault",
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFE6EAF2),
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _wrong
                        ? 'Incorrect PIN — try again'
                        : 'Enter your 4-digit Studio PIN',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: _wrong
                          ? Colors.redAccent
                          : const Color(0xFF9BA8C7).withOpacity(0.75),
                    ),
                  ),
                  const SizedBox(height: 26),
                  AnimatedBuilder(
                    animation: _shakeCtrl,
                    builder: (_, child) {
                      final dx = math.sin(_shakeCtrl.value * math.pi * 4) *
                          (1.0 - _shakeCtrl.value) *
                          14.0;
                      return Transform.translate(offset: Offset(dx, 0), child: child);
                    },
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(4, (i) {
                        final filled = i < _entered.length;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 140),
                          width: filled ? 16 : 14,
                          height: filled ? 16 : 14,
                          margin: const EdgeInsets.symmetric(horizontal: 11),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: filled ? cs.primary : Colors.transparent,
                            border: Border.all(
                              color: _wrong ? Colors.redAccent : cs.primary,
                              width: 1.6,
                            ),
                            boxShadow: filled
                                ? [
                                    BoxShadow(
                                      color: cs.primary.withOpacity(0.6),
                                      blurRadius: 10,
                                    ),
                                  ]
                                : null,
                          ),
                        );
                      }),
                    ),
                  ),
                  const SizedBox(height: 32),
                  GridView.count(
                    crossAxisCount: 3,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 14,
                    crossAxisSpacing: 18,
                    childAspectRatio: 1.25,
                    children: [
                      for (final d in ['1', '2', '3', '4', '5', '6', '7', '8', '9'])
                        _PinKey(label: d, accent: cs.primary, onTap: () => _tapDigit(d)),
                      const SizedBox.shrink(),
                      _PinKey(label: '0', accent: cs.primary, onTap: () => _tapDigit('0')),
                      InkWell(
                        borderRadius: BorderRadius.circular(32),
                        onTap: _backspace,
                        child: const Center(
                          child: Icon(
                            Icons.backspace_outlined,
                            color: Color(0xFF9BA8C7),
                            size: 22,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PinKey extends StatelessWidget {
  final String label;
  final Color accent;
  final VoidCallback onTap;

  const _PinKey({
    required this.label,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF12151E),
      shape: CircleBorder(
        side: BorderSide(color: accent.withOpacity(0.24), width: 1.1),
      ),
      child: InkWell(
        customBorder: const CircleBorder(),
        splashColor: accent.withOpacity(0.25),
        onTap: onTap,
        child: Center(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: Color(0xFFE6EAF2),
            ),
          ),
        ),
      ),
    );
  }
}

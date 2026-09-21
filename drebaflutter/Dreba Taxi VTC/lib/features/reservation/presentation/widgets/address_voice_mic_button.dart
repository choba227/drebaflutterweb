import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';

/// Bouton micro or — dictée d'adresse (état idle / écoute / chargement).
/// Conservé pour une réinstallation future de la saisie vocale (non affiché).
class AddressVoiceMicButton extends StatefulWidget {
  const AddressVoiceMicButton({
    super.key,
    required this.listening,
    required this.onPressed,
    this.enabled = true,
    this.size = 44,
  });

  final bool listening;
  final bool enabled;
  final VoidCallback onPressed;
  final double size;

  @override
  State<AddressVoiceMicButton> createState() => _AddressVoiceMicButtonState();
}

class _AddressVoiceMicButtonState extends State<AddressVoiceMicButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
  }

  @override
  void didUpdateWidget(AddressVoiceMicButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.listening != widget.listening) _syncPulse();
  }

  void _syncPulse() {
    final reduce =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (widget.listening && !reduce) {
      _pulse.repeat(reverse: true);
    } else {
      _pulse
        ..stop()
        ..value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPulse();
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final listening = widget.listening;
    final bg = listening ? const Color(0xFFE11D48) : AppTheme.accentGold;
    final fg = listening ? Colors.white : AppTheme.primaryBlack;

    return Tooltip(
      message: listening ? 'Arrêter la dictée' : 'Dicter une adresse',
      child: Semantics(
        button: true,
        enabled: widget.enabled,
        label: listening
            ? 'Arrêter la dictée vocale'
            : 'Dicter une adresse',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: widget.enabled
                ? () {
                    HapticFeedbackHelper.light();
                    widget.onPressed();
                  }
                : null,
            child: AnimatedBuilder(
              animation: _pulse,
              builder: (context, child) {
                final t = Curves.easeInOut.transform(_pulse.value);
                return Container(
                  width: widget.size,
                  height: widget.size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: bg,
                    boxShadow: [
                      BoxShadow(
                        color: bg.withValues(alpha: 0.28 + t * 0.22),
                        blurRadius: 10 + t * 8,
                        spreadRadius: listening ? 1 + t * 2 : 0,
                      ),
                    ],
                  ),
                  child: child,
                );
              },
              child: Icon(
                listening ? Icons.stop_rounded : Icons.mic_rounded,
                color: fg,
                size: widget.size * 0.48,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

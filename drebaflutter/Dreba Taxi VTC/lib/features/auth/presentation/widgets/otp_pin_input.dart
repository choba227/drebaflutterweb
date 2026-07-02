import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_theme.dart';

/// Saisie OTP 6 chiffres — style moderne (cases Dréba).
class OtpPinInput extends StatefulWidget {
  const OtpPinInput({
    super.key,
    required this.onCompleted,
    this.onChanged,
    this.enabled = true,
    this.length = 6,
  });

  final ValueChanged<String> onCompleted;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  final int length;

  @override
  State<OtpPinInput> createState() => OtpPinInputState();
}

class OtpPinInputState extends State<OtpPinInput> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void clear() {
    _controller.clear();
    widget.onChanged?.call('');
    setState(() {});
  }

  void requestFocus() => _focusNode.requestFocus();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final code = _controller.text;
    final borderIdle = isDark ? AppTheme.darkBorder : AppTheme.grey300;
    final fill = isDark ? AppTheme.darkCard : AppTheme.grey50;

    return Stack(
      alignment: Alignment.center,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: List.generate(widget.length, (index) {
            final char = index < code.length ? code[index] : '';
            final focused = _focusNode.hasFocus &&
                (index == code.length ||
                    (index == widget.length - 1 &&
                        code.length == widget.length));
            return AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 48,
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: fill,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: focused
                      ? AppTheme.accentGold
                      : (char.isNotEmpty
                          ? AppTheme.primaryOrange.withValues(alpha: 0.55)
                          : borderIdle),
                  width: focused ? 2 : 1,
                ),
                boxShadow: focused
                    ? [
                        BoxShadow(
                          color:
                              AppTheme.primaryOrange.withValues(alpha: 0.18),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Text(
                char,
                style: GoogleFonts.poppins(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            );
          }),
        ),
        Positioned.fill(
          child: TextField(
            controller: _controller,
            focusNode: _focusNode,
            enabled: widget.enabled,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: widget.length,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            showCursor: false,
            enableSuggestions: false,
            autocorrect: false,
            decoration: const InputDecoration(
              border: InputBorder.none,
              counterText: '',
              contentPadding: EdgeInsets.zero,
            ),
            style: const TextStyle(
              color: Colors.transparent,
              fontSize: 1,
            ),
            onChanged: (value) {
              widget.onChanged?.call(value);
              setState(() {});
              if (value.length == widget.length) {
                widget.onCompleted(value);
              }
            },
          ),
        ),
      ],
    );
  }
}

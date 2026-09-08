import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_theme.dart';

/// Saisie OTP 6 chiffres — cases fluides, lisibles (style Uber / Bolt).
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
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      if (mounted) setState(() {});
    });
  }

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
    final borderIdle = isDark ? const Color(0xFF3A3A3A) : const Color(0xFFE8E8E8);
    final fill = isDark ? AppTheme.darkCard : Colors.white;
    final onSurface = theme.colorScheme.onSurface;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final gap = maxW < 340 ? 6.0 : 8.0;
        final boxW = ((maxW - gap * (widget.length - 1)) / widget.length)
            .clamp(36.0, 56.0);
        final boxH = (boxW * 1.22).clamp(48.0, 64.0);

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.enabled ? requestFocus : null,
          child: SizedBox(
            height: boxH,
            width: maxW,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(widget.length, (index) {
                    final char = index < code.length ? code[index] : '';
                    final focused = _focusNode.hasFocus &&
                        widget.enabled &&
                        (index == code.length ||
                            (index == widget.length - 1 &&
                                code.length == widget.length));
                    return Padding(
                      padding: EdgeInsets.only(
                        right: index == widget.length - 1 ? 0 : gap,
                      ),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        width: boxW,
                        height: boxH,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: fill,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: focused
                                ? AppTheme.primaryBlack
                                : (char.isNotEmpty
                                    ? AppTheme.primaryBlack
                                        .withValues(alpha: isDark ? 0.7 : 0.28)
                                    : borderIdle),
                            width: focused ? 2.2 : 1.2,
                          ),
                        ),
                        child: Text(
                          char,
                          style: GoogleFonts.poppins(
                            fontSize: boxW < 42 ? 20 : 24,
                            fontWeight: FontWeight.w600,
                            height: 1,
                            color: onSurface,
                          ),
                        ),
                      ),
                    );
                  }),
                ),
                Positioned.fill(
                  child: Opacity(
                    opacity: 0,
                    child: TextField(
                      controller: _controller,
                      focusNode: _focusNode,
                      enabled: widget.enabled,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      maxLength: widget.length,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      showCursor: false,
                      enableSuggestions: false,
                      autocorrect: false,
                      enableInteractiveSelection: false,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        counterText: '',
                        isCollapsed: true,
                      ),
                      style: const TextStyle(color: Colors.transparent),
                      onChanged: (value) {
                        widget.onChanged?.call(value);
                        setState(() {});
                        if (value.length == widget.length) {
                          widget.onCompleted(value);
                        }
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

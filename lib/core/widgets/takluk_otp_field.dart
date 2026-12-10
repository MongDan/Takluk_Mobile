import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';

/// Input kode OTP 6 digit ala kotak-kotak.
///
/// Menggunakan [TextField] di atas kotak tampilan *tanpa* [InputDecoration]
/// (`decoration: null`) supaya `InputDecorator` dari tema global (fill putih /
/// border ungu / counter) tidak ikut tergambar di atas kotak OTP.
class TaklukOtpField extends StatefulWidget {
  final int length;
  final TextEditingController controller;
  final FocusNode focusNode;
  final String? errorText;
  final bool autofocus;
  final ValueChanged<String> onChanged;

  const TaklukOtpField({
    super.key,
    this.length = 6,
    required this.controller,
    required this.focusNode,
    this.errorText,
    this.autofocus = true,
    required this.onChanged,
  });

  @override
  State<TaklukOtpField> createState() => _TaklukOtpFieldState();
}

class _TaklukOtpFieldState extends State<TaklukOtpField> {
  void _focusInput() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.focusNode.requestFocus();
      if (widget.focusNode.hasFocus) {
        SystemChannels.textInput.invokeMethod<void>('TextInput.show');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: Stack(
        children: [
          // Kotak tampilan digit OTP
          // Jarak antar kotak memakai SizedBox di antara Expanded (bukan
          // padding di dalam kotak) supaya ke-6 kotak selebar sama persis.
          Row(
            children: List.generate(widget.length, (index) {
              final hasChar = widget.controller.text.length > index;
              final isCurrent = widget.controller.text.length == index;
              return <Widget>[
                if (index > 0) const SizedBox(width: 8),
                Expanded(
                  child: GestureDetector(
                    onTap: _focusInput,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      height: 56,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isCurrent
                            ? TaklukColors.primary.withOpacity(0.06)
                            : TaklukColors.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: widget.errorText != null
                              ? TaklukColors.error
                              : (isCurrent
                                    ? TaklukColors.primary
                                    : (hasChar
                                          ? TaklukColors.primary
                                              .withOpacity(0.5)
                                          : TaklukColors.line)),
                          width: isCurrent ? 2 : 1.2,
                        ),
                        boxShadow: isCurrent
                            ? [
                                BoxShadow(
                                  color: TaklukColors.primary.withOpacity(0.16),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ]
                            : null,
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Text(
                            hasChar ? widget.controller.text[index] : '',
                            style: const TextStyle(
                              fontFamily: 'Poppins',
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: TaklukColors.ink,
                            ),
                          ),
                          if (isCurrent &&
                              !hasChar &&
                              widget.errorText == null)
                            Positioned(
                              bottom: 8,
                              child: Container(
                                width: 18,
                                height: 3,
                                decoration: BoxDecoration(
                                  color: TaklukColors.primary,
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ];
            }).expand((widgets) => widgets).toList(),
          ),
          // TextField transparan berukuran penuh di atas kotak.
          // `decoration` sengaja null agar tidak dibuat InputDecorator
          // (menghindari latar putih / border ungu / counter "0/6" dari tema).
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _focusInput,
              child: ColoredBox(
                color: Colors.transparent,
                child: TextField(
                  controller: widget.controller,
                  focusNode: widget.focusNode,
                  autofocus: widget.autofocus,
                  keyboardType: TextInputType.number,
                  maxLength: widget.length,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  enableSuggestions: false,
                  autocorrect: false,
                  showCursor: false,
                  cursorColor: Colors.transparent,
                  enableInteractiveSelection: false,
                  onTap: _focusInput,
                  style: const TextStyle(
                    fontSize: 1,
                    color: Colors.transparent,
                    height: 1,
                  ),
                  onChanged: (v) => widget.onChanged(v),
                  // Kunci perbaikan: tanpa InputDecoration apapun.
                  decoration: null,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
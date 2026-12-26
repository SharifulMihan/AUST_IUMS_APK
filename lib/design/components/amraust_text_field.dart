import 'package:material_ui/material_ui.dart';

import '../theme/app_semantic_colors.dart';
import '../theme/app_typography.dart';
import '../tokens/app_tokens.dart';

/// Outlined 50dp-tall radius-16 text field with label above.
class AmraustTextField extends StatelessWidget {
  const AmraustTextField({
    required this.label,
    super.key,
    this.controller,
    this.hintText,
    this.errorText,
    this.helperText,
    this.obscureText = false,
    this.readOnly = false,
    this.enabled = true,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.prefixIcon,
    this.suffixIcon,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
  });

  final String label;
  final TextEditingController? controller;
  final String? hintText;
  final String? errorText;
  final String? helperText;
  final bool obscureText;
  final bool readOnly;
  final bool enabled;
  final bool autocorrect;
  final bool enableSuggestions;
  final int? maxLines;
  final int? minLines;
  final int? maxLength;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final borderRadius = BorderRadius.circular(AmraustRadii.field);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AmraustText.style(
            size: 15,
            weight: FontWeight.w600,
            height: 1.3,
            color: semantic.ink,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          focusNode: focusNode,
          obscureText: obscureText,
          readOnly: readOnly,
          enabled: enabled,
          autocorrect: autocorrect,
          enableSuggestions: enableSuggestions,
          maxLines: maxLines,
          minLines: minLines,
          maxLength: maxLength,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          autofillHints: autofillHints,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          style: AmraustText.style(
            size: 17,
            weight: FontWeight.w500,
            height: 1.4,
            color: semantic.ink,
          ),
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: AmraustText.style(
              size: 17,
              weight: FontWeight.w400,
              height: 1.4,
              color: semantic.inkMuted,
            ),
            errorText: errorText,
            helperText: helperText,
            helperStyle: AmraustText.rowSubtitle(color: semantic.inkMuted),
            errorStyle: AmraustText.rowSubtitle(color: semantic.danger),
            filled: true,
            fillColor: semantic.surface,
            prefixIcon: prefixIcon,
            suffixIcon: suffixIcon,
            constraints: maxLines == 1
                ? const BoxConstraints(minHeight: AmraustSizes.fieldHeight)
                : null,
            contentPadding: EdgeInsets.symmetric(
              horizontal: 14,
              vertical: maxLines == 1 ? 12 : 14,
            ),
            border: OutlineInputBorder(
              borderRadius: borderRadius,
              borderSide: BorderSide(color: semantic.inkMuted, width: 1.5),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: borderRadius,
              borderSide: BorderSide(color: semantic.inkMuted, width: 1.5),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: borderRadius,
              borderSide: BorderSide(color: semantic.action, width: 1.5),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: borderRadius,
              borderSide: BorderSide(color: semantic.danger, width: 1.5),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: borderRadius,
              borderSide: BorderSide(color: semantic.danger, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import '../shared/theme/context_tokens.dart';
import '../shared/theme/trego_tokens.dart';

/// Shared pieces of the sign-in and password reset forms.

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// One email check for every auth form, so an address accepted on one
/// screen is never rejected on the next. Deliberately loose: Firebase is
/// the real judge, and plus-addresses and long TLDs are valid.
String? validateEmail(String? value) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return 'Please enter your email';
  if (!_emailPattern.hasMatch(v)) return 'Please enter a valid email';
  return null;
}

InputDecoration authInputDecoration(
  BuildContext context, {
  required String label,
  required String hint,
  required IconData icon,
  Widget? suffixIcon,
}) {
  final tokens = context.tokens;
  OutlineInputBorder border(Color color) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.button),
        borderSide: BorderSide(color: color),
      );
  return InputDecoration(
    labelText: label,
    hintText: hint,
    labelStyle: context.typo.body.copyWith(color: tokens.inkMuted),
    hintStyle: context.typo.body.copyWith(color: tokens.inkFaint),
    prefixIcon: Icon(icon, color: tokens.inkMuted),
    suffixIcon: suffixIcon,
    filled: true,
    fillColor: tokens.surface,
    border: border(tokens.border),
    enabledBorder: border(tokens.border),
    focusedBorder: border(tokens.brand),
    errorBorder: border(tokens.danger),
    focusedErrorBorder: border(tokens.danger),
    errorStyle: context.typo.bodySmall.copyWith(color: tokens.danger),
  );
}

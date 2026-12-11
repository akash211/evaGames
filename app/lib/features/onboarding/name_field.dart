import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/local_store.dart';

/// The big friendly name input used by onboarding and the rename sheet.
class NameField extends StatelessWidget {
  const NameField({super.key, required this.controller, required this.onSubmitted, this.autofocus = true});

  final TextEditingController controller;
  final ValueChanged<String> onSubmitted;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: const Key('name_field'),
      controller: controller,
      autofocus: autofocus,
      textAlign: TextAlign.center,
      textCapitalization: TextCapitalization.words,
      textInputAction: TextInputAction.done,
      autocorrect: false,
      enableSuggestions: false,
      maxLength: Profile.maxLength,
      inputFormatters: [LengthLimitingTextInputFormatter(Profile.maxLength)],
      onSubmitted: onSubmitted,
      style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: Palette.plumInk),
      decoration: InputDecoration(
        counterText: '',
        hintText: 'Your name',
        hintStyle: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: Palette.plumInk.withValues(alpha: 0.3)),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: const BorderSide(color: Color(0xFFF6B8CD), width: 3),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: const BorderSide(color: Palette.rubyPink, width: 4),
        ),
      ),
    );
  }
}

/// A big candy-style button (>= 56 dp tall).
class CandyButton extends StatelessWidget {
  const CandyButton({super.key, required this.label, required this.onPressed, this.icon});

  final String label;
  final IconData? icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onPressed,
        child: Container(
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 32),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFFF8DB4), Palette.rubyPink, Palette.deepRuby],
              stops: [0, 0.55, 1],
            ),
            borderRadius: BorderRadius.circular(32),
            boxShadow: [
              BoxShadow(color: Palette.rubyPink.withValues(alpha: 0.4), blurRadius: 14, offset: const Offset(0, 6)),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Colors.white),
              ),
              if (icon != null) ...[const SizedBox(width: 10), Icon(icon, color: Colors.white, size: 30)],
            ],
          ),
        ),
      ),
    );
  }
}

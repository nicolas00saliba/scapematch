import 'package:flutter/material.dart';

/// Campo de senha com mostrar e ocultar.
class SecretPasswordField extends StatefulWidget {
  const SecretPasswordField({
    super.key,
    required this.controller,
    required this.label,
    this.fieldKey,
    this.helperText,
    this.autofillHints,
    this.onSubmitted,
    this.textInputAction,
  });

  final TextEditingController controller;
  final String label;
  final Key? fieldKey;
  final String? helperText;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction? textInputAction;

  @override
  State<SecretPasswordField> createState() => _SecretPasswordFieldState();
}

class _SecretPasswordFieldState extends State<SecretPasswordField> {
  var _obscure = true;

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: widget.fieldKey,
      controller: widget.controller,
      obscureText: _obscure,
      autofillHints: widget.autofillHints,
      textInputAction: widget.textInputAction,
      onSubmitted: widget.onSubmitted,
      decoration: InputDecoration(
        labelText: widget.label,
        helperText: widget.helperText,
        border: const OutlineInputBorder(),
        suffixIcon: IconButton(
          tooltip: _obscure ? 'Mostrar senha' : 'Ocultar senha',
          onPressed: () => setState(() => _obscure = !_obscure),
          icon: Icon(
            _obscure
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
          ),
        ),
      ),
    );
  }
}

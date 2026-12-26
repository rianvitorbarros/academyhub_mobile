import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';

/// Pede um motivo num painel. Nulo quando a pessoa desiste.
Future<String?> askReason(BuildContext context,
        {required String title,
        required String text,
        required String confirm,
        String? hint,
        int minLength = 3,
        List<String> suggestions = const []}) =>
    showAppSheet<String>(
      context,
      title: title,
      builder: (context) => _ReasonForm(
          text: text,
          confirm: confirm,
          hint: hint,
          minLength: minLength,
          suggestions: suggestions),
    );

class _ReasonForm extends StatefulWidget {
  final String text;
  final String confirm;
  final String? hint;
  final int minLength;
  final List<String> suggestions;
  const _ReasonForm(
      {required this.text,
      required this.confirm,
      required this.hint,
      required this.minLength,
      required this.suggestions});

  @override
  State<_ReasonForm> createState() => _ReasonFormState();
}

class _ReasonFormState extends State<_ReasonForm> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final text = _reason.text.trim();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(widget.text, style: appText(15, c.textMid, height: 1.4)),
      const SizedBox(height: 16),
      if (widget.suggestions.isNotEmpty) ...[
        AppChoice<String>(
          options: [for (final item in widget.suggestions) (item, item)],
          value: _reason.text,
          onChanged: (value) => setState(() => _reason.text = value),
        ),
        const SizedBox(height: 16),
      ],
      AppField('Motivo',
          controller: _reason,
          required: true,
          lines: 3,
          hint: widget.hint,
          help: widget.minLength > 3
              ? 'Pelo menos ${widget.minLength} letras.'
              : null,
          capitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() {})),
      AppButton(widget.confirm,
          kind: AppButtonKind.danger,
          expand: true,
          onPressed: text.length < widget.minLength
              ? null
              : () => Navigator.of(context).pop(text)),
    ]);
  }
}

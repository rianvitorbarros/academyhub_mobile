import 'package:academyhub_mobile/util/br_format.dart';
import 'package:academyhub_mobile/util/external_payment_helper.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';

/// Pagamento recebido por fora do banco: forma, data, valor e comprovante.
class ReceivedPayment {
  String method = 'pix';
  DateTime paidAt = DateTime.now();
  PaymentProofFile? proof;
  final amount = TextEditingController();
  final note = TextEditingController();

  int? get cents => parseCents(amount.text);

  void dispose() {
    amount.dispose();
    note.dispose();
  }
}

Future<DateTime?> pickPastDay(BuildContext context, DateTime current) {
  final now = DateTime.now();
  return showDatePicker(
    context: context,
    initialDate: current.isAfter(now) ? now : current,
    firstDate: DateTime(now.year - 6),
    lastDate: now,
    locale: const Locale('pt', 'BR'),
    helpText: 'Quando foi pago?',
  );
}

class ReceivedPaymentFields extends StatelessWidget {
  final ReceivedPayment payment;
  final VoidCallback onChanged;
  final String? amountHelp;
  const ReceivedPaymentFields(
      {super.key,
      required this.payment,
      required this.onChanged,
      this.amountHelp});

  Future<void> _pickProof(BuildContext context) async {
    final proof = await pickPaymentProof(
        (message) => showAppMessage(context, message, error: true));
    if (proof == null) return;
    payment.proof = proof;
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final proof = payment.proof;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppField('Valor recebido',
          controller: payment.amount,
          prefix: 'R\$ ',
          required: true,
          help: amountHelp,
          keyboard: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => onChanged(),
          validator: (text) => (parseCents(text) ?? 0) > 0
              ? null
              : 'Informe o valor recebido, como 560,00.'),
      AppLabeled(
        'Como foi pago',
        child: AppChoice<String>(
          options: [
            for (final item in externalPaymentMethodLabels.entries)
              (item.key, item.value),
          ],
          value: payment.method,
          onChanged: (method) {
            payment.method = method;
            onChanged();
          },
        ),
      ),
      AppTapField('Data do pagamento',
          text: formatDay(payment.paidAt),
          hint: 'Escolher',
          icon: PhosphorIcons.calendar_blank, onTap: () async {
        final day = await pickPastDay(context, payment.paidAt);
        if (day == null) return;
        payment.paidAt = day;
        onChanged();
      }),
      AppTapField('Comprovante (opcional)',
          text: proof == null
              ? null
              : '${proof.name} (${formatPaymentProofSize(proof.size)})',
          hint: 'Anexar foto ou PDF, até 8 MB',
          icon: PhosphorIcons.paperclip,
          onTap: () => _pickProof(context)),
      if (proof != null)
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton('Tirar comprovante',
              compact: true, kind: AppButtonKind.text, onPressed: () {
            payment.proof = null;
            onChanged();
          }),
        ),
      AppField('Observação (opcional)',
          controller: payment.note,
          lines: 2,
          capitalization: TextCapitalization.sentences),
    ]);
  }
}

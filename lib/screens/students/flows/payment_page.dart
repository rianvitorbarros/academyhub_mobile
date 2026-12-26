import 'package:academyhub_mobile/model/invoice_model.dart';
import 'package:academyhub_mobile/screens/students/flows/received_payment.dart';
import 'package:academyhub_mobile/screens/students/student_file.dart';
import 'package:academyhub_mobile/services/invoice_service.dart';
import 'package:academyhub_mobile/util/br_format.dart';
import 'package:academyhub_mobile/util/external_payment_helper.dart';
import 'package:academyhub_mobile/util/student_invoices.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';

/// Baixa manual de uma cobrança em aberto.
class PaymentPage extends StatefulWidget {
  final StudentFile file;
  final Invoice invoice;
  const PaymentPage({super.key, required this.file, required this.invoice});

  @override
  State<PaymentPage> createState() => _PaymentPageState();
}

class _PaymentPageState extends State<PaymentPage> {
  final _form = GlobalKey<FormState>();
  late final _payment = ReceivedPayment()
    ..amount.text = formatAmount(widget.invoice.value / 100);
  bool _saving = false;

  @override
  void dispose() {
    _payment.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final cents = _payment.cents!;
    final confirmed = await confirmAction(context,
        title: 'Registrar pagamento?',
        message: '${invoiceTitle(widget.invoice)}: ${formatCents(cents)} em '
            '${externalPaymentMethodLabels[_payment.method]!.toLowerCase()}, no '
            'dia ${formatDay(_payment.paidAt)}. A cobrança fica paga e o '
            'boleto ou Pix dela é cancelado no banco.',
        confirm: 'Registrar pagamento');
    if (!confirmed || !mounted) return;
    setState(() => _saving = true);
    try {
      final result = await widget.file.invoiceService.registerManualPayment(
        invoiceId: widget.invoice.id,
        token: widget.file.token,
        method: _payment.method,
        paidAt: _payment.paidAt,
        amount: cents,
        note: _payment.note.text,
        proof: _payment.proof,
      );
      if (mounted) Navigator.of(context).pop<ManualPaymentResult>(result);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_saving,
        child: AppPage(
          title: 'Registrar pagamento',
          subtitle: '${invoiceTitle(widget.invoice)} · '
              '${formatCents(widget.invoice.value)}',
          body: Form(
            key: _form,
            child: ReceivedPaymentFields(
                payment: _payment, onChanged: () => setState(() {})),
          ),
          bottom: AppButton('Registrar pagamento',
              expand: true, loading: _saving, onPressed: _save),
        ),
      );
}

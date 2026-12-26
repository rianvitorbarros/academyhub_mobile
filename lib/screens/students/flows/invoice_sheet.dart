import 'package:academyhub_mobile/model/fiscal_document_model.dart';
import 'package:academyhub_mobile/model/invoice_model.dart';
import 'package:academyhub_mobile/screens/students/documents/payment_documents.dart';
import 'package:academyhub_mobile/screens/students/flows/ask_reason.dart';
import 'package:academyhub_mobile/screens/students/flows/issue_note_page.dart';
import 'package:academyhub_mobile/screens/students/flows/note_sheet.dart';
import 'package:academyhub_mobile/screens/students/flows/payment_page.dart';
import 'package:academyhub_mobile/screens/students/student_file.dart';
import 'package:academyhub_mobile/services/invoice_service.dart';
import 'package:academyhub_mobile/util/br_format.dart';
import 'package:academyhub_mobile/util/student_invoices.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Motivos que a API aceita ao cancelar uma cobrança.
const invoiceCancelReasons = {
  'duplicate': 'Cobrança repetida',
  'wrong_amount': 'Valor ou dados errados',
  'enrollment_cancelled': 'Aluno saiu da escola',
  'renegotiated': 'Trocada por outra cobrança',
  'other': 'Outro motivo',
};

enum _Action {
  pay,
  resend,
  copyPix,
  copyBarcode,
  openBoleto,
  note,
  issue,
  receipt, //
  reverse,
  cancel,
}

/// Detalhes de uma cobrança e tudo o que dá para fazer com ela.
Future<void> openInvoice(
    BuildContext context, StudentFile file, Invoice invoice) async {
  final note = file.noteOf(invoice);
  final action = await showAppSheet<_Action>(
    context,
    title: invoiceTitle(invoice),
    subtitle: invoiceDetail(invoice),
    padding: const EdgeInsets.only(bottom: 12),
    builder: (context) =>
        _InvoiceDetails(file: file, invoice: invoice, note: note),
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case _Action.pay:
      final result = await openAppPage<ManualPaymentResult>(
          context, PaymentPage(file: file, invoice: invoice));
      if (result == null) return;
      file.loadInvoices();
      if (!context.mounted) return;
      _tellPayment(context, result, 'Pagamento registrado.');
    case _Action.resend:
      final confirmed = await confirmAction(context,
          title: 'Reenviar cobrança?',
          message: 'O responsável recebe de novo pelo WhatsApp a cobrança de '
              '${invoiceTitle(invoice)}, de ${formatCents(invoice.value)}.',
          confirm: 'Reenviar cobrança');
      if (!confirmed || !context.mounted) return;
      await _try(context, () async {
        final result = await file.invoiceService
            .resendToGuardian(invoiceId: invoice.id, token: file.token);
        if (context.mounted) {
          showAppMessage(context, result.message, error: !result.sent);
        }
      });
    case _Action.copyPix:
      await Clipboard.setData(ClipboardData(text: invoice.pixCode!));
      if (context.mounted) showAppMessage(context, 'Código Pix copiado.');
    case _Action.copyBarcode:
      await Clipboard.setData(ClipboardData(text: _barcode(invoice)));
      if (context.mounted) showAppMessage(context, 'Linha do boleto copiada.');
    case _Action.openBoleto:
      final url = Uri.tryParse(invoice.boletoUrl!);
      final opened = url != null &&
          await launchUrl(url, mode: LaunchMode.externalApplication);
      if (!opened && context.mounted) {
        showAppMessage(context, 'Não foi possível abrir o boleto.',
            error: true);
      }
    case _Action.note:
      await openNote(context, file, note!);
    case _Action.issue:
      await issueNotes(context, file, [invoice.id]);
    case _Action.receipt:
      await openAppPage<void>(context,
          PaymentDocumentPage.receipt(file: file, initial: {invoice.id}));
    case _Action.reverse:
      final reason = await askReason(context,
          title: 'Estornar pagamento',
          text: 'O pagamento de ${formatCents(invoice.value)} deixa de valer e '
              'esta cobrança fica cancelada. O mês volta a ficar livre para '
              'uma nova cobrança ou outro pagamento.',
          hint: 'Lançado no aluno errado…',
          confirm: 'Estornar pagamento');
      if (reason == null || !context.mounted) return;
      await _try(context, () async {
        final result = await file.invoiceService.reverseManualPayment(
            invoiceId: invoice.id, token: file.token, reason: reason);
        file.loadInvoices();
        if (context.mounted) {
          _tellPayment(context, result, 'Pagamento estornado.');
        }
      });
    case _Action.cancel:
      final choice = await _pickCancelReason(context, invoice);
      if (choice == null || !context.mounted) return;
      await _try(context, () async {
        await file.invoiceService.cancelInvoice(
            invoiceId: invoice.id,
            token: file.token,
            reason: choice.reason,
            note: choice.note);
        file.loadInvoices();
        if (context.mounted) showAppMessage(context, 'Cobrança cancelada.');
      });
  }
}

/// Abre a emissão e conta o que saiu dela.
Future<void> issueNotes(
    BuildContext context, StudentFile file, List<String> invoiceIds) async {
  final result = await openAppPage<FiscalIssueResult>(
      context, IssueNotePage(file: file, invoiceIds: invoiceIds));
  // Mesmo saindo sem resposta, a nota pode ter sido criada.
  file.loadNotes();
  if (result == null) return;
  file.clearSelection();
  if (!context.mounted) return;
  int count(FiscalDocumentStatus status) =>
      result.documents.where((item) => item.status == status).length;
  String notes(int n, String one, String many) =>
      n == 1 ? '1 $one' : '$n $many';
  final issued = count(FiscalDocumentStatus.issued);
  final waiting = count(FiscalDocumentStatus.processing);
  final rejected = count(FiscalDocumentStatus.rejected);
  showAppMessage(
      context,
      [
        if (issued > 0) '${notes(issued, 'nota emitida', 'notas emitidas')}.',
        if (waiting > 0)
          '${notes(waiting, 'nota esperando', 'notas esperando')} a prefeitura.',
        if (rejected > 0)
          '${notes(rejected, 'nota recusada', 'notas recusadas')}. Veja o '
              'motivo na aba Notas.',
        ...result.conflicts,
      ].join(' '),
      error: rejected > 0 || result.conflicts.isNotEmpty);
}

void _tellPayment(
    BuildContext context, ManualPaymentResult result, String message) {
  showAppMessage(
      context,
      result.gatewayWarning
          ? '$message O banco não confirmou o cancelamento do boleto ou Pix. '
              'Confira para o responsável não pagar de novo.'
          : message,
      error: result.gatewayWarning);
}

Future<void> _try(BuildContext context, Future<void> Function() task) async {
  final close = showAppProgress(context);
  try {
    await task();
  } catch (error) {
    if (context.mounted) showAppError(context, error);
  } finally {
    close();
  }
}

String _barcode(Invoice invoice) =>
    (invoice.boletoDigitableLine ?? '').isNotEmpty
        ? invoice.boletoDigitableLine!
        : invoice.boletoBarcode ?? '';

class _InvoiceDetails extends StatelessWidget {
  final StudentFile file;
  final Invoice invoice;
  final FiscalDocument? note;
  const _InvoiceDetails(
      {required this.file, required this.invoice, required this.note});

  @override
  Widget build(BuildContext context) {
    final can = file.can;
    final situation = invoiceSituation(invoice);
    final paid = situation == InvoiceFilter.paid;
    final open = situation == InvoiceFilter.overdue ||
        situation == InvoiceFilter.upcoming;
    final manual = invoice.manualPayment;
    final reversed = manual?.reversedAt != null;
    final cancellation = invoice.cancellation;
    final noteValid = hasValidNote(invoice, file.notes.value);

    Widget row(IconData icon, String title, _Action action,
            {String? subtitle, bool destructive = false}) =>
        AppRow(
            icon: icon,
            title: title,
            subtitle: subtitle,
            horizontal: 20,
            destructive: destructive,
            onTap: () => Navigator.of(context).pop(action));

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
        child: Column(children: [
          AppFact('Valor', formatCents(invoice.value)),
          AppFact('Vencimento', formatDay(invoice.dueDate)),
          if (paid && (invoice.paidAmount ?? invoice.value) != invoice.value)
            AppFact('Valor recebido', formatCents(invoice.paidAmount!)),
          if (manual?.enabled == true)
            const AppFact('Registro', 'Baixa manual da escola'),
          if (invoice.description.trim().isNotEmpty)
            AppFact('Descrição', invoice.description),
          if ((manual?.note ?? '').trim().isNotEmpty)
            AppFact('Observação', manual!.note!),
          if ((manual?.receiptFileName ?? '').isNotEmpty)
            AppFact('Comprovante', manual!.receiptFileName!),
          if (reversed)
            AppFact('Estornado em ${formatDay(manual!.reversedAt!.toLocal())}',
                manual.reversalReason ?? '')
          else if (situation == InvoiceFilter.canceled &&
              cancellation?.reason != null)
            AppFact(
                'Motivo do cancelamento',
                [
                  invoiceCancelReasons[cancellation!.reason] ??
                      cancellation.reason!,
                  if ((cancellation.note ?? '').isNotEmpty) cancellation.note!,
                ].join('. ')),
        ]),
      ),
      if (open) ...[
        if (can.manageFinance)
          row(PhosphorIcons.check_circle, 'Registrar pagamento', _Action.pay,
              subtitle: 'Dinheiro, Pix direto, maquininha…'),
        row(PhosphorIcons.whatsapp_logo, 'Reenviar ao responsável',
            _Action.resend),
        if ((invoice.pixCode ?? '').isNotEmpty)
          row(PhosphorIcons.copy, 'Copiar código Pix', _Action.copyPix),
        if (_barcode(invoice).isNotEmpty)
          row(PhosphorIcons.barcode, 'Copiar linha do boleto',
              _Action.copyBarcode),
        if ((invoice.boletoUrl ?? '').isNotEmpty)
          row(PhosphorIcons.file_pdf, 'Abrir boleto', _Action.openBoleto),
        row(PhosphorIcons.prohibit, 'Cancelar cobrança', _Action.cancel,
            destructive: true),
      ],
      if (paid) ...[
        if (can.issueNotes &&
            file.notesKnown &&
            !noteValid &&
            invoice.value > 0)
          row(PhosphorIcons.receipt, 'Emitir nota fiscal', _Action.issue),
        if (note != null)
          row(
              PhosphorIcons.receipt,
              note!.number == null
                  ? 'Nota ${note!.status.label.toLowerCase()}'
                  : 'Nota nº ${note!.number}',
              _Action.note,
              subtitle: 'Ver detalhes da nota'),
        row(PhosphorIcons.file_text, 'Gerar recibo', _Action.receipt),
        if (can.manageFinance && manual?.enabled == true)
          row(PhosphorIcons.arrow_counter_clockwise, 'Estornar pagamento',
              _Action.reverse,
              destructive: true,
              subtitle: noteValid ? 'Cancele a nota antes de estornar' : null),
      ],
    ]);
  }
}

Future<({String reason, String note})?> _pickCancelReason(
        BuildContext context, Invoice invoice) =>
    showAppSheet<({String reason, String note})>(
      context,
      title: 'Cancelar cobrança',
      subtitle: '${invoiceTitle(invoice)} · ${formatCents(invoice.value)}',
      builder: (_) => const _CancelReason(),
    );

class _CancelReason extends StatefulWidget {
  const _CancelReason();

  @override
  State<_CancelReason> createState() => _CancelReasonState();
}

class _CancelReasonState extends State<_CancelReason> {
  String? _reason;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final needsNote = _reason == 'other';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(
          'O boleto ou Pix deixa de valer e o responsável não consegue mais '
          'pagar por ele. Não dá para desfazer.',
          style: appText(15, AppColors.of(context).textMid, height: 1.4)),
      const SizedBox(height: 14),
      AppRows([
        for (final MapEntry(:key, :value) in invoiceCancelReasons.entries)
          AppRadioRow(
              title: value,
              selected: _reason == key,
              onTap: () => setState(() => _reason = key)),
      ]),
      const SizedBox(height: 16),
      if (needsNote)
        AppField('Qual motivo?',
            controller: _note,
            required: true,
            capitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {})),
      AppButton('Cancelar cobrança',
          kind: AppButtonKind.danger,
          expand: true,
          onPressed:
              _reason == null || needsNote && _note.text.trim().length < 3
                  ? null
                  : () => Navigator.of(context)
                      .pop((reason: _reason!, note: _note.text.trim()))),
    ]);
  }
}

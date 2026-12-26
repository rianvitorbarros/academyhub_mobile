import 'package:academyhub_mobile/model/fiscal_document_model.dart';
import 'package:academyhub_mobile/model/invoice_model.dart';
import 'package:academyhub_mobile/model/official_document_models.dart';
import 'package:academyhub_mobile/model/tutor_model.dart';
import 'package:academyhub_mobile/screens/students/documents/document_drafts.dart';
import 'package:academyhub_mobile/screens/students/documents/document_page.dart';
import 'package:academyhub_mobile/screens/students/flows/manual_month_page.dart';
import 'package:academyhub_mobile/screens/students/student_file.dart';
import 'package:academyhub_mobile/util/br_format.dart';
import 'package:academyhub_mobile/util/income_tax_declaration_utils.dart';
import 'package:academyhub_mobile/util/payment_receipt_data.dart';
import 'package:academyhub_mobile/util/student_invoices.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';

/// Escolhas do recibo de pagamento e da declaração para o Imposto de Renda:
/// quem pagou e quais meses entram.
class PaymentDocumentPage extends StatefulWidget {
  final StudentFile file;
  final bool incomeTax;
  final Set<String> initial;
  final OfficialDocumentRequestModel? request;

  const PaymentDocumentPage.receipt(
      {super.key, required this.file, this.initial = const {}, this.request})
      : incomeTax = false;

  const PaymentDocumentPage.incomeTax(
      {super.key, required this.file, this.request})
      : incomeTax = true,
        initial = const {};

  @override
  State<PaymentDocumentPage> createState() => _PaymentDocumentPageState();
}

class _PaymentDocumentPageState extends State<PaymentDocumentPage> {
  List<Invoice>? _all;
  Object? _error;
  late final Set<String> _selected = {...widget.initial};

  /// Meses pagos antes de a escola usar o sistema. Entram só na declaração.
  final List<Invoice> _manual = [];

  late final List<Tutor> _payers = [
    ...receiptPayers(widget.file.student).where(
        (payer) => !widget.incomeTax || payer.id != widget.file.studentId),
  ];
  late String? _payerId = _payers.firstOrNull?.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final file = widget.file;
      final invoices = await file.invoiceService
          .getInvoicesByStudent(studentId: file.studentId, token: file.token);
      if (!mounted) return;
      setState(() {
        final first = _all == null;
        _all = invoices;
        if (first && widget.incomeTax) {
          _selected.addAll(_paid.map((invoice) => invoice.id));
        }
        _selected.removeWhere((id) => !_paid.any((item) => item.id == id));
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  /// Do mais novo para o mais antigo; os já escolhidos ficam no topo.
  List<Invoice> get _paid {
    final paid = [
      ...(_all ?? const <Invoice>[]).where(isIncomeTaxSelectableInvoice),
      ..._manual,
    ];
    paid.sort((a, b) {
      final aFirst = widget.initial.contains(a.id);
      if (aFirst != widget.initial.contains(b.id)) return aFirst ? -1 : 1;
      return b.dueDate.compareTo(a.dueDate);
    });
    return paid;
  }

  /// Mensalidade vencida impede a declaração, como no desktop.
  List<Invoice> get _blocking => widget.incomeTax
      ? [
          for (final invoice in _all ?? const <Invoice>[])
            if (isIncomeTaxBlockingInvoice(invoice, DateTime.now())) invoice,
        ]
      : const [];

  List<Invoice> get _chosen =>
      _paid.where((invoice) => _selected.contains(invoice.id)).toList();

  int get _total => widget.incomeTax
      ? calculateIncomeTaxTotalCents(_chosen)
      : PaymentReceiptData.fromInvoices(_chosen).amountCents;

  Future<void> _addMonth() async {
    final values = _paid.where((invoice) => invoice.value > 0);
    final item = await openAppPage<FiscalManualItem>(
        context,
        ManualMonthPage(
          suggestedCents: values.isEmpty ? null : values.first.value,
          taken: incomeTaxTakenManualIds(_all ?? const [], _manual),
          categories: incomeTaxManualCategories,
          where: 'na declaração',
          showNote: false,
        ));
    if (item == null || !mounted) return;
    final invoice = buildIncomeTaxManualInvoice(item);
    setState(() {
      _manual
        ..removeWhere((existing) => existing.id == invoice.id)
        ..add(invoice);
      _selected.add(invoice.id);
    });
  }

  Future<void> _generate() async {
    final payer = _payers.firstWhere((item) => item.id == _payerId);
    final drafts = DocumentDrafts(widget.file);
    final chosen =
        widget.incomeTax ? sortInvoicesForIncomeTax(_chosen) : _chosen.toList();
    await Navigator.of(context).pushReplacement(appPageRoute<void>(DocumentPage(
      file: widget.file,
      type: widget.incomeTax
          ? OfficialStudentDocumentTypes.incomeTax
          : OfficialStudentDocumentTypes.paymentReceipt,
      request: widget.request,
      build: () => widget.incomeTax
          ? drafts.incomeTax(payer, chosen)
          : drafts.receipt(payer, chosen),
    )));
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final ready = _all != null;
    return AppPage(
      title: widget.incomeTax ? 'Declaração para IRPF' : 'Recibo de pagamento',
      subtitle: widget.file.student.fullName,
      scroll: false,
      body: _error != null
          ? AppStateView.error(_error!, onRetry: _load)
          : !ready
              ? const Padding(
                  padding: EdgeInsets.all(16), child: AppSkeletonList())
              : _payers.isEmpty
                  ? const AppStateView(
                      icon: PhosphorIcons.user,
                      title: 'Falta um responsável',
                      text: 'Vincule quem paga na aba Resumo para gerar este '
                          'documento.')
                  : _blocking.isNotEmpty
                      ? _blocked(c)
                      : _form(c),
      bottom: !ready || _payers.isEmpty || _blocking.isNotEmpty
          ? null
          : Row(children: [
              Expanded(
                child: Text('Total ${formatCents(_total)}',
                    style: appText(15.5, c.text, weight: FontWeight.w700)),
              ),
              const SizedBox(width: 10),
              AppButton('Ver documento',
                  onPressed: _selected.isEmpty ? null : _generate),
            ]),
    );
  }

  Widget _blocked(AppColors c) =>
      ListView(padding: const EdgeInsets.all(16), children: [
        const AppNotice('Há mensalidade vencida',
            tone: AppTone.red,
            text: 'A declaração para o Imposto de Renda só sai depois que as '
                'mensalidades abaixo forem pagas.'),
        const SizedBox(height: 16),
        AppRows([
          for (final invoice in _blocking)
            AppRow(
              title: invoiceTitle(invoice),
              subtitle: invoiceDetail(invoice),
              trailing: Text(formatCents(invoice.value),
                  style: appText(15, c.text, weight: FontWeight.w700)),
            ),
        ]),
      ]);

  Widget _form(AppColors c) {
    final paid = _paid;
    final all = paid.isNotEmpty && _selected.length == paid.length;
    return ListView(padding: const EdgeInsets.all(16), children: [
      AppSelect<String>('Quem pagou',
          value: _payerId,
          options: [
            for (final payer in _payers)
              AppOption(
                  payer.id,
                  payer.fullName,
                  payer.id == widget.file.studentId
                      ? 'Aluno'
                      : widget.file.student.tutors
                          .where((link) => link.tutorInfo.id == payer.id)
                          .firstOrNull
                          ?.relationship),
          ],
          onChanged: (value) => setState(() => _payerId = value)),
      AppSectionTitle('Pagamentos',
          action: paid.length < 2
              ? null
              : all
                  ? 'Limpar'
                  : 'Marcar todos',
          onAction: () => setState(() => all
              ? _selected.clear()
              : _selected.addAll(paid.map((invoice) => invoice.id)))),
      if (paid.isEmpty)
        const AppNotice('Nenhum pagamento registrado',
            tone: AppTone.neutral,
            text: 'Registre o pagamento na aba Financeiro e volte aqui.')
      else
        AppRows([
          for (final invoice in paid)
            AppCheckRow(
              title: invoiceTitle(invoice),
              subtitle: isIncomeTaxManualInvoice(invoice)
                  ? 'Paga antes do sistema'
                  : invoiceDetail(invoice),
              value: formatCents(widget.incomeTax
                  ? invoice.value
                  : PaymentReceiptData.fromInvoices([invoice]).amountCents),
              selected: _selected.contains(invoice.id),
              onTap: () => setState(() => _selected.contains(invoice.id)
                  ? _selected.remove(invoice.id)
                  : _selected.add(invoice.id)),
            ),
        ]),
      if (widget.incomeTax && widget.file.can.manageFinance)
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton('Incluir mês pago antes do sistema',
              icon: PhosphorIcons.plus,
              kind: AppButtonKind.text,
              compact: true,
              onPressed: _addMonth),
        ),
    ]);
  }
}

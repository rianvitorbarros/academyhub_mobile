import 'package:academyhub_mobile/model/invoice_model.dart';
import 'package:academyhub_mobile/screens/students/documents/payment_documents.dart';
import 'package:academyhub_mobile/screens/students/flows/charge_page.dart';
import 'package:academyhub_mobile/screens/students/flows/invoice_sheet.dart';
import 'package:academyhub_mobile/screens/students/student_file.dart';
import 'package:academyhub_mobile/screens/students/tabs/tab_view.dart';
import 'package:academyhub_mobile/util/br_format.dart';
import 'package:academyhub_mobile/util/student_invoices.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';

/// Todas as cobranças do aluno. As pagas podem ser marcadas para emitir nota
/// ou recibo de várias de uma vez.
class FinanceTab extends StatelessWidget {
  final StudentFile file;
  const FinanceTab({super.key, required this.file});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: file, builder: (context, _) => _tab(context));

  Widget _tab(BuildContext context) {
    final selected = file.selectedInvoices;
    return Column(children: [
      Expanded(
        child: TabScroll(
          onRefresh: () => Future.wait([file.loadInvoices(), file.loadNotes()]),
          children: _content(context),
        ),
      ),
      if (selected.isNotEmpty) _SelectionBar(file: file, selected: selected),
    ]);
  }

  List<Widget> _content(BuildContext context) {
    final invoices = file.invoices;
    if (invoices.waiting) return const [AppSkeletonList(count: 7)];
    if (invoices.value == null) {
      return [
        SizedBox(
            height: 420,
            child: AppStateView.error(invoices.error!,
                onRetry: file.loadInvoices)),
      ];
    }
    final all = invoices.value!;
    if (all.isEmpty) {
      return [
        SizedBox(
          height: 420,
          child: AppStateView(
              icon: PhosphorIcons.currency_dollar,
              title: 'Nenhuma cobrança ainda',
              text: 'Gere a primeira cobrança ou registre um pagamento que a '
                  'escola já recebeu.',
              action: 'Nova cobrança',
              onAction: () => openCharge(context, file)),
        ),
      ];
    }
    final shown = file.invoicesIn(file.filter);
    final mixed = shown.any((invoice) => invoice.status == 'paid');
    // Trocou de filtro: abre no que faz sentido, mesmo com as notas chegando.
    final filters = [
      for (final filter in _order)
        if (filter != InvoiceFilter.withoutNote || file.can.issueNotes) filter,
    ];
    return [
      _Summary(file: file, all: all),
      const SizedBox(height: 14),
      if (invoices.error != null)
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: AppNotice('Não foi possível atualizar',
              text: 'As cobranças abaixo podem estar desatualizadas. Puxe a '
                  'tela para tentar de novo.'),
        ),
      Bleed(
        child: AppChipBar<InvoiceFilter>(
          options: [
            for (final filter in filters)
              (
                filter,
                filter.label,
                filter == InvoiceFilter.withoutNote && !file.notesKnown
                    ? null
                    : file.invoicesIn(filter).length
              ),
          ],
          value: file.filter,
          onChanged: file.setFilter,
        ),
      ),
      const SizedBox(height: 14),
      if (file.filter == InvoiceFilter.withoutNote && !file.notesKnown)
        file.notes.error == null
            ? const AppSkeletonList(count: 4)
            : AppNotice('As notas não carregaram',
                tone: AppTone.red,
                text: 'Sem elas não dá para saber quem está sem nota.',
                action: AppButton('Tentar de novo',
                    compact: true,
                    kind: AppButtonKind.outlined,
                    onPressed: file.loadNotes))
      else if (shown.isEmpty)
        AppCard(
          child: Text(_emptyText(file.filter),
              style: appText(14.5, AppColors.of(context).textSoft)),
        )
      else
        AppRows([
          for (final invoice in shown) _row(context, invoice, mixed),
        ]),
    ];
  }

  Widget _row(BuildContext context, Invoice invoice, bool indent) {
    final situation = invoiceSituation(invoice);
    final paid = situation == InvoiceFilter.paid;
    return AppCheckRow(
      title: invoiceTitle(invoice),
      subtitle: invoiceDetail(invoice),
      subtitleColor:
          situation == InvoiceFilter.overdue ? AppColors.of(context).red : null,
      value: file.hideValues ? 'R\$ ••••' : formatCents(invoice.value),
      valueDetail:
          paid && hasValidNote(invoice, file.notes.value) ? 'com nota' : null,
      selected: file.selected.contains(invoice.id),
      onTap: paid ? () => file.toggleSelected(invoice.id) : null,
      indent: indent,
      onOpen: () => openInvoice(context, file, invoice),
    );
  }

  static const _order = [
    InvoiceFilter.all,
    InvoiceFilter.withoutNote,
    InvoiceFilter.paid,
    InvoiceFilter.overdue,
    InvoiceFilter.upcoming,
    InvoiceFilter.canceled,
  ];

  static String _emptyText(InvoiceFilter filter) => switch (filter) {
        InvoiceFilter.paid => 'Nenhuma cobrança paga.',
        InvoiceFilter.withoutNote => 'Todas as cobranças pagas têm nota.',
        InvoiceFilter.overdue => 'Nenhuma cobrança em atraso.',
        InvoiceFilter.upcoming => 'Nenhuma cobrança a vencer.',
        InvoiceFilter.canceled => 'Nenhuma cobrança cancelada.',
        InvoiceFilter.all => 'Nenhuma cobrança.',
      };
}

class _Summary extends StatelessWidget {
  final StudentFile file;
  final List<Invoice> all;
  const _Summary({required this.file, required this.all});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    int sum(InvoiceFilter filter) =>
        file.invoicesIn(filter).fold(0, (total, item) => total + item.value);
    final overdue = file.invoicesIn(InvoiceFilter.overdue).length;
    String money(int cents) =>
        file.hideValues ? 'R\$ ••••' : formatCents(cents);
    return Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
              overdue == 0
                  ? 'Em dia'
                  : overdue == 1
                      ? '1 em atraso'
                      : '$overdue em atraso',
              style: appText(17, overdue == 0 ? c.text : c.red,
                  weight: FontWeight.w700)),
          Text(
              overdue == 0
                  ? '${money(sum(InvoiceFilter.paid))} pagos'
                  : '${money(sum(InvoiceFilter.overdue))} vencidos',
              style: appText(14, c.textSoft)),
        ]),
      ),
      AppIconButton(
          file.hideValues ? PhosphorIcons.eye_slash : PhosphorIcons.eye,
          label: file.hideValues ? 'Mostrar valores' : 'Ocultar valores',
          onPressed: file.toggleValues),
      const SizedBox(width: 6),
      AppButton(
          MediaQuery.sizeOf(context).width < 390 ? 'Cobrança' : 'Nova cobrança',
          icon: PhosphorIcons.plus,
          kind: AppButtonKind.outlined,
          compact: true,
          onPressed: () => openCharge(context, file)),
    ]);
  }
}

class _SelectionBar extends StatelessWidget {
  final StudentFile file;
  final List<Invoice> selected;
  const _SelectionBar({required this.file, required this.selected});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final total = selected.fold<int>(0, (sum, item) => sum + item.value);
    final issuable = [
      for (final invoice in selected)
        if (matchesInvoiceFilter(
            invoice, InvoiceFilter.withoutNote, file.notes.value))
          invoice.id,
    ];
    final receipt = AppButton('Recibo',
        icon: PhosphorIcons.file_text,
        kind: file.can.issueNotes
            ? AppButtonKind.outlined
            : AppButtonKind.primary,
        expand: !file.can.issueNotes,
        onPressed: () => openAppPage<void>(
            context,
            PaymentDocumentPage.receipt(
                file: file, initial: {...file.selected})));
    return AppBottomBar(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Expanded(
            child: Text.rich(TextSpan(children: [
              TextSpan(
                  text: selected.length == 1
                      ? '1 selecionada'
                      : '${selected.length} selecionadas',
                  style: appText(15, c.text, weight: FontWeight.w700)),
              TextSpan(
                  text: file.hideValues ? '' : ' · ${formatCents(total)}',
                  style: appText(15, c.text)),
            ])),
          ),
          AppButton('Limpar',
              kind: AppButtonKind.text,
              compact: true,
              onPressed: file.clearSelection),
        ]),
        const SizedBox(height: 4),
        if (!file.can.issueNotes)
          receipt
        else
          Row(children: [
            receipt,
            const SizedBox(width: 10),
            Expanded(
              child: AppButton(
                  !file.notesKnown
                      ? 'Emitir notas'
                      : issuable.isEmpty
                          ? 'Já têm nota'
                          : issuable.length == selected.length
                              ? issuable.length == 1
                                  ? 'Emitir nota'
                                  : 'Emitir notas'
                              : 'Emitir ${issuable.length} sem nota',
                  icon: PhosphorIcons.receipt,
                  expand: true,
                  onPressed: issuable.isEmpty
                      ? null
                      : () => issueNotes(context, file, issuable)),
            ),
          ]),
      ]),
    );
  }
}

import 'package:academyhub_mobile/model/fiscal_document_model.dart';
import 'package:academyhub_mobile/model/invoice_model.dart';
import 'package:academyhub_mobile/util/student_invoices.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime(2026, 9, 10, 15);

Invoice _invoice(String id, String status, String due, {int value = 56000}) =>
    Invoice.fromJson({
      '_id': id,
      'status': status,
      'dueDate': due,
      'value': value,
      'description': 'Mensalidade',
    });

FiscalDocument _note(String id, String status, List<String> invoices,
        {bool active = true}) =>
    FiscalDocument.fromJson({
      '_id': id,
      'status': status,
      'invoices': invoices,
      'active': active,
    });

void main() {
  bool matches(Invoice invoice, InvoiceFilter filter,
          [List<FiscalDocument>? notes = const []]) =>
      matchesInvoiceFilter(invoice, filter, notes, now: _now);

  test('vence hoje ainda não está em atraso; ontem está', () {
    expect(
        matches(_invoice('a', 'pending', '2026-09-10'), InvoiceFilter.overdue),
        isFalse);
    expect(
        matches(_invoice('a', 'pending', '2026-09-10'), InvoiceFilter.upcoming),
        isTrue);
    expect(
        matches(_invoice('a', 'pending', '2026-09-09'), InvoiceFilter.overdue),
        isTrue);
  });

  test('cada situação cai em um filtro só, e Todas mostra tudo', () {
    final all = [
      _invoice('p', 'paid', '2026-08-10'),
      _invoice('o', 'pending', '2026-08-10'),
      _invoice('u', 'pending', '2026-10-10'),
      _invoice('c', 'canceled', '2026-08-10'),
    ];
    for (final (filter, id) in [
      (InvoiceFilter.paid, 'p'),
      (InvoiceFilter.overdue, 'o'),
      (InvoiceFilter.upcoming, 'u'),
      (InvoiceFilter.canceled, 'c'),
    ]) {
      expect(all.where((i) => matches(i, filter)).map((i) => i.id), [id]);
    }
    expect(all.where((i) => matches(i, InvoiceFilter.all)), hasLength(4));
  });

  test('"Sem nota" tira a paga com nota emitida ou em andamento', () {
    final paid = _invoice('p', 'paid', '2026-08-10');
    bool without(List<FiscalDocument>? notes) =>
        matches(paid, InvoiceFilter.withoutNote, notes);
    expect(without(const []), isTrue);
    expect(
        without([
          _note('n', 'issued', ['p'])
        ]),
        isFalse);
    expect(
        without([
          _note('n', 'processing', ['p'])
        ]),
        isFalse);
    expect(
        without([
          _note('n', 'issued', ['outra'])
        ]),
        isTrue);
    // Recusada ou cancelada não vale como nota.
    expect(
        without([
          _note('n', 'rejected', ['p'])
        ]),
        isTrue);
    expect(
        without([
          _note('n', 'canceled', ['p'], active: false)
        ]),
        isTrue);
    // Notas que não carregaram: não afirma que está sem nota.
    expect(without(null), isFalse);
  });

  test('a nota emitida vence a recusada antiga da mesma mensalidade', () {
    final paid = _invoice('p', 'paid', '2026-08-10');
    final notes = [
      _note('velha', 'rejected', ['p']),
      _note('nova', 'issued', ['p']),
    ];
    expect(noteFor(paid, notes)!.id, 'nova');
    expect(noteFor(paid, [notes.first])!.id, 'velha');
    expect(hasValidNote(paid, [notes.first]), isFalse);
  });
}

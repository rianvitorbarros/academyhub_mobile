import 'package:academyhub_mobile/model/invoice_model.dart';
import 'package:academyhub_mobile/util/income_tax_declaration_utils.dart';

/// Cobranças vencidas e não pagas, da mais antiga para a mais nova. Pagas,
/// canceladas e em compensação não contam.
List<Invoice> overdueInvoices(Iterable<Invoice> invoices, {DateTime? today}) {
  final reference = today ?? DateTime.now();
  return invoices
      .where((invoice) => isIncomeTaxBlockingInvoice(invoice, reference))
      .toList()
    ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
}

/// O aluno tem mensalidade vencida: o Nada Consta não pode sair.
class OverdueInvoicesException implements Exception {
  final List<Invoice> invoices;

  const OverdueInvoicesException(this.invoices);

  @override
  String toString() => invoices.length == 1
      ? 'Há uma mensalidade vencida. O Nada Consta só sai depois que ela for paga.'
      : 'Há ${invoices.length} mensalidades vencidas. O Nada Consta só sai '
          'depois que elas forem pagas.';
}

/// A situação financeira não pôde ser consultada: sem ela, também não sai.
class FinancialCheckUnavailableException implements Exception {
  const FinancialCheckUnavailableException();

  @override
  String toString() =>
      'Não foi possível consultar as mensalidades do aluno. Confira a internet '
      'e tente de novo: sem essa consulta o Nada Consta não é gerado.';
}

/// Consulta as cobranças agora e só devolve quando nenhuma está vencida.
Future<List<Invoice>> requireNothingOverdue(
  Future<List<Invoice>> Function() loadInvoices, {
  DateTime? today,
}) async {
  final List<Invoice> invoices;
  try {
    invoices = await loadInvoices();
  } catch (_) {
    throw const FinancialCheckUnavailableException();
  }
  final overdue = overdueInvoices(invoices, today: today);
  if (overdue.isNotEmpty) throw OverdueInvoicesException(overdue);
  return invoices;
}

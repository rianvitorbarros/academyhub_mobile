import 'dart:async';

import 'package:academyhub_mobile/model/enrollment_model.dart';
import 'package:academyhub_mobile/model/fiscal_document_model.dart';
import 'package:academyhub_mobile/model/invoice_model.dart';
import 'package:academyhub_mobile/model/model_alunos.dart';
import 'package:academyhub_mobile/model/official_document_models.dart';
import 'package:academyhub_mobile/model/pre_enrollment_model.dart';
import 'package:academyhub_mobile/providers/official_documents_provider.dart';
import 'package:academyhub_mobile/screens/students/student_directory.dart';
import 'package:academyhub_mobile/services/guardian_portal_service.dart';
import 'package:academyhub_mobile/services/invoice_service.dart';
import 'package:academyhub_mobile/services/pre_enrollment_service.dart';
import 'package:academyhub_mobile/services/student_fiscal_service.dart';
import 'package:academyhub_mobile/util/student_directory_rules.dart';
import 'package:academyhub_mobile/util/student_invoices.dart';
import 'package:academyhub_mobile/util/student_permissions.dart';
import 'package:flutter/foundation.dart';

/// Um pedaço da ficha: o valor antigo continua na tela enquanto o novo chega.
class Loadable<T> {
  T? value;
  Object? error;
  bool loading = false;
  int _run = 0;

  /// Ainda não há nada para mostrar: a tela põe o esqueleto.
  bool get waiting => value == null && error == null;
}

/// Tudo o que a ficha de um aluno mostra, carregado por partes.
///
/// As abas leem daqui, então trocar de aba não busca de novo, e uma ação
/// atualiza só o que ela mudou.
class StudentFile extends ChangeNotifier {
  StudentFile({
    required this.directory,
    required this.studentId,
    required this.token,
    required this.can,
  }) {
    directory.addListener(_changed);
    documents.addListener(_changed);
  }

  final StudentDirectory directory;
  final String studentId;
  final String token;
  final StudentPermissions can;

  final invoiceService = InvoiceService();
  final fiscalService = StudentFiscalService();
  final documents = OfficialDocumentsProvider();

  final invoices = Loadable<List<Invoice>>();
  final notes = Loadable<List<FiscalDocument>>();
  final portal = Loadable<Map<String, GuardianPortalAccess>>();
  final next = Loadable<PreEnrollment>();
  bool _documentsLoaded = false;
  bool _disposed = false;

  // Escolhas da pessoa na aba Financeiro, mantidas ao trocar de aba.
  InvoiceFilter filter = InvoiceFilter.all;
  final Set<String> selected = {};
  bool hideValues = false;

  StudentEntry get entry => directory.entryOf(studentId)!;
  Student get student => entry.student;
  Enrollment? get enrollment => entry.enrollment;
  bool get exists => directory.entryOf(studentId) != null;

  /// Verdadeiro quando os pedidos e documentos já podem ser mostrados.
  bool get documentsReady => _documentsLoaded && documents.loadError == null;
  Object? get documentsError => documents.loadError;

  /// Pedidos que esperam alguma ação da escola.
  List<OfficialDocumentRequestModel> get openRequests => [
        for (final request in documents.requests)
          if (const {
            OfficialDocumentRequestStatuses.requested,
            OfficialDocumentRequestStatuses.underReview,
            OfficialDocumentRequestStatuses.approved,
            OfficialDocumentRequestStatuses.awaitingSignature,
            OfficialDocumentRequestStatuses.signed,
          }.contains(request.status))
            request,
      ];

  /// Nota que vale para a cobrança: a ativa, ou a última recusada.
  FiscalDocument? noteOf(Invoice invoice) => noteFor(invoice, notes.value);

  /// Só dá para saber quem está sem nota depois de as notas chegarem.
  bool get notesKnown => notes.value != null;

  List<Invoice> invoicesIn(InvoiceFilter filter) => [
        for (final invoice in invoices.value ?? const <Invoice>[])
          if (matchesInvoiceFilter(invoice, filter, notes.value)) invoice,
      ];

  List<Invoice> get selectedInvoices => [
        for (final invoice in invoices.value ?? const <Invoice>[])
          if (selected.contains(invoice.id)) invoice,
      ];

  void setFilter(InvoiceFilter value) {
    filter = value;
    _changed();
  }

  void toggleSelected(String id) {
    selected.contains(id) ? selected.remove(id) : selected.add(id);
    _changed();
  }

  void clearSelection() {
    selected.clear();
    _changed();
  }

  void toggleValues() {
    hideValues = !hideValues;
    _changed();
  }

  /// Carrega a ficha inteira. As partes chegam sozinhas, sem uma travar a outra.
  Future<void> loadAll() => Future.wait([
        loadInvoices(),
        loadNotes(),
        loadDocuments(),
        loadPortal(),
        loadNext(),
      ]);

  Future<void> loadInvoices() => _load(invoices, () async {
        final list = await invoiceService.getInvoicesByStudent(
            studentId: studentId, token: token);
        list.sort((a, b) => b.dueDate.compareTo(a.dueDate));
        selected.removeWhere((id) => !list.any((item) => item.id == id));
        return list;
      });

  Future<void> loadNotes() async {
    if (!can.issueNotes) return;
    await _load(notes, () async {
      final list =
          await fiscalService.listByStudent(token: token, studentId: studentId);
      return sortNotes(list);
    });
  }

  Future<void> loadDocuments() async {
    try {
      await documents.loadForStudent(
          token: token, studentId: studentId, forceRefresh: true);
    } catch (_) {
      // A mensagem fica em [documentsError] e a ficha mostra "Tentar de novo".
    }
    _documentsLoaded = true;
    _changed();
  }

  Future<void> loadPortal() async {
    if (!can.portalAccess) return;
    await _load(
        portal, () => GuardianPortalService().accessesOf(studentId, token));
  }

  Future<void> loadNext() async {
    if (!can.preEnroll) return;
    await _load(next, () => PreEnrollmentService().status(token, studentId));
  }

  /// Cadastro e matrículas; a lista de alunos acompanha.
  Future<void> refreshStudent() => directory.refreshStudent(studentId, token);

  Future<void> _load<T>(Loadable<T> part, Future<T> Function() fetch) async {
    final run = ++part._run;
    part.loading = true;
    _changed();
    try {
      final value = await fetch();
      if (run != part._run) return;
      part.value = value;
      part.error = null;
    } catch (error) {
      if (run != part._run) return;
      part.error = error;
    }
    part.loading = false;
    _changed();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    directory.removeListener(_changed);
    documents.removeListener(_changed);
    documents.dispose();
    super.dispose();
  }
}

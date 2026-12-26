import 'dart:typed_data';

import 'package:academyhub_mobile/config/api_config.dart';
import 'package:academyhub_mobile/model/academic_record_model.dart';
import 'package:academyhub_mobile/model/student_attendance_report_model.dart';
import 'package:academyhub_mobile/model/enrollment_model.dart';
import 'package:academyhub_mobile/model/invoice_model.dart';
import 'package:academyhub_mobile/model/official_document_models.dart';
import 'package:academyhub_mobile/model/school_model.dart';
import 'package:academyhub_mobile/model/school_transcript_model.dart';
import 'package:academyhub_mobile/model/schoolyear_model.dart';
import 'package:academyhub_mobile/model/term_model.dart';
import 'package:academyhub_mobile/model/tutor_model.dart';
import 'package:academyhub_mobile/screens/students/student_file.dart';
import 'package:academyhub_mobile/services/attendance_service.dart';
import 'package:academyhub_mobile/services/enrollment_service.dart';
import 'package:academyhub_mobile/services/pdf_generator_service.dart';
import 'package:academyhub_mobile/services/re_enrollment_request_service.dart';
import 'package:academyhub_mobile/services/report_card_service.dart';
import 'package:academyhub_mobile/services/school_service.dart';
import 'package:academyhub_mobile/services/schoolyear_service.dart';
import 'package:academyhub_mobile/services/term_service.dart';
import 'package:academyhub_mobile/util/billing_competence.dart';
import 'package:academyhub_mobile/util/br_format.dart';
import 'package:academyhub_mobile/util/next_year_seat_reservation.dart';
import 'package:academyhub_mobile/util/overdue_invoices.dart';
import 'package:academyhub_mobile/util/payment_receipt_data.dart';
import 'package:academyhub_mobile/util/student_directory_rules.dart';
import 'package:academyhub_mobile/util/transfer_declaration_text.dart';
import 'package:academyhub_mobile/widgets/transcript_pdf_generator.dart';

/// Falta um dado no cadastro; a mensagem diz qual e onde corrigir.
class DocumentBlockedException implements Exception {
  final String message;
  const DocumentBlockedException(this.message);

  @override
  String toString() => message;
}

/// PDF pronto, ainda sem assinatura.
class DocumentDraft {
  final String type;
  final Uint8List bytes;
  final String fileName;
  const DocumentDraft(
      {required this.type, required this.bytes, required this.fileName});
}

/// Monta os nove documentos do aluno, com as mesmas regras do desktop.
class DocumentDrafts {
  final StudentFile file;
  DocumentDrafts(this.file);

  final _pdf = PdfGeneratorService();
  final _reportCards = ReportCardService(baseUrl: ApiConfig.baseUrl);

  String _fileName(String kind) {
    final name = foldText(file.student.fullName)
        .split(RegExp(r'[^a-z0-9]+'))
        .where((word) => word.isNotEmpty)
        .map((word) => word[0].toUpperCase() + word.substring(1))
        .join('_');
    final day = formatDay(DateTime.now()).replaceAll('/', '-');
    return '${kind}_${name}_$day.pdf';
  }

  DocumentDraft _draft(String type, String kind, Uint8List bytes) =>
      DocumentDraft(type: type, bytes: bytes, fileName: _fileName(kind));

  /// Sempre do servidor: a logo e o endereço podem ter mudado.
  Future<SchoolModel> _school() =>
      SchoolService().getSchool(file.student.schoolId, file.token);

  Enrollment _enrollment() =>
      file.enrollment ??
      (throw const DocumentBlockedException(
          'O aluno está sem turma. Matricule o aluno na aba Resumo para '
          'gerar este documento.'));

  /// Ano letivo da matrícula ativa; nulo quando ela não informa.
  int? get _academicYear {
    final enrollment = file.enrollment;
    if (enrollment == null) return null;
    if (enrollment.academicYear > 0) return enrollment.academicYear;
    final year = enrollment.classInfo.schoolYear;
    return year > 0 ? year : null;
  }

  Future<DocumentDraft> enrollmentConfirmation() async => _draft(
      OfficialStudentDocumentTypes.enrollmentConfirmation,
      'Declaracao_Matricula',
      await _pdf.generateEnrollmentConfirmation(file.student, await _school(),
          academicYear: _academicYear));

  Future<DocumentDraft> attendance() async {
    final enrollment = _enrollment();
    final school = await _school();
    StudentAttendanceHistoryReport? report;
    final classId = enrollment.classInfo.id.trim();
    if (classId.isNotEmpty) {
      try {
        final found = await AttendanceService().getStudentHistoryReport(
            classId: classId, studentId: file.studentId);
        bool same(String id, String expected) =>
            id.trim().isEmpty || id.trim() == expected;
        if (same(found.classInfo.id, classId) &&
            same(found.student.id, file.studentId)) {
          report = found;
        }
      } catch (_) {
        // Sem a frequência, a declaração sai com o texto que não cita números.
      }
    }
    return _draft(
        OfficialStudentDocumentTypes.schoolAttendanceDeclaration,
        'Declaracao_Frequencia_Escolar',
        await _pdf.generateSchoolAttendanceDeclaration(
          student: file.student,
          className: enrollment.classInfo.name,
          gradeName: enrollment.classInfo.grade,
          schoolYear: _academicYear?.toString() ?? 'Não informado',
          school: school,
          attendanceReport: report,
        ));
  }

  /// A vaga vem da matrícula já feita no ano seguinte ou da rematrícula
  /// aprovada, nunca da matrícula atual.
  Future<DocumentDraft> preEnrollment() async {
    final school = await _school();
    final (enrollments, requests) = await (
      EnrollmentService()
          .getEnrollments(file.token, filter: {'student': file.studentId}),
      ReEnrollmentRequestService()
          .list(file.token, filters: {'studentId': file.studentId}),
    ).wait;
    final year = DateTime.now().year;
    final result = resolveNextYearSeatReservation(
        enrollments: enrollments, requests: requests, currentYear: year);
    final reservation = result.reservation;
    if (reservation == null) {
      throw DocumentBlockedException(result.blockingMessage!);
    }
    final current = enrollments
        .where((item) => item.academicYear == year && item.status == 'Ativa')
        .lastOrNull;
    return _draft(
        OfficialStudentDocumentTypes.preEnrollmentDeclaration,
        'Declaracao_Pre_Matricula_${reservation.academicYear}',
        await _pdf.generatePreEnrollmentDeclaration(
          student: file.student,
          school: school,
          reservation: reservation,
          currentClassName: current?.classInfo.name,
          currentGradeName: current?.classInfo.grade,
          currentAcademicYear: current?.academicYear,
        ));
  }

  Future<DocumentDraft> incomeTax(Tutor tutor, List<Invoice> invoices) async =>
      _draft(
          OfficialStudentDocumentTypes.incomeTax,
          'Declaracao_IRPF',
          await _pdf.generateIncomeTaxPdf(
              file.student, tutor, invoices, await _school()));

  Future<DocumentDraft> enrollmentStatus() async {
    final enrollment = _enrollment();
    final school = await _school();
    final today = DateTime.now();
    TermModel? current;
    try {
      final day = _day(today);
      current = (await _terms(today))
          .where((term) =>
              !day.isBefore(_day(term.startDate)) &&
              !day.isAfter(_day(term.endDate)))
          .firstOrNull;
    } catch (_) {
      // Sem calendário, a declaração sai sem citar o bimestre.
    }
    return _draft(
        OfficialStudentDocumentTypes.enrollmentStatus,
        'Declaracao_Cursando',
        await _pdf.generateEnrollmentStatusPdf(
          file.student,
          enrollment.classInfo.grade,
          school,
          academicYear: _academicYear ?? today.year,
          currentTerm: current,
          issueDate: today,
        ));
  }

  /// Consulta as mensalidades na hora: com alguma vencida, ou sem a consulta,
  /// o documento não sai.
  Future<DocumentDraft> nothingPending() async {
    final enrollment = _enrollment();
    final invoices = await requireNothingOverdue(() => file.invoiceService
        .getInvoicesByStudent(studentId: file.studentId, token: file.token));
    return _draft(
        OfficialStudentDocumentTypes.nothingPending,
        'Nada_Consta',
        await _pdf.generateNothingPendingPdf(
            file.student, enrollment.classInfo.grade, await _school(),
            invoices: invoices, academicYear: _academicYear));
  }

  void checkTransfer() {
    _enrollment();
    if (file.student.tutors.isEmpty) {
      throw const DocumentBlockedException(
          'Vincule um responsável na aba Resumo antes de gerar a '
          'transferência.');
    }
  }

  /// Total de etapas do ano e quantas já terminaram, pelo calendário.
  Future<({int total, int? completed})> transferTerms() async {
    try {
      final today = DateTime.now();
      final terms = await _terms(today);
      return (
        total: terms.length >= 2 && terms.length <= 4 ? terms.length : 4,
        completed: terms.isEmpty
            ? null
            : terms.where((term) => term.endDate.isBefore(today)).length,
      );
    } catch (_) {
      return (total: 4, completed: null);
    }
  }

  Future<DocumentDraft> transfer(TransferDeclarationOptions options) async {
    checkTransfer();
    final enrollment = _enrollment();
    final today = DateTime.now();
    return _draft(
        OfficialStudentDocumentTypes.transferDeclaration,
        'Declaracao_Transferencia',
        await _pdf.generateTransferDeclaration(
          student: file.student,
          className: enrollment.classInfo.name,
          gradeName: enrollment.classInfo.grade,
          academicYear: '${_academicYear ?? today.year}',
          school: await _school(),
          options: options,
          issueDate: today,
        ));
  }

  Future<DocumentDraft> receipt(Tutor payer, List<Invoice> invoices) async {
    final data = PaymentReceiptData.fromInvoices(invoices);
    final enrollment = file.enrollment;
    return _draft(
        OfficialStudentDocumentTypes.paymentReceipt,
        'Recibo_Pagamento',
        await _pdf.generatePaymentReceipt(
          student: file.student,
          payerTutor: payer,
          amount: data.amountCents / 100,
          referenceText: data.reference,
          competence: data.competence,
          paymentDate: data.paymentDate,
          receiptNumber:
              DateTime.now().millisecondsSinceEpoch.toString().substring(6),
          gradeName: await _gradesOf(data.years),
          academicYear: data.years.join(' e '),
          attestsEnrollment: data.years.length == 1 &&
              data.years.first == enrollment?.academicYear,
          items: data.items,
          currentGradeName: enrollment?.classInfo.grade,
          school: await _school(),
        ));
  }

  /// Série de cada ano pago. Cobrança de outro ano não repete a turma atual.
  Future<String> _gradesOf(List<int> years) async {
    final enrollment = file.enrollment;
    BillingContext? billing;
    if (years.any((year) => year != enrollment?.academicYear)) {
      try {
        billing = await file.invoiceService
            .getBillingContext(studentId: file.studentId, token: file.token);
      } catch (_) {
        // Sem o contexto, a série desses anos sai como não informada.
      }
    }
    return years.map((year) {
      if (enrollment?.academicYear == year) return enrollment!.classInfo.grade;
      return billing?.yearOf(year)?.gradeName ??
          (year > DateTime.now().year ? 'A definir' : 'Não informado');
    }).join(' / ');
  }

  Future<DocumentDraft> transcript({
    required TranscriptPageOrientation orientation,
    required bool withTermGrades,
  }) async {
    final student = file.student;
    final records = [...student.academicHistory]
      ..sort((a, b) => a.schoolYear.compareTo(b.schoolYear));
    if (records.isEmpty) {
      throw const DocumentBlockedException(
          'Cadastre pelo menos um ano no histórico antes de gerar.');
    }
    final school = await _school();
    final missing = [
      if ((student.enrollmentNumber ?? '').trim().isEmpty)
        'a matrícula do aluno',
      if ((school.inepCode ?? '').trim().isEmpty) 'o código INEP da escola',
      if ((school.address?.city ?? '').trim().isEmpty) 'a cidade da escola',
    ];
    if (missing.isNotEmpty) {
      throw DocumentBlockedException(
          'Falta ${missing.join(' e ')}. Preencha no cadastro e tente de novo.');
    }

    Future<SchoolTranscriptModel> grades(int year) =>
        _reportCards.getStudentHistory(
            token: file.token, studentId: student.id, schoolYear: year);
    SchoolTranscriptModel? moved;
    final transfer = records.where((item) => item.isTransferred).lastOrNull;
    if (transfer != null) {
      final found = await grades(transfer.schoolYear);
      if (found.subjects.isNotEmpty) moved = found;
    }
    SchoolTranscriptModel? terms;
    if (withTermGrades) {
      terms = await grades(_academicYear ?? DateTime.now().year);
      if (terms.subjects.isEmpty) {
        throw const DocumentBlockedException(
            'Não há notas bimestrais lançadas para incluir. Desligue essa '
            'opção ou lance as notas.');
      }
    }
    return _draft(
        OfficialStudentDocumentTypes.schoolTranscript,
        'Historico',
        await _pdf.generateSchoolTranscript(
          student,
          records,
          school,
          transferTranscript: moved,
          bimonthlyTranscript: terms,
          pageOrientation: needsLandscape(records)
              ? TranscriptPageOrientation.landscape
              : orientation,
        ));
  }

  static bool needsLandscape(List<AcademicRecord> records) =>
      transcriptRequiresLandscape(records);

  static DateTime _day(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  /// Etapas letivas do ano em vigor, por ordem de início.
  Future<List<TermModel>> _terms(DateTime when) async {
    final day = _day(when);
    final years = await SchoolYearService().find(file.token, {});
    SchoolYearModel? year = years
        .where((item) =>
            !day.isBefore(_day(item.startDate)) &&
            !day.isAfter(_day(item.endDate)))
        .firstOrNull;
    year ??= years.where((item) => item.year == _academicYear).firstOrNull;
    if (year == null) return const [];
    final terms =
        await TermService().find(file.token, {'schoolYearId': year.id});
    return terms.where((term) => term.tipo == 'Letivo').toList()
      ..sort((a, b) => a.startDate.compareTo(b.startDate));
  }
}

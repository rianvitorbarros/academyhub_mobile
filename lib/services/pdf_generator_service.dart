// lib/services/pdf_generator_service.dart

import 'package:academyhub_mobile/model/academic_record_model.dart';
import 'package:academyhub_mobile/model/student_attendance_report_model.dart';
import 'package:academyhub_mobile/model/invoice_model.dart';
import 'package:academyhub_mobile/model/model_alunos.dart';
import 'package:academyhub_mobile/model/school_model.dart';
import 'package:academyhub_mobile/model/school_transcript_model.dart';
import 'package:academyhub_mobile/model/term_model.dart';
import 'package:academyhub_mobile/model/tutor_model.dart';
import 'package:academyhub_mobile/services/official_document_pdf_layout.dart';
import 'package:academyhub_mobile/services/school_logo_loader.dart';
import 'package:academyhub_mobile/widgets/transcript_pdf_generator.dart';
import 'package:academyhub_mobile/util/income_tax_declaration_utils.dart';
import 'package:academyhub_mobile/util/overdue_invoices.dart';
import 'package:academyhub_mobile/util/next_year_seat_reservation.dart';
import 'package:academyhub_mobile/util/currency_words.dart';
import 'package:academyhub_mobile/util/payment_receipt_data.dart';
import 'package:academyhub_mobile/util/pre_enrollment_declaration_text.dart';
import 'package:academyhub_mobile/util/school_attendance_declaration_text.dart';
import 'package:academyhub_mobile/util/transfer_declaration_text.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/widgets.dart' as pw;

class _EnrollmentStatusCurrentPeriodInfo {
  final String currentPeriodLabel;
  final String currentPeriodRangeLabel;
  final String progressLabel;

  const _EnrollmentStatusCurrentPeriodInfo({
    required this.currentPeriodLabel,
    required this.currentPeriodRangeLabel,
    required this.progressLabel,
  });
}

class PdfGeneratorService {
  final SchoolLogoLoader _logoLoader;

  PdfGeneratorService({SchoolLogoLoader? logoLoader})
      : _logoLoader = logoLoader ?? SchoolLogoLoader();

  // --- HELPERS DE GÊNERO ---
  bool _isFemale(Student student) {
    return student.gender.toLowerCase().startsWith('f');
  }

  String _g(Student s, String maleText, String femaleText) {
    return _isFemale(s) ? femaleText : maleText;
  }

  /// 'f', 'm' ou vazio quando o cadastro não informa.
  String _genderInitial(String gender) {
    final initial = gender.trim().toLowerCase();
    if (initial.startsWith('f')) return 'f';
    return initial.startsWith('m') ? 'm' : '';
  }

  String _studentLabel(Student student) =>
      switch (_genderInitial(student.gender)) {
        'f' => 'Aluna',
        'm' => 'Aluno',
        _ => 'Aluno(a)',
      };

  // --- DOCUMENTOS OFICIAIS (layout único) ---
  Future<OfficialDocumentLayout> _officialLayout(
    SchoolModel school, {
    DateTime? issueDate,
  }) async {
    final name = school.name.trim();
    return OfficialDocumentLayout(
      fonts: await OfficialPdfFonts.load(),
      seal: await _resolveAcademyHubSealImage(),
      issueDate: issueDate ?? DateTime.now(),
      school: OfficialPdfSchool(
        name: name.isEmpty ? 'Instituição de Ensino' : name,
        legalName: school.legalName.trim(),
        cnpj: school.cnpj ?? '',
        address: _formatSchoolAddressDocument(school),
        phone: school.contactPhone ?? '',
        email: school.contactEmail ?? '',
        location: _getDeclarationSchoolLocationString(school),
        authorizationProtocol: school.authorizationProtocol ?? '',
        inepCode: school.inepCode ?? '',
        // Sem logo cadastrada, o cabeçalho sai só com o texto.
        logo: await _schoolLogo(school),
      ),
    );
  }

  Future<pw.ImageProvider?> _schoolLogo(SchoolModel school) async {
    final bytes = await _logoLoader.load(school);
    return bytes == null ? null : pw.MemoryImage(bytes);
  }

  String? _schoolYearTrailing(int? year) =>
      year == null || year <= 0 ? null : 'Ano letivo $year';

  String _informed(String? value) =>
      _displayText(value, defaultValue: 'Não informado');

  Future<pw.ImageProvider?> _resolveAcademyHubSealImage() async {
    const candidateAssets = [
      'lib/assets/logocap_preto.png',
      'lib/assets/icon.png'
    ];

    for (final assetPath in candidateAssets) {
      try {
        final byteData = await rootBundle.load(assetPath);
        final bytes = byteData.buffer.asUint8List();
        if (bytes.isNotEmpty) {
          return pw.MemoryImage(bytes);
        }
      } catch (_) {}
    }

    return null;
  }

  Future<Uint8List> generateEnrollmentConfirmation(
    Student student,
    SchoolModel school, {
    int? academicYear,
  }) async {
    final layout = await _officialLayout(school);
    final birthDate = _formatDate(student.birthDateOrNull);
    final matriculado = _g(student, 'matriculado', 'matriculada');

    return layout.build(
      title: 'DECLARAÇÃO DE MATRÍCULA',
      trailing: _schoolYearTrailing(academicYear),
      yearLabel: officialYearLabel([academicYear]),
      body: () => [
        layout.dataSection('Dados do estudante', [
          [
            OfficialPdfField(_studentLabel(student), student.fullName, flex: 2),
            OfficialPdfField('Matrícula', _buildStudentEnrollmentCode(student)),
          ],
          [
            OfficialPdfField('Data de nascimento', birthDate),
            OfficialPdfField('CPF', _informed(student.cpf)),
            OfficialPdfField('RG', _informed(student.rg)),
          ],
          [OfficialPdfField('Filiação', _buildStudentTutorNames(student))],
        ]),
        ...layout.paragraphs(
          [
            'Declaramos, para os devidos fins, que ${student.fullName}, nascido(a) em $birthDate, encontra-se regularmente $matriculado nesta instituição de ensino no presente ano letivo.',
            'A presente declaração é emitida a pedido da parte interessada para comprovação de matrícula regular nesta instituição.',
          ],
          terms: [student.fullName, birthDate],
          highlightedParagraphs: const {0},
        ),
      ],
    );
  }

  Future<Uint8List> generateSchoolAttendanceDeclaration({
    required Student student,
    required String className,
    required String gradeName,
    required String schoolYear,
    required SchoolModel school,
    StudentAttendanceHistoryReport? attendanceReport,
    DateTime? issueDate,
  }) async {
    final layout = await _officialLayout(
      school,
      issueDate: issueDate,
    );
    final enrollmentCode = _informed(student.enrollmentNumber?.trim());
    final classLabel = buildClassDisplayName(
      className: className,
      gradeName: gradeName,
    );
    final summary = attendanceReport?.summary;
    final grammar = getStudentGenderGrammar(student);
    final attendanceSummaryText = buildAttendanceSummaryText(summary, grammar);
    final startDate = attendanceReport?.startDate;
    final endDate = attendanceReport?.endDate;
    final year = yearsInText(schoolYear).firstOrNull;

    return layout.build(
      title: 'DECLARAÇÃO DE FREQUÊNCIA ESCOLAR',
      trailing: _schoolYearTrailing(year),
      yearLabel: officialYearLabel([year]),
      body: () => [
        layout.dataSection('Dados do estudante', [
          [
            OfficialPdfField(_studentLabel(student), student.fullName, flex: 2),
            OfficialPdfField('Matrícula', enrollmentCode),
            OfficialPdfField('Turma', classLabel),
          ],
        ]),
        if (summary != null && attendanceSummaryText != null)
          layout.section('Resumo de frequência', [
            layout.figures([
              (
                '${formatAttendancePercentage(summary.presencePercentage)}%',
                'Frequência',
              ),
              ('${summary.presentCount}', 'Presenças'),
              ('${summary.absentCount}', 'Faltas'),
              ('${summary.totalClasses}', 'Registros analisados'),
            ]),
            layout.thinLine(),
            if (startDate != null && endDate != null)
              layout.inlineField(
                'Período apurado',
                '${_formatDate(startDate)} a ${_formatDate(endDate)}',
              ),
          ]),
        ...layout.paragraphs(
          [
            'Declaramos, para os devidos fins, que ${grammar.fullNoun} ${student.fullName}, matrícula $enrollmentCode, encontra-se regularmente ${grammar.matriculated} nesta instituição de ensino na turma $classLabel, no ano letivo de $schoolYear.',
            attendanceSummaryText ?? buildAttendanceFallbackText(grammar),
            'A presente declaração é emitida para fins de comprovação de frequência escolar.',
            'Por ser verdade, firmamos a presente declaração.',
          ],
          terms: [student.fullName, enrollmentCode, classLabel, schoolYear],
          highlightedParagraphs: const {0},
        ),
      ],
    );
  }

  /// Declaração de pré-matrícula com vaga garantida no próximo ano letivo
  /// (rematrícula aprovada ou matrícula já feita na turma do ano seguinte).
  Future<Uint8List> generatePreEnrollmentDeclaration({
    required Student student,
    required SchoolModel school,
    required NextYearSeatReservation reservation,
    String? currentClassName,
    String? currentGradeName,
    int? currentAcademicYear,
    DateTime? issueDate,
  }) async {
    final layout = await _officialLayout(
      school,
      issueDate: issueDate,
    );
    final enrollmentCode = _informed(student.enrollmentNumber?.trim());
    final year = reservation.academicYear;
    final reservedGrade =
        buildClassDisplayName(className: '', gradeName: reservation.gradeName);
    final reservedClass = buildClassDisplayName(
      className: reservation.className,
      gradeName: reservation.gradeName,
    );

    return layout.build(
      title: 'DECLARAÇÃO DE PRÉ-MATRÍCULA E RESERVA DE VAGA',
      trailing: _schoolYearTrailing(year),
      yearLabel: officialYearLabel([year]),
      body: () => [
        layout.dataSection('Dados do estudante', [
          [
            OfficialPdfField(_studentLabel(student), student.fullName, flex: 2),
            OfficialPdfField('Matrícula', enrollmentCode),
            reservation.hasDefinedClass
                ? OfficialPdfField('Turma reservada', reservedClass)
                : OfficialPdfField(
                    'Série/ano reservado', '$reservedGrade (turma a definir)'),
          ],
        ]),
        ...layout.paragraphs(
          [
            ...buildPreEnrollmentDeclarationText(
              grammar: getStudentGenderGrammar(student),
              studentName: student.fullName,
              enrollmentCode: enrollmentCode,
              reservation: reservation,
              currentClassName: currentClassName,
              currentGradeName: currentGradeName,
              currentAcademicYear: currentAcademicYear,
            ),
            'A presente declaração é emitida a pedido do(a) responsável, para fins de comprovação junto a terceiros.',
            'Por ser verdade, firmamos a presente declaração.',
          ],
          terms: [
            student.fullName,
            enrollmentCode,
            if ((currentClassName ?? '').trim().isNotEmpty)
              buildClassDisplayName(
                className: currentClassName!,
                gradeName: currentGradeName ?? '',
              ),
            '$year',
            reservation.hasDefinedClass ? reservedClass : reservedGrade,
          ],
          highlightedParagraphs: const {0},
        ),
      ],
    );
  }

  Future<Uint8List> generateIncomeTaxPdf(
    Student student,
    Tutor responsibleTutor,
    List<Invoice> selectedInvoices,
    SchoolModel school,
  ) async {
    final invoices = sortInvoicesForIncomeTax(selectedInvoices);
    if (invoices.isEmpty) {
      throw Exception(
          'Selecione ao menos uma mensalidade paga para gerar a declaração.');
    }
    if (invoices.any((invoice) => invoice.status != 'paid')) {
      throw Exception(
          'A declaração de imposto de renda só pode usar mensalidades pagas.');
    }

    final layout = await _officialLayout(school);
    final currency = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
    final totalAmount = calculateIncomeTaxTotalAmount(invoices);
    final totalText =
        '${currencyInWords((totalAmount * 100).round())} (${currency.format(totalAmount)})';
    final responsibleCpf = _informed(responsibleTutor.cpf);
    final peloAluno = _g(student, 'pelo aluno', 'pela aluna');
    final hasManualMonths = hasIncomeTaxManualInvoices(invoices);
    // Ano em que os pagamentos foram feitos, e não o da competência.
    final yearLabel = officialYearLabel(invoices
        .map((invoice) => (invoice.effectivePaidAt ?? invoice.dueDate).year));
    final now = DateTime.now();
    final channels = [
      for (final invoice in invoices)
        _sentenceCaseChannel(buildIncomeTaxPaymentChannelLabel(invoice)),
    ];
    // "Pago antes do sistema • Pix" precisa de mais espaço para ficar em uma
    // linha e as 12 mensalidades caberem na mesma página.
    final hasLongChannel = channels.any((channel) => channel.length > 11);

    return layout.build(
      title: 'DECLARAÇÃO PARA FINS DE IMPOSTO DE RENDA',
      trailing: 'Ano-calendário $yearLabel',
      yearLabel: yearLabel,
      body: () => [
        layout.dataSection(
          'Resumo da declaração',
          [
            [
              OfficialPdfField('Responsável', responsibleTutor.fullName,
                  flex: 2),
              OfficialPdfField('CPF', responsibleCpf),
              OfficialPdfField('Total pago', currency.format(totalAmount),
                  highlighted: true),
            ],
            [
              OfficialPdfField(_studentLabel(student), student.fullName,
                  flex: 3),
              OfficialPdfField('Mensalidades pagas', '${invoices.length}'),
            ],
          ],
          topGap: 12.5,
          dense: true,
        ),
        ...layout.paragraphs(
          [
            'Declaramos, para os devidos fins de imposto de renda, que recebemos de ${responsibleTutor.fullName}, portador(a) do CPF $responsibleCpf, responsável $peloAluno ${student.fullName}, o valor total de $totalText, referente ${buildIncomeTaxPeriodDescription(invoices)} de serviços educacionais prestados. As mensalidades utilizadas nesta declaração estão listadas abaixo.',
          ],
          terms: [
            responsibleTutor.fullName,
            responsibleCpf,
            student.fullName,
            totalText,
          ],
          size: 10.5,
          leading: 1.5,
          topGap: 14,
        ),
        // Título, cabeçalho e as primeiras linhas ficam na mesma página.
        pw.NewPage(freeSpace: 90),
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 13, bottom: 6.5),
          child: layout.sectionTitle('Mensalidades pagas selecionadas'),
        ),
        layout.table(
          headers: const [
            'Competência',
            'Vencimento',
            'Pagamento',
            'Valor',
            'Status',
            'Canal',
          ],
          widths: hasLongChannel
              ? const [71, 65, 65, 84, 43, 195.5]
              : const [94.5, 93.75, 94.5, 94.5, 67.5, 78.75],
          rightAlignedColumn: 3,
          rows: [
            for (final (index, invoice) in invoices.indexed)
              [
                formatIncomeTaxCompetence(invoice.dueDate),
                formatIncomeTaxDueDate(invoice.dueDate),
                formatIncomeTaxPaidDate(invoice.effectivePaidAt),
                currency.format(invoice.value / 100),
                incomeTaxInvoiceStatusLabel(invoice, now),
                channels[index],
              ],
          ],
        ),
        ...layout.paragraphs(
          hasManualMonths
              ? const [
                  'A presente declaração foi emitida com base nos pagamentos registrados no sistema financeiro da instituição e nos pagamentos recebidos antes da implantação do sistema, conferidos pela gestão escolar e identificados na tabela como "Pago antes do sistema".',
                  'Os pagamentos registrados no sistema podem ser conferidos pelo histórico das mensalidades; os anteriores à implantação, pelos registros da secretaria.',
                ]
              : const [
                  'A presente declaração foi emitida com base exclusivamente nos pagamentos efetivamente registrados no sistema financeiro da instituição.',
                  'Esta declaração pode ser conferida pelo histórico das mensalidades selecionadas e não depende de preenchimento manual complementar.',
                ],
          size: 9,
          leading: 1.42,
          topGap: 13,
          gap: 6.4,
        ),
      ],
    );
  }

  /// "PIX • CORA" vira "Pix • Cora"; rótulos já escritos não mudam.
  String _sentenceCaseChannel(String label) => label.split(' • ').map((part) {
        final isCode = part.length > 1 && part == part.toUpperCase();
        return isCode
            ? part.substring(0, 1) + part.substring(1).toLowerCase()
            : part;
      }).join(' • ');

  /// [academicYear] é o ano da matrícula, que vale para o texto e a etiqueta;
  /// em janeiro ele pode ser diferente do ano da emissão.
  Future<Uint8List> generateEnrollmentStatusPdf(
    Student student,
    String currentGrade,
    SchoolModel school, {
    required int academicYear,
    TermModel? currentTerm,
    DateTime? issueDate,
  }) async {
    final resolvedIssueDate = issueDate ?? DateTime.now();
    final layout = await _officialLayout(
      school,
      issueDate: resolvedIssueDate,
    );
    final period =
        _buildEnrollmentStatusCurrentPeriodInfo(currentTerm, resolvedIssueDate);
    final birthDate = _formatDate(student.birthDateOrNull);
    final gradeLabel = currentGrade.trim().isNotEmpty
        ? currentGrade.trim()
        : 'Ano/série não informado';
    final matriculado = _g(student, 'matriculado', 'matriculada');
    final nascido = _g(student, 'nascido', 'nascida');

    return layout.build(
      title: 'DECLARAÇÃO DE ALUNO REGULARMENTE MATRICULADO',
      trailing: _schoolYearTrailing(academicYear),
      yearLabel: officialYearLabel([academicYear]),
      body: () => [
        layout.dataSection('Dados do estudante', [
          [
            OfficialPdfField(_studentLabel(student), student.fullName, flex: 2),
            OfficialPdfField('Matrícula', _buildStudentEnrollmentCode(student)),
            OfficialPdfField('Ano/série', gradeLabel),
          ],
          [
            OfficialPdfField('Data de nascimento', birthDate),
            OfficialPdfField(
              'Nacionalidade',
              _displayText(student.nationality.trim(),
                  defaultValue: 'Não informada'),
            ),
            OfficialPdfField('CPF', _informed(student.cpf)),
            OfficialPdfField('RG', _informed(student.rg)),
          ],
          [OfficialPdfField('Filiação', _buildStudentTutorNames(student))],
        ]),
        layout.dataSection('Situação acadêmica atual', [
          [
            OfficialPdfField('Período atual', period.currentPeriodLabel),
            OfficialPdfField(
                'Vigência do período', period.currentPeriodRangeLabel,
                flex: 2),
            OfficialPdfField('Progresso do período', period.progressLabel),
          ],
        ]),
        ...layout.paragraphs(
          [
            'Declaramos, para os devidos fins, que ${student.fullName}, $nascido em $birthDate, encontra-se regularmente $matriculado nesta instituição de ensino, no ano letivo de $academicYear, cursando $gradeLabel.',
            'A presente declaração é emitida a pedido da parte interessada para fins de comprovação de vínculo escolar.',
          ],
          terms: [student.fullName, birthDate, '$academicYear', gradeLabel],
          highlightedParagraphs: const {0},
        ),
      ],
    );
  }

  /// Recusa com [OverdueInvoicesException] quando [invoices], as cobranças do
  /// aluno consultadas agora, tem alguma vencida.
  Future<Uint8List> generateNothingPendingPdf(
    Student student,
    String currentGrade,
    SchoolModel school, {
    required List<Invoice> invoices,
    int? academicYear,
  }) async {
    final overdue = overdueInvoices(invoices);
    if (overdue.isNotEmpty) throw OverdueInvoicesException(overdue);

    final layout = await _officialLayout(school);
    final matriculado = _g(student, 'matriculado', 'matriculada');

    return layout.build(
      title: 'DECLARAÇÃO DE NADA CONSTA',
      trailing: _schoolYearTrailing(academicYear),
      yearLabel: officialYearLabel([academicYear]),
      body: () => [
        layout.dataSection('Dados do estudante', [
          [
            OfficialPdfField(_studentLabel(student), student.fullName, flex: 2),
            OfficialPdfField('Matrícula', _buildStudentEnrollmentCode(student)),
            OfficialPdfField('Ano/série', currentGrade),
          ],
          [
            OfficialPdfField(
                'Data de nascimento', _formatDate(student.birthDateOrNull)),
            OfficialPdfField('CPF', _informed(student.cpf)),
            const OfficialPdfField('Situação', 'Sem pendências registradas',
                flex: 2),
          ],
          [OfficialPdfField('Filiação', _buildStudentTutorNames(student))],
        ]),
        ...layout.paragraphs(
          [
            'Declaramos, para os devidos fins, que ${student.fullName}, regularmente $matriculado em $currentGrade, não possui pendências financeiras ou documentais junto à secretaria escolar até a presente data.',
            'A presente declaração é emitida a pedido da parte interessada e reflete as informações registradas pela instituição na data de emissão.',
          ],
          terms: [student.fullName, currentGrade],
          highlightedParagraphs: const {0},
        ),
      ],
    );
  }

  Future<Uint8List> generateTransferDeclaration({
    required Student student,
    required String className,
    required String gradeName,
    required String academicYear,
    required SchoolModel school,
    required TransferDeclarationOptions options,
    DateTime? issueDate,
  }) async {
    final layout = await _officialLayout(
      school,
      issueDate: issueDate,
    );
    final grammar = getStudentGenderGrammar(student);
    final tutorNames = _buildStudentTutorNames(student);
    final birthDate = _formatDate(student.birthDateOrNull);
    final enrollmentCode = _buildStudentEnrollmentCode(student);
    final classLabel = buildClassDisplayName(
      className: className,
      gradeName: gradeName,
    );
    final grade = buildClassDisplayName(className: '', gradeName: gradeName);
    final gradeLabel = grade == 'Não informada' ? classLabel : grade;
    final year = yearsInText(academicYear).firstOrNull;
    final done = options.effectiveCompletedTerms;
    final inProgress =
        options.situation == TransferAcademicSituation.inProgress;

    return layout.build(
      title: 'DECLARAÇÃO PARA FINS DE TRANSFERÊNCIA',
      trailing: _schoolYearTrailing(year),
      yearLabel: officialYearLabel([year]),
      body: () => [
        layout.dataSection(
          'Dados do estudante',
          [
            [
              OfficialPdfField(_studentLabel(student), student.fullName,
                  flex: 2),
              OfficialPdfField('Matrícula', enrollmentCode),
              OfficialPdfField('Turma', classLabel),
            ],
            [
              OfficialPdfField('Filiação', tutorNames, flex: 3),
              OfficialPdfField('Data de nascimento', birthDate),
            ],
          ],
          topGap: 18.5,
        ),
        layout.section(
          'Situação acadêmica',
          [
            layout.stages(
              situation: transferSituationLabel(options.situation, grammar),
              summary: transferProgressSummary(options),
              items: [
                for (var index = 0; index < options.totalTerms; index++)
                  (
                    '${index + 1}º ${options.termNoun}',
                    index < done
                        ? 'Concluído'
                        : index == done && inProgress
                            ? 'Em curso'
                            : 'Não cursado',
                    index < done,
                  ),
              ],
            ),
          ],
          topGap: 18,
        ),
        ...layout.paragraphs(
          [
            ...buildTransferDeclarationText(
              grammar: grammar,
              studentName: student.fullName,
              enrollmentCode: enrollmentCode,
              birthDate: birthDate,
              gradeLabel: gradeLabel,
              classLabel: classLabel,
              academicYear: academicYear,
              options: options,
            ),
            ...transferDeclarationClosingText.split('\n\n'),
          ],
          terms: [
            student.fullName,
            enrollmentCode,
            gradeLabel,
            classLabel,
            birthDate,
            academicYear,
            'APROVADO',
            'APROVADA',
            'RETIDO',
            'RETIDA',
          ],
          size: 11.25,
          leading: 1.6,
          topGap: 20,
          gap: 14.9,
        ),
      ],
    );
  }

  Future<Uint8List> generateSchoolTranscript(
    Student student,
    List<AcademicRecord> history,
    SchoolModel school, {
    SchoolTranscriptModel? transferTranscript,
    SchoolTranscriptModel? bimonthlyTranscript,
    TranscriptPageOrientation pageOrientation =
        TranscriptPageOrientation.portrait,
  }) async {
    final layout = await _officialLayout(school);

    final generator = TranscriptPdfGenerator(
      student: student,
      history: history,
      transferTranscript: transferTranscript,
      bimonthlyTranscript: bimonthlyTranscript,
      layout: layout,
      baseFont:
          pw.Font.ttf(await rootBundle.load('lib/assets/Roboto-Regular.ttf')),
      boldFont:
          pw.Font.ttf(await rootBundle.load('lib/assets/Roboto-Bold.ttf')),
      pageOrientation: pageOrientation,
    );
    return await generator.generate();
  }

  Future<Uint8List> generatePaymentReceipt({
    required Student student,
    required Tutor payerTutor,
    required double amount,
    required String referenceText,
    required String receiptNumber,
    required String gradeName,
    required String academicYear,
    required SchoolModel school,
    String? competence,
    String? paymentDate,

    /// Falso quando a cobrança é de outro ano letivo: o recibo não atesta
    /// matrícula regular em um ano que o aluno ainda não está cursando.
    bool attestsEnrollment = true,

    /// Cobranças do recibo. Com duas ou mais, cada uma é discriminada em vez de
    /// aparecer em Referência e Data do pagamento.
    List<PaymentReceiptItem> items = const [],

    /// Série que o aluno cursa hoje, para o recibo de mais de um ano letivo.
    String? currentGradeName,
  }) async {
    final layout = await _officialLayout(school);
    final amountFormatted = _receiptMoney.format(amount);
    // A etiqueta segue a competência paga, e não a data do pagamento.
    final competenceYears = yearsInText(competence ?? '');
    final yearLabel = officialYearLabel(
      competenceYears.isEmpty ? yearsInText(academicYear) : competenceYears,
    );
    final itemized = items.length > 1;
    final severalYears =
        itemized && items.map((item) => item.year).toSet().length > 1;
    final grade = severalYears ? _informed(currentGradeName) : gradeName;
    final attests = severalYears
        ? (currentGradeName ?? '').trim().isNotEmpty
        : attestsEnrollment;

    final (payerLabel, payerCpfLabel) =
        switch (_genderInitial(payerTutor.gender)) {
      'f' => ('Pagadora', 'CPF da pagadora'),
      'm' => ('Pagador', 'CPF do pagador'),
      _ => ('Pagador(a)', 'CPF do(a) pagador(a)'),
    };
    final reference = switch (items) {
      _ when !itemized => 'a $referenceText',
      _ when items.every((item) => item.isTuition) =>
        'às ${items.length} mensalidades discriminadas acima',
      _ => 'aos ${items.length} itens discriminados acima',
    };
    // Aluno e série; o ano letivo só cabe quando o recibo é de um ano só.
    final text = 'Recebemos de ${payerTutor.fullName} a importância de '
        '$amountFormatted, referente $reference, em favor de '
        '${student.fullName}'
        '${attests ? ', estudante regularmente matriculado(a) em $grade' : ''}'
        '${severalYears ? '' : ', no ano letivo de $academicYear'}.';

    // [spacing] só existe na versão compacta: a proporção dos espaços.
    List<pw.Widget> body([double? spacing]) {
      final compact = spacing != null;
      final scale = spacing ?? 1;
      return [
        layout.amount(
          amountFormatted,
          currencyInWords((amount * 100).round()),
          topGap: compact ? 9 * scale : 18.75,
        ),
        layout.dataSection(
          'Dados do recibo',
          [
            [
              OfficialPdfField(payerLabel, payerTutor.fullName, flex: 2),
              OfficialPdfField(payerCpfLabel, _informed(payerTutor.cpf)),
            ],
            [
              OfficialPdfField(_studentLabel(student), student.fullName,
                  flex: 2),
              severalYears
                  ? OfficialPdfField('Ano/série atual', grade)
                  : OfficialPdfField(
                      'Ano/série e ano letivo', '$grade · $academicYear'),
            ],
            if (!itemized) ...[
              [
                OfficialPdfField('Referência', referenceText, flex: 2),
                if (paymentDate != null)
                  OfficialPdfField('Data do pagamento', paymentDate),
              ],
              if (competence != null &&
                  !referenceCoversCompetence(referenceText, competence))
                [OfficialPdfField('Competência', competence)],
            ],
          ],
          topGap: compact ? 9.5 * scale : 19,
          dense: compact,
        ),
        if (itemized) ..._receiptItems(layout, items, compactSpacing: spacing),
        ...layout.paragraphs(
          [
            text,
            'O presente recibo dá quitação exclusivamente ao valor e à referência acima descritos, conforme registro institucional.',
          ],
          terms: [
            payerTutor.fullName,
            amountFormatted,
            itemized ? reference.substring(3).trim() : referenceText,
            student.fullName,
            grade,
            academicYear,
          ],
          highlightedParagraphs: const {0},
          size: compact
              ? 10.5
              : itemized
                  ? 11.25
                  : OfficialPdfStyle.bodySize,
          leading: compact
              ? 1.5
              : itemized
                  ? 1.6
                  : OfficialPdfStyle.bodyLeading,
          topGap: compact
              ? 11 * scale
              : itemized
                  ? 19.75
                  : 22,
          gap: compact
              ? 7 * scale
              : itemized
                  ? 15
                  : 15.5,
        ),
      ];
    }

    final tuitionYears =
        items.where((item) => item.isTuition).map((item) => item.year).toSet();
    return layout.build(
      title: 'RECIBO DE PAGAMENTO',
      trailing: 'Recibo nº $receiptNumber',
      yearLabel: yearLabel,
      sector: 'Tesouraria',
      body: body,
      compactBody: itemized ? body : null,
      preferCompact: tuitionYears.length >= 3,
      // O último bloco de cobranças acompanha o texto e a assinatura.
      closingBlocks: itemized ? 3 : 1,
    );
  }

  static final _receiptMoney =
      NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');

  /// Um bloco por ano de competência e, abaixo, o que não é mensalidade.
  List<pw.Widget> _receiptItems(
    OfficialDocumentLayout layout,
    List<PaymentReceiptItem> items, {
    double? compactSpacing,
  }) {
    final byYear = <int, List<PaymentReceiptItem>>{};
    for (final item in items.where((item) => item.isTuition)) {
      (byYear[item.year] ??= []).add(item);
    }
    final others = items.where((item) => !item.isTuition).toList();
    final sectionGap = compactSpacing == null ? 18.5 : 9.5 * compactSpacing;

    pw.Widget yearBlock(int year) {
      final months = byYear[year]!;
      return layout.yearBlock(
        year: '$year',
        count:
            '${months.length} ${months.length == 1 ? 'mensalidade' : 'mensalidades'}',
        subtotal: _receiptMoney
            .format(months.fold(0, (total, item) => total + item.cents) / 100),
        cells: [
          for (final item in months)
            (
              item.monthShort,
              item.paidAt == null
                  ? 'sem data'
                  : DateFormat('dd/MM/yy').format(item.paidAt!),
              _receiptMoney.format(item.cents / 100),
            ),
        ],
        compactSpacing: compactSpacing,
      );
    }

    final years = byYear.keys.toList()..sort();
    return [
      if (years.isNotEmpty)
        // O título da seção nunca se separa do primeiro ano.
        pw.Inseparable(
          child: layout.section(
            'Mensalidades pagas',
            [yearBlock(years.first)],
            trailing: 'Data do pagamento e valor de cada mês',
            topGap: sectionGap,
          ),
        ),
      for (final year in years.skip(1)) pw.Inseparable(child: yearBlock(year)),
      if (others.isNotEmpty)
        layout.section(
          'Outros itens',
          [
            for (final item in others)
              layout.itemLine(
                item.description,
                item.paidAt == null
                    ? 'Não informada'
                    : DateFormat('dd/MM/yyyy').format(item.paidAt!),
                _receiptMoney.format(item.cents / 100),
                compact: compactSpacing != null,
              ),
          ],
          trailing: 'Data do pagamento e valor',
          topGap: sectionGap,
        ),
    ];
  }

  _EnrollmentStatusCurrentPeriodInfo _buildEnrollmentStatusCurrentPeriodInfo(
    TermModel? currentTerm,
    DateTime issueDate,
  ) {
    if (currentTerm == null) {
      return const _EnrollmentStatusCurrentPeriodInfo(
        currentPeriodLabel: 'Não identificado',
        currentPeriodRangeLabel: 'Não disponível',
        progressLabel: 'Não disponível',
      );
    }

    final periodLabel = currentTerm.titulo.trim().isNotEmpty
        ? currentTerm.titulo.trim()
        : 'Não identificado';
    final periodRangeLabel =
        '${_formatDate(currentTerm.startDate)} a ${_formatDate(currentTerm.endDate)}';
    final progressPercent = _calculateInclusivePeriodProgress(
      startDate: currentTerm.startDate,
      endDate: currentTerm.endDate,
      issueDate: issueDate,
    );

    return _EnrollmentStatusCurrentPeriodInfo(
      currentPeriodLabel: periodLabel,
      currentPeriodRangeLabel: periodRangeLabel,
      progressLabel: '${progressPercent.round()}%',
    );
  }

  double _calculateInclusivePeriodProgress({
    required DateTime startDate,
    required DateTime endDate,
    required DateTime issueDate,
  }) {
    final normalizedStart =
        DateTime(startDate.year, startDate.month, startDate.day);
    final normalizedEnd = DateTime(endDate.year, endDate.month, endDate.day);
    final normalizedIssue =
        DateTime(issueDate.year, issueDate.month, issueDate.day);

    if (normalizedEnd.isBefore(normalizedStart)) {
      return 0;
    }

    final totalDays = normalizedEnd.difference(normalizedStart).inDays + 1;
    final elapsedDays = normalizedIssue.difference(normalizedStart).inDays + 1;
    final rawProgress = (elapsedDays / totalDays) * 100;

    return rawProgress.clamp(0, 100).toDouble();
  }

  String _formatSchoolAddressDocument(SchoolModel school) {
    if (school.address == null) return 'Endereço não informado';

    final addr = school.address!;
    final parts = <String>[
      '${addr.street}, ${addr.number}',
      if (addr.district.trim().isNotEmpty) addr.district,
      if (addr.city.trim().isNotEmpty || addr.state.trim().isNotEmpty)
        '${addr.city}/${addr.state}',
      if (addr.zipCode.trim().isNotEmpty) 'CEP: ${addr.zipCode}',
    ];

    return parts.isNotEmpty ? parts.join(' - ') : 'Endereço não informado';
  }

  String _buildStudentTutorNames(Student student) {
    final tutorNames = student.tutors
        .map((t) => t.tutorInfo.fullName.trim())
        .where((name) => name.isNotEmpty)
        .toList();

    if (tutorNames.isEmpty) return 'Não informada';
    return tutorNames.join(' e ');
  }

  String _buildStudentEnrollmentCode(Student student) {
    final enrollmentNumber = student.enrollmentNumber?.trim();
    if (enrollmentNumber != null && enrollmentNumber.isNotEmpty) {
      return enrollmentNumber;
    }

    if (student.id.isEmpty) return 'Não informado';
    if (student.id.length <= 8) return student.id.toUpperCase();

    return student.id.substring(0, 8).toUpperCase();
  }

  String _getDeclarationSchoolLocationString(SchoolModel school) {
    final city = school.address?.city.trim();
    final state = school.address?.state.trim();
    if (city == null || city.isEmpty) return 'Cidade não informada';
    if (state == null || state.isEmpty) return city;
    return '$city/$state';
  }

  String _formatDate(DateTime? date) {
    if (date == null) return 'N/A';
    return DateFormat('dd/MM/yyyy').format(date);
  }

  String _displayText(String? text, {String defaultValue = 'N/A'}) {
    return (text == null || text.isEmpty) ? defaultValue : text;
  }
}

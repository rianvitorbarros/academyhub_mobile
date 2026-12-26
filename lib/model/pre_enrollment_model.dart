Map<String, dynamic>? _map(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : null;
String _text(dynamic value) => value?.toString().trim() ?? '';
int _int(dynamic value) => value is num ? value.toInt() : 0;

/// "9º Ano" → "9º ano", como nos nomes das turmas.
String gradeLabel(String grade) => grade.replaceAll(' Ano', ' ano');

/// Situação da pré-matrícula do próximo ano.
enum PreEnrollmentState {
  none,
  pending,
  approvedWithoutClass,
  approved,
  noCurrentEnrollment;

  static PreEnrollmentState parse(dynamic value) => switch (value) {
        'NONE' => none,
        'PENDING' => pending,
        'APPROVED_WITHOUT_CLASS' => approvedWithoutClass,
        'APPROVED' => approved,
        _ => noCurrentEnrollment,
      };
}

/// De onde vem a série sugerida.
enum ProgressionKind {
  next,
  repeat,
  terminal,
  notConfigured;

  static ProgressionKind parse(dynamic value) => switch (value) {
        'NEXT' => next,
        'REPEAT' => repeat,
        'TERMINAL' => terminal,
        _ => notConfigured,
      };
}

class PreEnrollmentClass {
  final String id;
  final String name;
  final String level;
  final String grade;
  final String shift;

  /// Null: turma sem limite de vagas definido.
  final int? capacity;
  final int? available;
  final bool full;

  /// Pedidos em análise que escolheram esta turma; ainda não ocupam vaga.
  final int pending;
  final bool sameShift;
  final bool suggested;
  final int monthlyFeeCents;
  final bool feePublished;

  const PreEnrollmentClass({
    required this.id,
    required this.name,
    this.level = '',
    this.grade = '',
    this.shift = '',
    this.capacity,
    this.available,
    this.full = false,
    this.pending = 0,
    this.sameShift = false,
    this.suggested = false,
    this.monthlyFeeCents = 0,
    this.feePublished = false,
  });

  factory PreEnrollmentClass.fromJson(Map<String, dynamic> json) =>
      PreEnrollmentClass(
        id: _text(json['id']),
        name: _text(json['name']),
        level: _text(json['level']),
        grade: _text(json['grade']),
        shift: _text(json['shift']),
        capacity: (json['capacity'] as num?)?.toInt(),
        available: (json['available'] as num?)?.toInt(),
        full: json['full'] == true,
        pending: _int(json['pending']),
        sameShift: json['sameShift'] == true,
        suggested: json['suggested'] == true,
        monthlyFeeCents: _int(json['monthlyFeeCents']),
        feePublished: json['feePublished'] == true,
      );
}

class PreEnrollmentGuardian {
  final String id;
  final String name;
  final String relationship;
  const PreEnrollmentGuardian(this.id, this.name, this.relationship);
}

/// Pedido de rematrícula já existente (dos pais ou da escola).
class PreEnrollmentRequestInfo {
  final String id;
  final bool madeBySchool;
  final String guardianName;
  final String? targetClassId;
  final String targetGrade;
  final String targetShift;
  final String notes;

  PreEnrollmentRequestInfo.fromJson(Map<String, dynamic> json)
      : id = _text(json['id']),
        madeBySchool = json['origin'] == 'SCHOOL',
        guardianName = _text(json['guardianName']),
        targetClassId = json['targetClassId']?.toString(),
        targetGrade = _text(json['targetGrade']),
        targetShift = _text(json['targetShift']),
        notes = _text(json['notes']);
}

/// Pré-matrícula do aluno para o próximo ano: situação e, no modal, as opções.
class PreEnrollment {
  final PreEnrollmentState state;
  final bool offered;
  final String studentName;
  final int sourceYear;
  final int targetYear;
  final PreEnrollmentClass? current;
  final PreEnrollmentClass? target;
  final PreEnrollmentRequestInfo? request;

  final ProgressionKind progression;
  final String suggestedGrade;
  final bool resultClosed;

  final bool canChooseOtherGrade;
  final List<PreEnrollmentClass> classes;
  final List<PreEnrollmentGuardian> guardians;
  final int waitingForClass;
  final int overdueInvoices;

  /// Mensalidades do próximo ano já registradas.
  final int paidTargetInvoices;
  final int openTargetInvoices;

  const PreEnrollment({
    required this.state,
    this.offered = true,
    this.studentName = '',
    this.sourceYear = 0,
    this.targetYear = 0,
    this.current,
    this.target,
    this.request,
    this.progression = ProgressionKind.notConfigured,
    this.suggestedGrade = '',
    this.resultClosed = false,
    this.canChooseOtherGrade = false,
    this.classes = const [],
    this.guardians = const [],
    this.waitingForClass = 0,
    this.overdueInvoices = 0,
    this.paidTargetInvoices = 0,
    this.openTargetInvoices = 0,
  });

  factory PreEnrollment.fromJson(Map<String, dynamic> json) {
    final current = _map(json['current']);
    final target = _map(_map(json['target'])?['class']);
    final request = _map(json['request']);
    final suggestion = _map(json['suggestion']) ?? const {};
    final invoices = _map(json['targetInvoices']) ?? const {};
    List<Map<String, dynamic>> list(String key) => (json[key] as List? ?? [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    return PreEnrollment(
      state: PreEnrollmentState.parse(json['state']),
      offered: json['offered'] != false,
      studentName: _text(_map(json['student'])?['fullName']),
      sourceYear: _int(json['sourceYear']),
      targetYear: _int(json['targetYear']),
      current: current == null ? null : PreEnrollmentClass.fromJson(current),
      target: target == null ? null : PreEnrollmentClass.fromJson(target),
      request:
          request == null ? null : PreEnrollmentRequestInfo.fromJson(request),
      progression: ProgressionKind.parse(suggestion['kind']),
      suggestedGrade: _text(suggestion['grade']),
      resultClosed: suggestion['resultClosed'] == true,
      canChooseOtherGrade: json['canChooseOtherGrade'] == true,
      classes: list('classes').map(PreEnrollmentClass.fromJson).toList(),
      guardians: [
        for (final item in list('guardians'))
          PreEnrollmentGuardian(_text(item['id']), _text(item['name']),
              _text(item['relationship'])),
      ],
      waitingForClass: _int(json['waitingForClass']),
      overdueInvoices: _int(json['overdueInvoices']),
      paidTargetInvoices: _int(invoices['paid']),
      openTargetInvoices: _int(invoices['open']),
    );
  }

  bool get approved =>
      state == PreEnrollmentState.approved ||
      state == PreEnrollmentState.approvedWithoutClass;
}

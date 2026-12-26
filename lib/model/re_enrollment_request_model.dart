class ReEnrollmentRequest {
  final String id;
  final String status;
  final String studentName;
  final String guardianName;
  final int academicYearFrom;
  final int academicYearTo;
  final Map<String, dynamic> currentClass;
  final Map<String, dynamic>? targetClass;
  final String targetGradeName;
  final DateTime createdAt;
  final String rejectionReason;
  final String? enrollmentId;
  final String? targetClassId;
  final String targetLevelName;
  final String targetShiftName;
  final int? monthlyFeeSnapshotCents;
  final double? currentAgreedFee;
  final String financialStatusAtRequest;
  final int financialOverdueCountAtRequest;
  final Map<String, dynamic> student;
  final Map<String, dynamic> guardian;

  /// Feita pela escola na ficha do aluno, sem pedido dos pais.
  final bool madeBySchool;
  final String notes;
  final String gradeChangeReason;

  /// Faturas vencidas hoje; só vem no detalhe do pedido.
  final int currentOverdueCount;

  const ReEnrollmentRequest(
      {required this.id,
      required this.status,
      required this.studentName,
      required this.guardianName,
      required this.academicYearFrom,
      required this.academicYearTo,
      required this.currentClass,
      this.targetClass,
      required this.targetGradeName,
      required this.createdAt,
      required this.rejectionReason,
      this.enrollmentId,
      this.targetClassId,
      this.targetLevelName = '',
      this.targetShiftName = '',
      this.monthlyFeeSnapshotCents,
      this.currentAgreedFee,
      this.financialStatusAtRequest = '',
      this.financialOverdueCountAtRequest = 0,
      this.student = const {},
      this.guardian = const {},
      this.madeBySchool = false,
      this.notes = '',
      this.gradeChangeReason = '',
      this.currentOverdueCount = 0});

  factory ReEnrollmentRequest.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic> asMap(dynamic value) =>
        value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
    final student = asMap(json['studentId']);
    final guardian = asMap(json['guardianId']);
    final currentEnrollment = asMap(json['currentEnrollmentId']);
    double? agreedFee;
    final rawAgreedFee = currentEnrollment['agreedFee'];
    if (rawAgreedFee is num) {
      agreedFee = rawAgreedFee.toDouble();
    } else if (rawAgreedFee != null) {
      agreedFee = double.tryParse(rawAgreedFee.toString());
    }
    return ReEnrollmentRequest(
        id: json['_id']?.toString() ?? '',
        status: json['status']?.toString() ?? 'PENDING',
        studentName: json['studentNameSnapshot']?.toString() ??
            student['fullName']?.toString() ??
            '',
        guardianName: json['guardianNameSnapshot']?.toString() ??
            guardian['fullName']?.toString() ??
            '',
        academicYearFrom: (json['academicYearFrom'] as num?)?.toInt() ?? 0,
        academicYearTo: (json['academicYearTo'] as num?)?.toInt() ?? 0,
        currentClass: asMap(json['currentClassSnapshot']),
        targetClass: json['targetClassSnapshot'] is Map
            ? asMap(json['targetClassSnapshot'])
            : null,
        targetGradeName: json['targetGradeName']?.toString() ?? '',
        createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
            DateTime.now(),
        rejectionReason: json['rejectionReason']?.toString() ?? '',
        enrollmentId: json['approvalEnrollmentId']?.toString(),
        targetClassId: json['targetClassId']?.toString(),
        targetLevelName: json['targetLevelName']?.toString() ?? '',
        targetShiftName: json['targetShiftName']?.toString() ?? '',
        monthlyFeeSnapshotCents:
            (json['monthlyFeeSnapshotCents'] as num?)?.toInt(),
        currentAgreedFee: agreedFee,
        financialStatusAtRequest:
            json['financialStatusAtRequest']?.toString() ?? '',
        financialOverdueCountAtRequest:
            (json['financialOverdueCountAtRequest'] as num?)?.toInt() ?? 0,
        student: student,
        guardian: guardian,
        madeBySchool: json['origin'] == 'SCHOOL',
        notes: json['notes']?.toString() ?? '',
        gradeChangeReason: json['gradeChangeReason']?.toString() ?? '',
        currentOverdueCount:
            (json['currentOverdueCount'] as num?)?.toInt() ?? 0);
  }
  String get currentClassName => currentClass['name']?.toString() ?? '—';
  String get targetLabel => targetClass?['name']?.toString().isNotEmpty == true
      ? targetClass!['name'].toString()
      : targetGradeName;
  bool get enrollmentEffectivated =>
      enrollmentId != null && enrollmentId!.isNotEmpty;
}

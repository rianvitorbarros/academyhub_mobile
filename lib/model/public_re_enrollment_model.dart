// Models for the public re-enrollment link (/rematricula/:schoolId).

String _text(dynamic value) => value?.toString() ?? '';
int? _int(dynamic value) =>
    value is num ? value.toInt() : int.tryParse(_text(value));
double? _double(dynamic value) =>
    value is num ? value.toDouble() : double.tryParse(_text(value));
DateTime? _date(dynamic value) =>
    value == null ? null : DateTime.tryParse(_text(value))?.toLocal();
Map<String, dynamic> _map(dynamic value) =>
    value is Map<String, dynamic> ? value : const {};

class PublicReEnrollmentContext {
  final String schoolId;
  final String schoolName;
  final String? logoUrl;
  final String? contactPhone;
  final int? academicYearFrom;
  final int? academicYearTo;
  final DateTime? endDate;

  const PublicReEnrollmentContext({
    required this.schoolId,
    required this.schoolName,
    this.logoUrl,
    this.contactPhone,
    this.academicYearFrom,
    this.academicYearTo,
    this.endDate,
  });

  bool get isOpen => academicYearTo != null;
  int get targetYear => academicYearTo ?? DateTime.now().year + 1;
  int get currentYear => academicYearFrom ?? targetYear - 1;

  factory PublicReEnrollmentContext.fromJson(
    Map<String, dynamic> json, {
    String? resolvedLogoUrl,
  }) {
    final school = _map(json['school']);
    final period = json['period'] is Map<String, dynamic>
        ? json['period'] as Map<String, dynamic>
        : null;
    return PublicReEnrollmentContext(
      schoolId: _text(school['id']),
      schoolName: _text(school['name']),
      logoUrl: resolvedLogoUrl,
      contactPhone: school['contactPhone']?.toString(),
      academicYearFrom: _int(period?['academicYearFrom']),
      academicYearTo: _int(period?['academicYearTo']),
      endDate: _date(period?['endDate']),
    );
  }
}

class PublicReEnrollmentGuardian {
  final String studentId;
  final String tutorId;
  final String name;
  final String relationship;
  final String cpfEnd;

  const PublicReEnrollmentGuardian({
    required this.studentId,
    required this.tutorId,
    required this.name,
    required this.relationship,
    required this.cpfEnd,
  });

  String get key => '$studentId:$tutorId';
  String get firstName => name.trim().split(RegExp(r'\s+')).first;
  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    if (parts.isEmpty) return '?';
    final first = parts.first[0];
    final last = parts.length > 1 ? parts.last[0] : '';
    return (first + last).toUpperCase();
  }

  factory PublicReEnrollmentGuardian.fromJson(Map<String, dynamic> json) {
    return PublicReEnrollmentGuardian(
      studentId: _text(json['studentId']),
      tutorId: _text(json['tutorId']),
      name: _text(json['name']),
      relationship: _text(json['relationship']),
      cpfEnd: _text(json['cpfEnd']),
    );
  }
}

class PublicReEnrollmentIdentity {
  final String studentFirstName;
  final List<PublicReEnrollmentGuardian> guardians;

  const PublicReEnrollmentIdentity({
    required this.studentFirstName,
    required this.guardians,
  });

  factory PublicReEnrollmentIdentity.fromJson(Map<String, dynamic> json) {
    final raw = json['guardians'];
    return PublicReEnrollmentIdentity(
      studentFirstName: _text(_map(json['student'])['firstName']),
      guardians: raw is List
          ? raw
              .whereType<Map<String, dynamic>>()
              .map(PublicReEnrollmentGuardian.fromJson)
              .toList()
          : const [],
    );
  }
}

enum PublicClassAvailability { open, few, full }

class PublicReEnrollmentClass {
  final String id;
  final String name;
  final String shift;
  final int? capacity;
  final int? available;
  final PublicClassAvailability availability;
  final bool sameShift;
  final double? monthlyFee;

  const PublicReEnrollmentClass({
    required this.id,
    required this.name,
    required this.shift,
    required this.capacity,
    required this.available,
    required this.availability,
    required this.sameShift,
    required this.monthlyFee,
  });

  bool get isFull => availability == PublicClassAvailability.full;

  factory PublicReEnrollmentClass.fromJson(Map<String, dynamic> json) {
    final status = _text(json['status']).toUpperCase();
    return PublicReEnrollmentClass(
      id: _text(json['id']),
      name: _text(json['name']),
      shift: _text(json['shift']),
      capacity: _int(json['capacity']),
      available: _int(json['available']),
      availability: status == 'FULL'
          ? PublicClassAvailability.full
          : status == 'FEW'
              ? PublicClassAvailability.few
              : PublicClassAvailability.open,
      sameShift: json['sameShift'] == true,
      monthlyFee: _double(json['monthlyFee']),
    );
  }
}

class PublicReEnrollmentExistingRequest {
  final String status;
  final String? protocol;
  final String targetClassName;
  final DateTime? createdAt;

  const PublicReEnrollmentExistingRequest({
    required this.status,
    required this.protocol,
    required this.targetClassName,
    required this.createdAt,
  });

  factory PublicReEnrollmentExistingRequest.fromJson(
      Map<String, dynamic> json) {
    return PublicReEnrollmentExistingRequest(
      status: _text(json['status']),
      protocol: json['protocol']?.toString(),
      targetClassName: _text(json['targetClassName']),
      createdAt: _date(json['createdAt']),
    );
  }
}

class PublicReEnrollmentOptions {
  final String eligibility;
  final int targetYear;
  final String studentFullName;
  final String studentFirstName;
  final String guardianFirstName;
  final String? guardianMaskedCpf;
  final String? currentClassName;
  final String? currentShift;
  final String? targetGrade;
  final String? targetLevel;
  final int overdueCount;
  final PublicReEnrollmentExistingRequest? request;
  final List<PublicReEnrollmentClass> classes;

  const PublicReEnrollmentOptions({
    required this.eligibility,
    required this.targetYear,
    required this.studentFullName,
    required this.studentFirstName,
    required this.guardianFirstName,
    required this.guardianMaskedCpf,
    required this.currentClassName,
    required this.currentShift,
    required this.targetGrade,
    required this.targetLevel,
    required this.overdueCount,
    required this.request,
    required this.classes,
  });

  factory PublicReEnrollmentOptions.fromJson(Map<String, dynamic> json) {
    final student = _map(json['student']);
    final guardian = _map(json['guardian']);
    final current = json['currentClass'] is Map<String, dynamic>
        ? json['currentClass'] as Map<String, dynamic>
        : null;
    final target = _map(json['target']);
    final period = _map(json['period']);
    final rawClasses = json['classes'];
    return PublicReEnrollmentOptions(
      eligibility: _text(json['eligibility']),
      targetYear: _int(target['academicYear']) ??
          _int(period['academicYearTo']) ??
          DateTime.now().year + 1,
      studentFullName: _text(student['fullName']),
      studentFirstName: _text(student['firstName']),
      guardianFirstName: _text(guardian['firstName']),
      guardianMaskedCpf: guardian['maskedCpf']?.toString(),
      currentClassName: current?['name']?.toString(),
      currentShift: current?['shift']?.toString(),
      targetGrade: target['grade']?.toString(),
      targetLevel: target['level']?.toString(),
      overdueCount: _int(_map(json['financial'])['overdueCount']) ?? 0,
      request: json['request'] is Map<String, dynamic>
          ? PublicReEnrollmentExistingRequest.fromJson(
              json['request'] as Map<String, dynamic>)
          : null,
      classes: rawClasses is List
          ? rawClasses
              .whereType<Map<String, dynamic>>()
              .map(PublicReEnrollmentClass.fromJson)
              .toList()
          : const [],
    );
  }
}

class PublicReEnrollmentVerification {
  final String token;
  final PublicReEnrollmentOptions options;

  const PublicReEnrollmentVerification({
    required this.token,
    required this.options,
  });
}

class PublicReEnrollmentReceipt {
  final String protocol;
  final String studentName;
  final String targetClassName;
  final String targetShift;
  final int academicYear;
  final bool created;

  const PublicReEnrollmentReceipt({
    required this.protocol,
    required this.studentName,
    required this.targetClassName,
    required this.targetShift,
    required this.academicYear,
    required this.created,
  });

  factory PublicReEnrollmentReceipt.fromJson(Map<String, dynamic> json) {
    final request = _map(json['request']);
    return PublicReEnrollmentReceipt(
      protocol: _text(json['protocol']),
      studentName: _text(request['studentName']),
      targetClassName: _text(request['targetClassName']),
      targetShift: _text(request['targetShift']),
      academicYear: _int(request['academicYearTo']) ?? DateTime.now().year + 1,
      created: json['created'] == true,
    );
  }
}

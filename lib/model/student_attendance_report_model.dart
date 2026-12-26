// Frequência do aluno na turma, como a API devolve em
// /attendance/classes/:turma/students/:aluno/history.

String extractAttendanceReferenceId(dynamic value) {
  if (value == null) return '';
  if (value is String) return value;
  if (value is Map) {
    final id = value['_id'] ?? value['id'];
    if (id != null) return id.toString();
  }
  return value.toString();
}

String _attendanceString(dynamic value, {String fallback = ''}) {
  if (value == null) return fallback;
  final text = value.toString().trim();
  return text.isEmpty ? fallback : text;
}

DateTime? _attendanceDate(dynamic value) {
  if (value == null) return null;
  final raw = value.toString();
  final dateOnly = raw.split('T').first;
  final parts = dateOnly.split('-');
  if (parts.length == 3) {
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (year != null && month != null && day != null) {
      return DateTime(year, month, day);
    }
  }
  return DateTime.tryParse(raw);
}

class AttendancePersonInfo {
  final String id;
  final String fullName;
  final String? photoUrl;

  const AttendancePersonInfo({
    required this.id,
    required this.fullName,
    this.photoUrl,
  });

  factory AttendancePersonInfo.fromJson(Map<String, dynamic>? json) {
    final data = json ?? const <String, dynamic>{};
    return AttendancePersonInfo(
      id: extractAttendanceReferenceId(data['id'] ?? data['_id']),
      fullName: _attendanceString(
        data['fullName'] ?? data['name'],
        fallback: 'Aluno',
      ),
      photoUrl: data['photoUrl']?.toString(),
    );
  }
}

class AttendanceClassInfo {
  final String id;
  final String name;
  final String? grade;
  final String? shift;
  final int? schoolYear;

  const AttendanceClassInfo({
    required this.id,
    required this.name,
    this.grade,
    this.shift,
    this.schoolYear,
  });

  factory AttendanceClassInfo.fromJson(Map<String, dynamic>? json) {
    final data = json ?? const <String, dynamic>{};
    return AttendanceClassInfo(
      id: extractAttendanceReferenceId(data['id'] ?? data['_id']),
      name: _attendanceString(data['name'], fallback: 'Turma'),
      grade: data['grade']?.toString(),
      shift: data['shift']?.toString(),
      schoolYear: data['schoolYear'] is int
          ? data['schoolYear'] as int
          : int.tryParse('${data['schoolYear'] ?? ''}'),
    );
  }
}

class AttendanceJustificationInfo {
  final String id;
  final String? status;
  final String? documentType;
  final String notes;
  final bool hasAttachment;
  final String? attachmentFileName;

  const AttendanceJustificationInfo({
    required this.id,
    this.status,
    this.documentType,
    this.notes = '',
    this.hasAttachment = false,
    this.attachmentFileName,
  });

  factory AttendanceJustificationInfo.fromJson(Map<String, dynamic>? json) {
    final data = json ?? const <String, dynamic>{};
    return AttendanceJustificationInfo(
      id: extractAttendanceReferenceId(data['id'] ?? data['_id']),
      status: data['status']?.toString(),
      documentType: data['documentType']?.toString(),
      notes: _attendanceString(data['notes']),
      hasAttachment: data['hasAttachment'] == true,
      attachmentFileName: data['attachmentFileName']?.toString(),
    );
  }
}

class AttendanceHistoryRecord {
  final String attendanceId;
  final DateTime date;
  final String status;
  final String absenceState;
  final String label;
  final String observation;
  final AttendanceJustificationInfo? justification;

  const AttendanceHistoryRecord({
    required this.attendanceId,
    required this.date,
    required this.status,
    required this.absenceState,
    required this.label,
    this.observation = '',
    this.justification,
  });

  bool get isPresent => status == 'PRESENT';
  bool get isAbsent => status == 'ABSENT';
  bool get isJustifiedAbsence => isAbsent && absenceState == 'APPROVED';
  bool get isNoAttendance => status == 'NO_ATTENDANCE';

  factory AttendanceHistoryRecord.fromJson(Map<String, dynamic> json) {
    return AttendanceHistoryRecord(
      attendanceId: extractAttendanceReferenceId(json['attendanceId']),
      date: _attendanceDate(json['date']) ?? DateTime.now(),
      status:
          _attendanceString(json['status'], fallback: 'PRESENT').toUpperCase(),
      absenceState: _attendanceString(json['absenceState'], fallback: 'NONE')
          .toUpperCase(),
      label: _attendanceString(json['label'], fallback: 'Presente'),
      observation: _attendanceString(json['observation']),
      justification: json['justification'] is Map<String, dynamic>
          ? AttendanceJustificationInfo.fromJson(
              json['justification'] as Map<String, dynamic>,
            )
          : null,
    );
  }
}

class AttendanceHistorySummary {
  final int totalRecords;
  final int totalClasses;
  final int presentCount;
  final int absentCount;
  final int justifiedAbsences;
  final int pendingJustifications;
  final int rejectedJustifications;
  final int expiredJustifications;
  final double presenceRate;
  final double presencePercentage;
  final bool hasTotalClassesData;
  final bool hasPresentCountData;
  final bool hasAbsentCountData;
  final bool hasPresencePercentageData;

  const AttendanceHistorySummary({
    this.totalRecords = 0,
    this.totalClasses = 0,
    this.presentCount = 0,
    this.absentCount = 0,
    this.justifiedAbsences = 0,
    this.pendingJustifications = 0,
    this.rejectedJustifications = 0,
    this.expiredJustifications = 0,
    this.presenceRate = 0,
    this.presencePercentage = 0,
    this.hasTotalClassesData = true,
    this.hasPresentCountData = true,
    this.hasAbsentCountData = true,
    this.hasPresencePercentageData = true,
  });

  bool get hasCompleteAttendanceData =>
      hasTotalClassesData &&
      hasPresentCountData &&
      hasAbsentCountData &&
      hasPresencePercentageData;

  factory AttendanceHistorySummary.fromJson(Map<String, dynamic>? json) {
    final data = json ?? const <String, dynamic>{};
    int readInt(String key) => data[key] is int
        ? data[key] as int
        : int.tryParse('${data[key] ?? ''}') ?? 0;
    double readDouble(String key) => data[key] is num
        ? (data[key] as num).toDouble()
        : double.tryParse('${data[key] ?? ''}') ?? 0;

    return AttendanceHistorySummary(
      totalRecords: readInt('totalRecords'),
      totalClasses: readInt('totalClasses'),
      presentCount: readInt('presentCount'),
      absentCount: readInt('absentCount'),
      justifiedAbsences: readInt('justifiedAbsences'),
      pendingJustifications: readInt('pendingJustifications'),
      rejectedJustifications: readInt('rejectedJustifications'),
      expiredJustifications: readInt('expiredJustifications'),
      presenceRate: readDouble('presenceRate'),
      presencePercentage: readDouble('presencePercentage'),
      hasTotalClassesData: data.containsKey('totalClasses'),
      hasPresentCountData: data.containsKey('presentCount'),
      hasAbsentCountData: data.containsKey('absentCount'),
      hasPresencePercentageData: data.containsKey('presencePercentage'),
    );
  }
}

class StudentAttendanceHistoryReport {
  final AttendanceClassInfo classInfo;
  final AttendancePersonInfo student;
  final DateTime? startDate;
  final DateTime? endDate;
  final DateTime? firstAttendanceDate;
  final AttendanceHistorySummary summary;
  final List<AttendanceHistoryRecord> records;

  const StudentAttendanceHistoryReport({
    required this.classInfo,
    required this.student,
    required this.startDate,
    required this.endDate,
    required this.firstAttendanceDate,
    required this.summary,
    required this.records,
  });

  factory StudentAttendanceHistoryReport.fromJson(Map<String, dynamic> json) {
    final period = json['period'] is Map<String, dynamic>
        ? json['period'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final records = (json['records'] as List? ?? [])
        .whereType<Map>()
        .map((item) => AttendanceHistoryRecord.fromJson(
              Map<String, dynamic>.from(item),
            ))
        .toList();

    return StudentAttendanceHistoryReport(
      classInfo: AttendanceClassInfo.fromJson(
        json['class'] is Map<String, dynamic>
            ? json['class'] as Map<String, dynamic>
            : null,
      ),
      student: AttendancePersonInfo.fromJson(
        json['student'] is Map<String, dynamic>
            ? json['student'] as Map<String, dynamic>
            : null,
      ),
      startDate: _attendanceDate(period['startDate']),
      endDate: _attendanceDate(period['endDate']),
      firstAttendanceDate: _attendanceDate(period['firstAttendanceDate']),
      summary: AttendanceHistorySummary.fromJson(
        json['summary'] is Map<String, dynamic>
            ? json['summary'] as Map<String, dynamic>
            : null,
      ),
      records: records,
    );
  }
}

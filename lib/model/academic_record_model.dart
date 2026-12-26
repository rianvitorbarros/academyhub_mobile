import 'package:academyhub_mobile/model/grade_model.dart';

class AcademicRecord {
  static const institutionLegacy = 'legacy';
  static const institutionCurrentSchool = 'current_school';
  static const institutionExternalSchool = 'external_school';
  static const gradeEntryFinalOnly = 'final_only';
  static const gradeEntryBimonthly = 'bimonthly';

  final String id;
  final String gradeLevel;
  final int schoolYear;
  final String schoolName;
  final String inepCode;
  final String city;
  final String state;
  final String? enrollmentId;
  final String? classId;
  final List<Grade> grades;
  final String? annualWorkload;
  final double? annualFrequency;
  final int? schoolDays;
  final String? completedWorkloadHours;
  final double? completedFrequency;
  final int? completedSchoolDays;
  final DateTime? transferDate;
  final DateTime? metricsMeasuredThrough;
  final String? metricsSource;
  final String finalResult;
  final String observations;
  final String approvalCriterion;
  final String institutionType;
  final String gradeEntryMode;
  final String origin;
  final Map<String, dynamic>? gradingFormulaSnapshot;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// O que a API devolveu, para não perder campos que o app não edita.
  final Map<String, dynamic> raw;

  const AcademicRecord({
    required this.id,
    required this.gradeLevel,
    required this.schoolYear,
    required this.schoolName,
    this.inepCode = '',
    required this.city,
    required this.state,
    this.enrollmentId,
    this.classId,
    required this.grades,
    this.annualWorkload,
    this.annualFrequency,
    this.schoolDays,
    this.completedWorkloadHours,
    this.completedFrequency,
    this.completedSchoolDays,
    this.transferDate,
    this.metricsMeasuredThrough,
    this.metricsSource,
    required this.finalResult,
    this.observations = '',
    this.approvalCriterion = '',
    this.institutionType = institutionLegacy,
    this.gradeEntryMode = gradeEntryFinalOnly,
    this.origin = 'legacy',
    this.gradingFormulaSnapshot,
    this.createdAt,
    this.updatedAt,
    this.raw = const {},
  });

  factory AcademicRecord.fromJson(Map<String, dynamic> json) {
    String? asId(dynamic value) {
      if (value == null) return null;
      if (value is Map) return value['_id']?.toString();
      return value.toString();
    }

    double? asDouble(dynamic value) {
      if (value == null || value == '') return null;
      return value is num ? value.toDouble() : double.tryParse('$value');
    }

    return AcademicRecord(
      id: json['_id']?.toString() ?? json['id']?.toString() ?? '',
      gradeLevel: json['gradeLevel']?.toString() ?? '',
      schoolYear: (json['schoolYear'] as num?)?.toInt() ??
          int.tryParse('${json['schoolYear']}') ??
          0,
      schoolName: json['schoolName']?.toString() ?? '',
      inepCode: json['inepCode']?.toString() ?? '',
      city: json['city']?.toString() ?? '',
      state: json['state']?.toString() ?? '',
      enrollmentId: asId(json['enrollmentId']),
      classId: asId(json['classId']),
      grades: (json['grades'] as List<dynamic>? ?? const [])
          .whereType<Map>()
          .map((item) => Grade.fromJson(Map<String, dynamic>.from(item)))
          .toList(),
      annualWorkload: json['annualWorkload']?.toString(),
      annualFrequency: asDouble(json['annualFrequency']),
      schoolDays: (json['schoolDays'] as num?)?.toInt() ??
          int.tryParse('${json['schoolDays']}'),
      completedWorkloadHours: json['completedWorkloadHours']?.toString(),
      completedFrequency: asDouble(json['completedFrequency']),
      completedSchoolDays: (json['completedSchoolDays'] as num?)?.toInt() ??
          int.tryParse('${json['completedSchoolDays']}'),
      transferDate: DateTime.tryParse(json['transferDate']?.toString() ?? ''),
      metricsMeasuredThrough:
          DateTime.tryParse(json['metricsMeasuredThrough']?.toString() ?? ''),
      metricsSource: json['metricsSource']?.toString(),
      finalResult: json['finalResult']?.toString() ?? '',
      observations: json['observations']?.toString() ?? '',
      approvalCriterion: json['approvalCriterion']?.toString() ?? '',
      institutionType: json['institutionType']?.toString() ?? institutionLegacy,
      gradeEntryMode: json['gradeEntryMode']?.toString() ?? gradeEntryFinalOnly,
      origin: json['origin']?.toString() ?? 'legacy',
      gradingFormulaSnapshot: json['gradingFormulaSnapshot'] is Map
          ? Map<String, dynamic>.from(json['gradingFormulaSnapshot'])
          : null,
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? ''),
      updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? ''),
      raw: Map<String, dynamic>.from(json),
    );
  }

  static const _serverFields = {
    '_id',
    'id',
    'createdAt',
    'updatedAt',
    'createdByUserId',
    'updatedByUserId',
  };

  Map<String, dynamic> toJson() => {
        for (final entry in raw.entries)
          if (!_serverFields.contains(entry.key)) entry.key: entry.value,
        'gradeLevel': gradeLevel,
        'schoolYear': schoolYear,
        'schoolName': schoolName,
        'inepCode': inepCode,
        'city': city,
        'state': state,
        'enrollmentId': enrollmentId,
        'classId': classId,
        'grades': grades.map((grade) => grade.toJson()).toList(),
        'annualWorkload': annualWorkload,
        'annualFrequency': annualFrequency,
        'schoolDays': schoolDays,
        'completedWorkloadHours': completedWorkloadHours,
        'completedFrequency': completedFrequency,
        'completedSchoolDays': completedSchoolDays,
        'transferDate': transferDate?.toIso8601String(),
        'metricsMeasuredThrough': metricsMeasuredThrough?.toIso8601String(),
        'metricsSource': metricsSource,
        'finalResult': finalResult,
        'observations': observations,
        'approvalCriterion': approvalCriterion,
        'institutionType': institutionType,
        'gradeEntryMode': gradeEntryMode,
        'origin': origin,
        'gradingFormulaSnapshot': gradingFormulaSnapshot,
      };

  bool get isTransferred => finalResult.toLowerCase() == 'transferido';
  String? get transcriptWorkload =>
      isTransferred ? completedWorkloadHours : annualWorkload;
  double? get transcriptFrequency =>
      isTransferred ? completedFrequency : annualFrequency;
  int? get transcriptSchoolDays =>
      isTransferred ? completedSchoolDays : schoolDays;
  bool get isImported => origin == 'system_import';
  bool get usesCurrentSchool => institutionType == institutionCurrentSchool;
  bool get usesBimonthlyGrades => gradeEntryMode == gradeEntryBimonthly;
}

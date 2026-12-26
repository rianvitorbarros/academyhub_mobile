import 'package:academyhub_mobile/model/grade_model.dart';

class AcademicHistoryContext {
  final List<String> finalResults;
  final AcademicHistoryInstitution? school;
  final AcademicHistoryEnrollment? enrollment;
  final String curriculumSource;
  final List<Grade> curriculumSubjects;

  const AcademicHistoryContext({
    required this.finalResults,
    required this.school,
    required this.enrollment,
    required this.curriculumSource,
    required this.curriculumSubjects,
  });

  factory AcademicHistoryContext.fromJson(Map<String, dynamic> json) {
    final curriculum = json['curriculum'] is Map
        ? Map<String, dynamic>.from(json['curriculum'])
        : const <String, dynamic>{};
    return AcademicHistoryContext(
      finalResults: (json['finalResults'] as List<dynamic>? ?? const [])
          .map((item) => item.toString())
          .toList(),
      school: json['school'] is Map
          ? AcademicHistoryInstitution.fromJson(
              Map<String, dynamic>.from(json['school']))
          : null,
      enrollment: json['enrollment'] is Map
          ? AcademicHistoryEnrollment.fromJson(
              Map<String, dynamic>.from(json['enrollment']))
          : null,
      curriculumSource: curriculum['source']?.toString() ?? 'none',
      curriculumSubjects: (curriculum['subjects'] as List<dynamic>? ?? const [])
          .whereType<Map>()
          .map((item) {
        final map = Map<String, dynamic>.from(item);
        return Grade.fromJson({
          ...map,
          'historicalName': map['subjectName'],
          'gradeValue': '',
          'origin': 'manual',
        });
      }).toList(),
    );
  }
}

class AcademicHistoryInstitution {
  final String id;
  final String name;
  final String legalName;
  final String inepCode;
  final String city;
  final String state;

  const AcademicHistoryInstitution({
    required this.id,
    required this.name,
    required this.legalName,
    required this.inepCode,
    required this.city,
    required this.state,
  });

  factory AcademicHistoryInstitution.fromJson(Map<String, dynamic> json) =>
      AcademicHistoryInstitution(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        legalName: json['legalName']?.toString() ?? '',
        inepCode: json['inepCode']?.toString() ?? '',
        city: json['city']?.toString() ?? '',
        state: json['state']?.toString() ?? '',
      );
}

class AcademicHistoryEnrollment {
  final String id;
  final int academicYear;
  final String status;
  final String classId;
  final String className;
  final String grade;
  final String level;

  const AcademicHistoryEnrollment({
    required this.id,
    required this.academicYear,
    required this.status,
    required this.classId,
    required this.className,
    required this.grade,
    required this.level,
  });

  factory AcademicHistoryEnrollment.fromJson(Map<String, dynamic> json) {
    final classInfo = json['class'] is Map
        ? Map<String, dynamic>.from(json['class'])
        : const <String, dynamic>{};
    return AcademicHistoryEnrollment(
      id: json['id']?.toString() ?? '',
      academicYear: (json['academicYear'] as num?)?.toInt() ?? 0,
      status: json['status']?.toString() ?? '',
      classId: classInfo['id']?.toString() ?? '',
      className: classInfo['name']?.toString() ?? '',
      grade: classInfo['grade']?.toString() ?? '',
      level: classInfo['level']?.toString() ?? '',
    );
  }
}

class AcademicHistoryImportPreview {
  final int schoolYear;
  final String enrollmentId;
  final String classId;
  final String gradeLevel;
  final List<Map<String, dynamic>> terms;
  final List<Map<String, dynamic>> subjects;
  final double minimumAverage;
  final Map<String, dynamic> formula;
  final List<String> warnings;

  const AcademicHistoryImportPreview({
    required this.schoolYear,
    required this.enrollmentId,
    required this.classId,
    required this.gradeLevel,
    required this.terms,
    required this.subjects,
    required this.minimumAverage,
    required this.formula,
    required this.warnings,
  });

  factory AcademicHistoryImportPreview.fromJson(Map<String, dynamic> json) =>
      AcademicHistoryImportPreview(
        schoolYear: (json['schoolYear'] as num?)?.toInt() ?? 0,
        enrollmentId: json['enrollmentId']?.toString() ?? '',
        classId: json['classId']?.toString() ?? '',
        gradeLevel: json['gradeLevel']?.toString() ?? '',
        terms: (json['terms'] as List<dynamic>? ?? const [])
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList(),
        subjects: (json['subjects'] as List<dynamic>? ?? const [])
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList(),
        minimumAverage: (json['minimumAverage'] as num?)?.toDouble() ?? 7,
        formula: json['formula'] is Map
            ? Map<String, dynamic>.from(json['formula'])
            : const {},
        warnings: (json['warnings'] as List<dynamic>? ?? const [])
            .map((item) => item.toString())
            .toList(),
      );
}

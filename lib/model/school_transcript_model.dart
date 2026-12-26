class SchoolTranscriptModel {
  final SchoolTranscriptStudent student;
  final int schoolYear;
  final SchoolTranscriptSchool school;
  final List<SchoolTranscriptClass> classes;
  final List<SchoolTranscriptTerm> terms;
  final List<SchoolTranscriptSubject> subjects;
  final List<String> warnings;

  const SchoolTranscriptModel({
    required this.student,
    required this.schoolYear,
    required this.school,
    required this.classes,
    required this.terms,
    required this.subjects,
    required this.warnings,
  });

  factory SchoolTranscriptModel.fromJson(Map<String, dynamic> json) {
    return SchoolTranscriptModel(
      student: SchoolTranscriptStudent.fromJson(
        _asMap(json['student']),
      ),
      schoolYear: _asInt(json['schoolYear']),
      school: SchoolTranscriptSchool.fromJson(
        _asMap(json['school']),
      ),
      classes: _asList(json['classes'])
          .map((item) => SchoolTranscriptClass.fromJson(_asMap(item)))
          .toList(),
      terms: _asList(json['terms'])
          .map((item) => SchoolTranscriptTerm.fromJson(_asMap(item)))
          .toList(),
      subjects: _asList(json['subjects'])
          .map((item) => SchoolTranscriptSubject.fromJson(_asMap(item)))
          .toList(),
      warnings:
          _asList(json['warnings']).map((item) => item.toString()).toList(),
    );
  }

  List<SchoolTranscriptTerm> get orderedTerms {
    final result = List<SchoolTranscriptTerm>.from(terms);
    result.sort((left, right) {
      if (left.order != right.order) return left.order.compareTo(right.order);
      final leftStart = left.startDate;
      final rightStart = right.startDate;
      if (leftStart != null && rightStart != null) {
        return leftStart.compareTo(rightStart);
      }
      return left.label.compareTo(right.label);
    });
    return result;
  }

  SchoolTranscriptTerm? termForBimester(int bimester) {
    for (final term in orderedTerms) {
      if (term.order == bimester) return term;
    }
    return null;
  }

  String get classesLabel {
    if (classes.isEmpty) return 'Não informado';
    final names = classes
        .map((item) => item.name.trim())
        .where((name) => name.isNotEmpty)
        .toList();
    if (names.isEmpty) return 'Não informado';
    return names.join(' / ');
  }
}

class SchoolTranscriptStudent {
  final String id;
  final String fullName;
  final String enrollmentNumber;

  const SchoolTranscriptStudent({
    required this.id,
    required this.fullName,
    required this.enrollmentNumber,
  });

  factory SchoolTranscriptStudent.fromJson(Map<String, dynamic> json) {
    return SchoolTranscriptStudent(
      id: json['id']?.toString() ?? '',
      fullName: json['fullName']?.toString() ?? '',
      enrollmentNumber: json['enrollmentNumber']?.toString() ?? '',
    );
  }
}

class SchoolTranscriptSchool {
  final String id;
  final String name;

  const SchoolTranscriptSchool({
    required this.id,
    required this.name,
  });

  factory SchoolTranscriptSchool.fromJson(Map<String, dynamic> json) {
    return SchoolTranscriptSchool(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
    );
  }
}

class SchoolTranscriptClass {
  final String id;
  final String name;

  const SchoolTranscriptClass({
    required this.id,
    required this.name,
  });

  factory SchoolTranscriptClass.fromJson(Map<String, dynamic> json) {
    return SchoolTranscriptClass(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
    );
  }
}

class SchoolTranscriptTerm {
  final String id;
  final String label;
  final int order;
  final DateTime? startDate;

  const SchoolTranscriptTerm({
    required this.id,
    required this.label,
    required this.order,
    this.startDate,
  });

  factory SchoolTranscriptTerm.fromJson(Map<String, dynamic> json) {
    return SchoolTranscriptTerm(
      id: json['id']?.toString() ?? '',
      label: json['label']?.toString() ?? '',
      order: _asInt(json['order']),
      startDate: DateTime.tryParse(json['startDate']?.toString() ?? ''),
    );
  }
}

class SchoolTranscriptSubject {
  final String subjectId;
  final String subjectName;
  final Map<String, double?> scoresByTerm;
  final Map<String, String> statusesByTerm;
  final Map<String, SchoolTranscriptScoreContext> contextsByTerm;
  final int filledTermsCount;
  final double? finalAverage;
  final String situation;

  const SchoolTranscriptSubject({
    required this.subjectId,
    required this.subjectName,
    required this.scoresByTerm,
    required this.statusesByTerm,
    this.contextsByTerm = const {},
    required this.filledTermsCount,
    this.finalAverage,
    required this.situation,
  });

  factory SchoolTranscriptSubject.fromJson(Map<String, dynamic> json) {
    return SchoolTranscriptSubject(
      subjectId: json['subjectId']?.toString() ?? '',
      subjectName: json['subjectName']?.toString() ?? 'Disciplina',
      scoresByTerm: _asMap(json['scoresByTerm']).map(
        (key, value) => MapEntry(key, _asNullableDouble(value)),
      ),
      statusesByTerm: _asMap(json['statusesByTerm']).map(
        (key, value) => MapEntry(key, value?.toString() ?? ''),
      ),
      contextsByTerm: _asMap(json['contextsByTerm']).map(
        (key, value) => MapEntry(
          key,
          SchoolTranscriptScoreContext.fromJson(_asMap(value)),
        ),
      ),
      filledTermsCount: _asInt(json['filledTermsCount']),
      finalAverage: _asNullableDouble(json['finalAverage']),
      situation: json['situation']?.toString() ?? 'Em andamento',
    );
  }
}

class SchoolTranscriptActor {
  final String id;
  final String name;
  final String role;

  const SchoolTranscriptActor({
    this.id = '',
    this.name = '',
    this.role = '',
  });

  factory SchoolTranscriptActor.fromJson(Map<String, dynamic> json) =>
      SchoolTranscriptActor(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        role: json['role']?.toString() ?? '',
      );
}

class SchoolTranscriptScoreHistoryEntry {
  final String id;
  final SchoolTranscriptActor actor;
  final String actorRole;
  final String source;
  final String reason;
  final DateTime? changedAt;
  final Map<String, dynamic> previous;
  final Map<String, dynamic> current;

  const SchoolTranscriptScoreHistoryEntry({
    this.id = '',
    this.actor = const SchoolTranscriptActor(),
    this.actorRole = '',
    this.source = '',
    this.reason = '',
    this.changedAt,
    this.previous = const {},
    this.current = const {},
  });

  factory SchoolTranscriptScoreHistoryEntry.fromJson(
    Map<String, dynamic> json,
  ) =>
      SchoolTranscriptScoreHistoryEntry(
        id: json['id']?.toString() ?? '',
        actor: SchoolTranscriptActor.fromJson(_asMap(json['actor'])),
        actorRole: json['actorRole']?.toString() ?? '',
        source: json['source']?.toString() ?? '',
        reason: json['reason']?.toString() ?? '',
        changedAt: DateTime.tryParse(json['changedAt']?.toString() ?? ''),
        previous: _asMap(json['previous']),
        current: _asMap(json['current']),
      );

  String get sourceLabel => source == 'exam_result_import'
      ? 'Importada de prova'
      : 'Lançamento manual';
}

class SchoolTranscriptScoreContext {
  final String reportCardId;
  final String classId;
  final double? score;
  final double? testScore;
  final double? activityScore;
  final double? participationScore;
  final String teacherId;
  final String teacherName;
  final SchoolTranscriptActor filledBy;
  final DateTime? filledAt;
  final SchoolTranscriptActor lastEditedBy;
  final DateTime? lastEditedAt;
  final String lastEditedRole;
  final String lastEditedSource;
  final String observation;
  final List<SchoolTranscriptScoreHistoryEntry> history;

  const SchoolTranscriptScoreContext({
    this.reportCardId = '',
    this.classId = '',
    this.score,
    this.testScore,
    this.activityScore,
    this.participationScore,
    this.teacherId = '',
    this.teacherName = '',
    this.filledBy = const SchoolTranscriptActor(),
    this.filledAt,
    this.lastEditedBy = const SchoolTranscriptActor(),
    this.lastEditedAt,
    this.lastEditedRole = '',
    this.lastEditedSource = '',
    this.observation = '',
    this.history = const [],
  });

  factory SchoolTranscriptScoreContext.fromJson(Map<String, dynamic> json) =>
      SchoolTranscriptScoreContext(
        reportCardId: json['reportCardId']?.toString() ?? '',
        classId: json['classId']?.toString() ?? '',
        score: _asNullableDouble(json['score']),
        testScore: _asNullableDouble(json['testScore']),
        activityScore: _asNullableDouble(json['activityScore']),
        participationScore: _asNullableDouble(json['participationScore']),
        teacherId: json['teacherId']?.toString() ?? '',
        teacherName: json['teacherName']?.toString() ?? '',
        filledBy: SchoolTranscriptActor.fromJson(_asMap(json['filledBy'])),
        filledAt: DateTime.tryParse(json['filledAt']?.toString() ?? ''),
        lastEditedBy:
            SchoolTranscriptActor.fromJson(_asMap(json['lastEditedBy'])),
        lastEditedAt: DateTime.tryParse(json['lastEditedAt']?.toString() ?? ''),
        lastEditedRole: json['lastEditedRole']?.toString() ?? '',
        lastEditedSource: json['lastEditedSource']?.toString() ?? '',
        observation: json['observation']?.toString() ?? '',
        history: _asList(json['history'])
            .map((item) => SchoolTranscriptScoreHistoryEntry.fromJson(
                  _asMap(item),
                ))
            .toList(),
      );

  String get lastSourceLabel => lastEditedSource == 'exam_result_import'
      ? 'Importada de prova'
      : 'Lançamento manual';
}

Map<String, dynamic> _asMap(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return const {};
}

List<dynamic> _asList(dynamic value) {
  if (value is List) return value;
  return const [];
}

int _asInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

double? _asNullableDouble(dynamic value) {
  if (value == null || value == '') return null;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString().replaceAll(',', '.'));
}

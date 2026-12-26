class Grade {
  final String? subjectId;
  final String subjectName;
  final String gradeValue;
  final String historicalName;
  final String curriculumCategory;
  final double? finalGrade;
  final String concept;
  final String specialStatus;
  final double? workloadHours;
  final List<double?> bimonthlyGrades;
  final String origin;

  /// O que a API devolveu, para não perder campos que o app não edita.
  final Map<String, dynamic> raw;

  const Grade({
    this.subjectId,
    required this.subjectName,
    required this.gradeValue,
    String? historicalName,
    this.curriculumCategory = '',
    this.finalGrade,
    this.concept = '',
    this.specialStatus = '',
    this.workloadHours,
    this.bimonthlyGrades = const [],
    this.origin = 'legacy',
    this.raw = const {},
  }) : historicalName = historicalName ?? subjectName;

  factory Grade.fromJson(Map<String, dynamic> json) {
    double? asDouble(dynamic value) {
      if (value == null || value == '') return null;
      return value is num ? value.toDouble() : double.tryParse('$value');
    }

    String? asId(dynamic value) {
      if (value == null) return null;
      if (value is Map) return value['_id']?.toString();
      return value.toString();
    }

    // Registros antigos vêm com historicalName vazio: vale o nome da disciplina.
    String filled(List<dynamic> values) => values
        .map((value) => value?.toString().trim() ?? '')
        .firstWhere((text) => text.isNotEmpty, orElse: () => 'Disciplina');
    final numeric = asDouble(json['finalGrade']);
    return Grade(
      subjectId: asId(json['subjectId']),
      subjectName: filled([json['subjectName'], json['historicalName']]),
      historicalName: filled([json['historicalName'], json['subjectName']]),
      gradeValue:
          (json['gradeValue'] ?? json['concept'] ?? numeric ?? '').toString(),
      curriculumCategory: json['curriculumCategory']?.toString() ?? '',
      finalGrade: numeric,
      concept: json['concept']?.toString() ?? '',
      specialStatus: json['specialStatus']?.toString() ?? '',
      workloadHours: asDouble(json['workloadHours']),
      bimonthlyGrades: (json['bimonthlyGrades'] as List<dynamic>? ?? const [])
          .take(4)
          .map(asDouble)
          .toList(),
      origin: json['origin']?.toString() ?? 'legacy',
      raw: Map<String, dynamic>.from(json),
    );
  }

  Map<String, dynamic> toJson() => {
        ...raw,
        'subjectId': subjectId,
        'subjectName': subjectName,
        'historicalName': historicalName,
        'gradeValue': gradeValue,
        'curriculumCategory': curriculumCategory,
        'finalGrade': finalGrade,
        'concept': concept,
        'specialStatus': specialStatus,
        'workloadHours': workloadHours,
        'bimonthlyGrades': bimonthlyGrades,
        'origin': origin,
      };

  Grade copyWith({
    String? subjectId,
    String? subjectName,
    String? gradeValue,
    String? historicalName,
    String? curriculumCategory,
    double? finalGrade,
    String? concept,
    String? specialStatus,
    double? workloadHours,
    List<double?>? bimonthlyGrades,
    String? origin,
  }) {
    return Grade(
      subjectId: subjectId ?? this.subjectId,
      subjectName: subjectName ?? this.subjectName,
      gradeValue: gradeValue ?? this.gradeValue,
      historicalName: historicalName ?? this.historicalName,
      curriculumCategory: curriculumCategory ?? this.curriculumCategory,
      finalGrade: finalGrade ?? this.finalGrade,
      concept: concept ?? this.concept,
      specialStatus: specialStatus ?? this.specialStatus,
      workloadHours: workloadHours ?? this.workloadHours,
      bimonthlyGrades: bimonthlyGrades ?? this.bimonthlyGrades,
      origin: origin ?? this.origin,
      raw: raw,
    );
  }

  /// Nota final digitada: número vira média, texto vira conceito. Os demais
  /// campos da disciplina continuam como estavam, inclusive o conceito que já
  /// acompanhava uma média.
  Grade withFinalGrade(String value) {
    final numeric = double.tryParse(value.trim().replaceAll(',', '.'));
    return _withScores(
      gradeValue: value.trim(),
      finalGrade: numeric,
      concept:
          numeric == null ? value.trim() : (finalGrade == null ? '' : concept),
      bimonthlyGrades: bimonthlyGrades,
    );
  }

  /// Nota de um bimestre (0 a 3). A média só existe com os quatro informados.
  Grade withBimonthlyGrade(int term, String value) {
    final scores = List<double?>.filled(4, null);
    for (var i = 0; i < bimonthlyGrades.length && i < 4; i++) {
      scores[i] = bimonthlyGrades[i];
    }
    scores[term] = double.tryParse(value.trim().replaceAll(',', '.'));
    final average = averageOf(scores);
    return _withScores(
      gradeValue: average == null ? '' : average.toStringAsFixed(1),
      finalGrade: average,
      concept: concept,
      bimonthlyGrades: scores,
    );
  }

  static double? averageOf(List<double?> scores) {
    if (scores.length < 4 || scores.any((value) => value == null)) return null;
    final total = scores.fold<double>(0, (sum, value) => sum + value!);
    return double.parse((total / 4).toStringAsFixed(1));
  }

  Grade _withScores({
    required String gradeValue,
    required double? finalGrade,
    required String concept,
    required List<double?> bimonthlyGrades,
  }) =>
      Grade(
        subjectId: subjectId,
        subjectName: subjectName,
        historicalName: historicalName,
        curriculumCategory: curriculumCategory,
        gradeValue: gradeValue,
        finalGrade: finalGrade,
        concept: concept,
        specialStatus: specialStatus,
        workloadHours: workloadHours,
        bimonthlyGrades: bimonthlyGrades,
        origin: origin,
        raw: raw,
      );
}

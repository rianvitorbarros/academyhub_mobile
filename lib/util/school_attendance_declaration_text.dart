import 'package:academyhub_mobile/model/student_attendance_report_model.dart';
import 'package:academyhub_mobile/model/model_alunos.dart';

enum StudentGenderGrammarType {
  feminine,
  masculine,
  neutral,
}

class StudentGenderGrammar {
  final StudentGenderGrammarType type;
  final String article;
  final String noun;
  final String fullNoun;
  final String matriculated;
  final String possessive;
  final String pronounSubject;

  const StudentGenderGrammar({
    required this.type,
    required this.article,
    required this.noun,
    required this.fullNoun,
    required this.matriculated,
    required this.possessive,
    required this.pronounSubject,
  });
}

StudentGenderGrammar getStudentGenderGrammar(Student student) {
  final gender = _normalizeForComparison(student.gender);

  if (const {'f', 'feminino', 'female', 'feminina'}.contains(gender)) {
    return const StudentGenderGrammar(
      type: StudentGenderGrammarType.feminine,
      article: 'a',
      noun: 'aluna',
      fullNoun: 'a aluna',
      matriculated: 'matriculada',
      possessive: 'da aluna',
      pronounSubject: 'a aluna',
    );
  }

  if (const {'m', 'masculino', 'male', 'masculina'}.contains(gender)) {
    return const StudentGenderGrammar(
      type: StudentGenderGrammarType.masculine,
      article: 'o',
      noun: 'aluno',
      fullNoun: 'o aluno',
      matriculated: 'matriculado',
      possessive: 'do aluno',
      pronounSubject: 'o aluno',
    );
  }

  return const StudentGenderGrammar(
    type: StudentGenderGrammarType.neutral,
    article: 'a',
    noun: 'pessoa estudante',
    fullNoun: 'a pessoa estudante',
    matriculated: 'matriculada',
    possessive: 'da pessoa estudante',
    pronounSubject: 'a pessoa estudante',
  );
}

String formatStudentArticle(Student student) =>
    getStudentGenderGrammar(student).article;

String formatStudentNoun(Student student) =>
    getStudentGenderGrammar(student).noun;

String formatMatriculatedAdjective(Student student) =>
    getStudentGenderGrammar(student).matriculated;

String formatPossessiveOfStudent(Student student) =>
    getStudentGenderGrammar(student).possessive;

String pluralizePtBr(int count, String singular, String plural) {
  return '$count ${count == 1 ? singular : plural}';
}

String formatAttendancePercentage(double value) {
  if (!value.isFinite) return '';
  final rounded = value.roundToDouble();
  if ((value - rounded).abs() < 0.000001) {
    return rounded.toInt().toString();
  }
  return value.toStringAsFixed(1).replaceAll('.', ',');
}

String buildClassDisplayName({
  required String className,
  required String gradeName,
}) {
  final formattedClass = _formatClassPart(className);
  final formattedGrade = _formatClassPart(gradeName);
  final hasClass = _hasUsefulClassValue(formattedClass);
  final hasGrade = _hasUsefulClassValue(formattedGrade);

  if (!hasClass && !hasGrade) return 'Não informada';
  if (!hasClass) return formattedGrade;
  if (!hasGrade) return formattedClass;

  final comparableClass = _normalizeForComparison(formattedClass);
  final comparableGrade = _normalizeForComparison(formattedGrade);
  if (comparableClass == comparableGrade ||
      comparableClass.startsWith('$comparableGrade ')) {
    return formattedClass;
  }
  if (comparableGrade.startsWith('$comparableClass ')) {
    return formattedGrade;
  }

  if (RegExp(r'^[A-Z]$').hasMatch(formattedClass)) {
    return '$formattedGrade $formattedClass';
  }

  return '$formattedGrade - $formattedClass';
}

String? buildAttendanceSummaryText(
  AttendanceHistorySummary? attendanceData,
  StudentGenderGrammar grammar,
) {
  if (attendanceData == null ||
      !attendanceData.hasCompleteAttendanceData ||
      attendanceData.totalClasses <= 0) {
    return null;
  }

  final percentage =
      formatAttendancePercentage(attendanceData.presencePercentage);
  if (percentage.isEmpty) return null;

  final presenceText =
      pluralizePtBr(attendanceData.presentCount, 'presença', 'presenças');
  final absenceText =
      pluralizePtBr(attendanceData.absentCount, 'falta', 'faltas');
  final totalClassesText = pluralizePtBr(
    attendanceData.totalClasses,
    'registro analisado',
    'registros analisados',
  );

  return 'Conforme os registros de frequência da instituição, '
      '${grammar.pronounSubject} possui frequência escolar de $percentage%, '
      'com $presenceText, $absenceText, em um total de $totalClassesText '
      'no período apurado.';
}

String buildAttendanceFallbackText(StudentGenderGrammar grammar) {
  return 'Declaramos ainda que a frequência escolar '
      '${grammar.possessive} é acompanhada conforme os registros internos '
      'da instituição.';
}

bool _hasUsefulClassValue(String value) {
  final normalized = _normalizeForComparison(value);
  // Cadastros incompletos às vezes trazem só pontuação (ex.: "." ou "-")
  // no campo da série; isso não identifica nada e não deve ir ao documento.
  if (!RegExp(r'[a-z0-9]').hasMatch(normalized)) return false;
  return normalized.isNotEmpty &&
      normalized != 'n/a' &&
      normalized != 'nao informado' &&
      normalized != 'nao informada';
}

String _formatClassPart(String value) {
  final compact = value.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (compact.isEmpty) return '';

  final normalizedOrdinal = compact.replaceAllMapped(
    RegExp(r'(\d)\s*[°ª]'),
    (match) => '${match.group(1)}º',
  );
  final words = normalizedOrdinal.split(' ');
  final isAllUppercase = normalizedOrdinal == normalizedOrdinal.toUpperCase();
  if (!isAllUppercase) return normalizedOrdinal;

  return words.asMap().entries.map((entry) {
    final index = entry.key;
    final word = entry.value;
    final comparison = _normalizeForComparison(word);

    if (RegExp(r'^[IVXLCDM]+$').hasMatch(word)) return word;
    if (RegExp(r'^[A-Z]$').hasMatch(word)) return word;
    if (index > 0 &&
        const {'a', 'as', 'da', 'das', 'de', 'do', 'dos', 'e', 'em'}
            .contains(comparison)) {
      return comparison;
    }
    if (comparison == 'periodo') return 'Período';
    return word.substring(0, 1).toUpperCase() + word.substring(1).toLowerCase();
  }).join(' ');
}

String _normalizeForComparison(String value) {
  return value
      .trim()
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('à', 'a')
      .replaceAll('â', 'a')
      .replaceAll('ã', 'a')
      .replaceAll('é', 'e')
      .replaceAll('ê', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ô', 'o')
      .replaceAll('õ', 'o')
      .replaceAll('ú', 'u')
      .replaceAll('ü', 'u')
      .replaceAll('ç', 'c')
      .replaceAll(RegExp(r'\s+'), ' ');
}

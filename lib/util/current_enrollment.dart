import 'package:academyhub_mobile/model/enrollment_model.dart';

/// Matrícula do ano corrente. Com a pré-matrícula feita, o aluno também tem a
/// do próximo ano ativa, mas ela só passa a valer quando o ano começa.
/// Sem nenhuma até o ano corrente, vale a futura mais próxima.
Enrollment? pickCurrentEnrollment(List<Enrollment> enrollments, {int? year}) {
  final current = year ?? DateTime.now().year;
  int yearOf(Enrollment item) =>
      item.academicYear == 0 ? item.classInfo.schoolYear : item.academicYear;
  final sorted = [...enrollments]
    ..sort((a, b) => yearOf(a).compareTo(yearOf(b)));
  final started = sorted.where((item) => yearOf(item) <= current);
  if (started.isNotEmpty) return started.last;
  return sorted.isEmpty ? null : sorted.first;
}

/// Matrícula atual de cada aluno, por id do aluno.
Map<String, Enrollment> currentEnrollmentByStudent(
    Iterable<Enrollment> enrollments) {
  final byStudent = <String, List<Enrollment>>{};
  for (final item in enrollments) {
    (byStudent[item.student.id] ??= []).add(item);
  }
  return {
    for (final MapEntry(:key, :value) in byStudent.entries)
      key: value.length == 1 ? value.first : pickCurrentEnrollment(value)!,
  };
}

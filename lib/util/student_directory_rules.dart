import 'package:academyhub_mobile/model/enrollment_model.dart';
import 'package:academyhub_mobile/model/model_alunos.dart';
import 'package:academyhub_mobile/model/tutor_model.dart';
import 'package:academyhub_mobile/util/current_enrollment.dart';

/// Por quanto tempo, a partir da primeira matrícula, o aluno é "Novo".
const newStudentMonths = 2;

const _accents = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', //
  'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
  'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i',
  'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o',
  'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u',
  'ç': 'c', 'ñ': 'n', 'ý': 'y', 'ÿ': 'y',
};

/// Texto para comparar: minúsculo, sem acento e sem espaço sobrando.
String foldText(String text) => text
    .toLowerCase()
    // Acento gravado à parte da letra (comum em nome copiado de um Mac).
    .replaceAll(RegExp('[\u0300-\u036f]'), '')
    .split('')
    .map((letter) => _accents[letter] ?? letter)
    .join()
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

String onlyDigits(String text) => text.replaceAll(RegExp(r'\D'), '');

/// Responsável que aparece na lista: a mãe; senão o pai; senão outro
/// vinculado.
TutorInStudent? listGuardian(Student student) {
  final named = student.tutors
      .where((link) => link.tutorInfo.fullName.trim().isNotEmpty)
      .toList();
  for (final wanted in const ['mae', 'pai']) {
    for (final link in named) {
      if (foldText(link.relationship) == wanted) return link;
    }
  }
  return named.firstOrNull;
}

/// "Joana Alves (mãe)" ou "Sem responsável".
String listGuardianLabel(Student student) {
  final guardian = listGuardian(student);
  if (guardian == null) return 'Sem responsável';
  final relationship = guardian.relationship.trim().toLowerCase();
  final name = guardian.tutorInfo.fullName.trim();
  return relationship.isEmpty ? name : '$name ($relationship)';
}

/// Quem paga as mensalidades; nulo quando é o próprio aluno.
TutorInStudent? financialGuardian(Student student) {
  if (student.financialResp == 'STUDENT') return null;
  return student.tutors
          .where((link) => link.tutorInfo.id == student.financialTutorId)
          .firstOrNull ??
      student.tutors.firstOrNull;
}

/// Data gravada sem hora (nascimento): vale o dia escrito, em qualquer fuso.
DateTime calendarDay(DateTime date) =>
    DateTime(date.year, date.month, date.day);

int? ageOn(DateTime? birthDate, DateTime today) {
  if (birthDate == null) return null;
  var age = today.year - birthDate.year;
  if (today.month < birthDate.month ||
      (today.month == birthDate.month && today.day < birthDate.day)) {
    age--;
  }
  return age < 0 ? null : age;
}

/// Mesmo dia, [months] meses depois; o último dia quando o mês é mais curto.
DateTime addCalendarMonths(DateTime day, int months) {
  final lastDay = DateTime(day.year, day.month + months + 1, 0).day;
  return DateTime(
      day.year, day.month + months, day.day > lastDay ? lastDay : day.day);
}

/// Verdadeiro do dia da primeira matrícula até a véspera de completar
/// [newStudentMonths] meses.
bool isNewStudent(DateTime? firstEnrollment, DateTime today) {
  if (firstEnrollment == null) return false;
  final start = calendarDay(firstEnrollment.toLocal());
  final day = calendarDay(today);
  return !day.isBefore(start) &&
      day.isBefore(addCalendarMonths(start, newStudentMonths));
}

/// Algum cuidado de saúde informado. Mesma regra do desktop.
bool hasHealthAlert(Student student) {
  final data = student.healthInfo.toJson();
  const flags = [
    'hasHealthCondition', 'hasHealthProblem', 'hasMedicalCondition', //
    'usesContinuousMedication', 'takesMedication', 'hasDisability',
    'hasAllergies', 'hasAllergy', 'hasMedicationAllergy',
    'hasNeurodevelopmentalCondition', 'wearsGlasses', 'hasVisionProblem',
    'hasFoodRestriction',
  ];
  const details = [
    'allergies', 'disabilities', 'neurodevelopmentalConditions', //
    'foodRestrictions', 'healthConditionDetails', 'foodObservations',
    'foodRestrictionDetails', 'healthProblemDetails',
    'medicalConditionDetails', 'allergyDetails', 'medicationDetails',
    'accessibilityNeeds', 'neurodevelopmentalDetails', 'glassesUseDetails',
    'generalNotes',
  ];
  return flags.any((key) => data[key] == true) ||
      details.any((key) {
        final value = data[key];
        if (value is List) return value.isNotEmpty;
        return value != null && value.toString().trim().isNotEmpty;
      });
}

/// Um aluno da lista, com o que a busca e os filtros usam já calculado.
class StudentEntry {
  final Student student;

  /// Matrícula que vale hoje; nula sem matrícula ativa.
  final Enrollment? enrollment;

  /// Primeira matrícula na escola, contando as que já terminaram.
  final DateTime? firstEnrollment;
  final String _searchText;
  final List<String> _phones;
  final bool healthAlert;

  /// Score de quem paga; nulo enquanto não há histórico.
  final int? score;

  StudentEntry(this.student, {this.enrollment, this.firstEnrollment})
      : _searchText = foldText([
          student.fullName,
          for (final link in student.tutors) link.tutorInfo.fullName,
          student.motherName ?? '',
          student.fatherName ?? '',
          student.enrollmentNumber ?? '',
        ].join(' | ')),
        _phones = [
          student.phoneNumber ?? '',
          for (final link in student.tutors) link.tutorInfo.phoneNumber,
        ].map(onlyDigits).where((phone) => phone.isNotEmpty).toList(),
        healthAlert = hasHealthAlert(student),
        score = _score(student);

  static int? _score(Student student) {
    final score = financialGuardian(student)?.tutorInfo.financialScore;
    return score == null || score.status == 'not_calculated'
        ? null
        : score.value;
  }

  String get className => enrollment?.classInfo.name.trim() ?? '';

  int? age(DateTime today) => ageOn(student.birthDateOrNull, today);

  /// "2º ano B · 7 anos". Sem data de nascimento, só a turma.
  String subtitle(DateTime today) {
    final years = age(today);
    return [
      className.isEmpty ? 'Sem turma' : className,
      if (years != null) years == 1 ? '1 ano' : '$years anos',
    ].join(' · ');
  }

  bool matches(String query) {
    final text = foldText(query);
    if (text.isEmpty) return true;
    if (text.split(' ').every(_searchText.contains)) return true;
    // Só números, com ou sem parênteses e traço: pode ser um telefone.
    if (RegExp(r'[a-z]').hasMatch(text)) return false;
    final digits = onlyDigits(text);
    return digits.length >= 3 && _phones.any((phone) => phone.contains(digits));
  }
}

/// Junta alunos e matrículas. [enrollments] traz todas as situações: as antigas
/// dizem quando o aluno entrou na escola.
List<StudentEntry> buildStudentEntries(
  Iterable<Student> students,
  Iterable<Enrollment> enrollments,
) {
  final current = currentEnrollmentByStudent(
      enrollments.where((item) => item.status == 'Ativa'));
  final first = <String, DateTime>{};
  for (final item in enrollments) {
    final date = item.enrollmentDateOrNull;
    if (date == null) continue;
    final known = first[item.student.id];
    if (known == null || date.isBefore(known)) first[item.student.id] = date;
  }
  return [
    for (final student in students)
      StudentEntry(student,
          enrollment: current[student.id], firstEnrollment: first[student.id]),
  ];
}

enum StudentOrder {
  newest('Mais novos', 'Mais novos primeiro'),
  name('Nome (A–Z)', 'Em ordem alfabética'),
  highScore('Maior score', 'Maior score primeiro'),
  lowScore('Menor score', 'Menor score primeiro');

  final String label;
  final String description;
  const StudentOrder(this.label, this.description);
}

class StudentFilters {
  /// Nulo: todos.
  final bool? enrolled;
  final String? classId;
  final bool? healthAlert;
  final int? minAge;
  final int? maxAge;
  final StudentOrder order;

  const StudentFilters({
    this.enrolled,
    this.classId,
    this.healthAlert,
    this.minAge,
    this.maxAge,
    this.order = StudentOrder.newest,
  });

  StudentFilters copyWith({
    bool? Function()? enrolled,
    String? Function()? classId,
    bool? Function()? healthAlert,
    int? Function()? minAge,
    int? Function()? maxAge,
    StudentOrder? order,
  }) =>
      StudentFilters(
        enrolled: enrolled == null ? this.enrolled : enrolled(),
        classId: classId == null ? this.classId : classId(),
        healthAlert: healthAlert == null ? this.healthAlert : healthAlert(),
        minAge: minAge == null ? this.minAge : minAge(),
        maxAge: maxAge == null ? this.maxAge : maxAge(),
        order: order ?? this.order,
      );

  int get activeCount => [
        enrolled != null,
        classId != null,
        healthAlert != null,
        minAge != null || maxAge != null,
        order != StudentOrder.newest,
      ].where((active) => active).length;

  String? get ageLabel => switch ((minAge, maxAge)) {
        (null, null) => null,
        (final min?, null) => 'A partir de $min anos',
        (null, final max?) => 'Até $max anos',
        (final min?, final max?) when min == max => '$min anos',
        (final min?, final max?) => '$min a $max anos',
      };

  bool accepts(StudentEntry entry, DateTime today) {
    if (enrolled != null && enrolled != (entry.enrollment != null)) {
      return false;
    }
    if (classId != null && entry.enrollment?.classInfo.id != classId) {
      return false;
    }
    if (healthAlert != null && healthAlert != entry.healthAlert) return false;
    if (minAge != null || maxAge != null) {
      final age = entry.age(today);
      if (age == null) return false;
      if (minAge != null && age < minAge!) return false;
      if (maxAge != null && age > maxAge!) return false;
    }
    return true;
  }
}

/// Mais novos primeiro pela data do cadastro; o id desempata sempre do mesmo
/// jeito. Sem data conhecida vai para o fim.
int compareNewestFirst(Student a, Student b) {
  final dateA = a.createdAtOrNull;
  final dateB = b.createdAtOrNull;
  if (dateA != null && dateB != null) {
    final byDate = dateB.compareTo(dateA);
    if (byDate != 0) return byDate;
  } else if (dateA != null || dateB != null) {
    return dateA == null ? 1 : -1;
  }
  return b.id.compareTo(a.id);
}

List<StudentEntry> filterStudents(
  List<StudentEntry> entries, {
  String query = '',
  StudentFilters filters = const StudentFilters(),
  required DateTime today,
}) {
  final result = entries
      .where((entry) => entry.matches(query) && filters.accepts(entry, today))
      .toList();
  int byScore(StudentEntry a, StudentEntry b, {required bool descending}) {
    // Sem histórico fica no fim nas duas ordens.
    if (a.score == null || b.score == null) {
      if (a.score == b.score) return compareNewestFirst(a.student, b.student);
      return a.score == null ? 1 : -1;
    }
    final order = descending
        ? b.score!.compareTo(a.score!)
        : a.score!.compareTo(b.score!);
    return order != 0 ? order : compareNewestFirst(a.student, b.student);
  }

  switch (filters.order) {
    case StudentOrder.newest:
      result.sort((a, b) => compareNewestFirst(a.student, b.student));
    case StudentOrder.name:
      final names = {
        for (final entry in result) entry: foldText(entry.student.fullName),
      };
      result.sort((a, b) {
        final order = names[a]!.compareTo(names[b]!);
        return order != 0 ? order : compareNewestFirst(a.student, b.student);
      });
    case StudentOrder.highScore:
      result.sort((a, b) => byScore(a, b, descending: true));
    case StudentOrder.lowScore:
      result.sort((a, b) => byScore(a, b, descending: false));
  }
  return result;
}

/// Número da linha, decrescente: com 28 resultados vai de 28 a 1.
int studentRowNumber(int total, int index) => total - index;

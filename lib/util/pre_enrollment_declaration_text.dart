import 'package:academyhub_mobile/util/next_year_seat_reservation.dart';
import 'package:academyhub_mobile/util/school_attendance_declaration_text.dart';

/// Parágrafos da Declaração de Pré-Matrícula e Reserva de Vaga.
List<String> buildPreEnrollmentDeclarationText({
  required StudentGenderGrammar grammar,
  required String studentName,
  required String enrollmentCode,
  required NextYearSeatReservation reservation,
  String? currentClassName,
  String? currentGradeName,
  int? currentAcademicYear,
}) {
  final year = reservation.academicYear;
  final preEnrolled = switch (grammar.type) {
    StudentGenderGrammarType.feminine => 'encontra-se pré-matriculada',
    StudentGenderGrammarType.masculine => 'encontra-se pré-matriculado',
    StudentGenderGrammarType.neutral => 'possui pré-matrícula realizada',
  };

  final grade = buildClassDisplayName(
    className: '',
    gradeName: reservation.gradeName,
  );
  final details = <String>[
    if (reservation.levelName.trim().isNotEmpty) reservation.levelName.trim(),
    if (reservation.shiftName.trim().isNotEmpty)
      'turno ${reservation.shiftName.trim().toLowerCase()}',
  ];
  final detailText = details.isEmpty ? '' : ' (${details.join(', ')})';

  final seat = reservation.hasDefinedClass
      ? 'com vaga garantida na turma ${buildClassDisplayName(className: reservation.className, gradeName: reservation.gradeName)}$detailText'
      : 'com vaga garantida no $grade$detailText, sendo a turma definida pela escola antes do início das aulas';

  final hasCurrent = (currentClassName ?? '').trim().isNotEmpty &&
      currentAcademicYear != null &&
      currentAcademicYear < year;
  final current = hasCurrent
      ? ', atualmente ${grammar.matriculated} na turma ${buildClassDisplayName(className: currentClassName!, gradeName: currentGradeName ?? '')} no ano letivo de $currentAcademicYear,'
      : ',';

  return [
    'Declaramos, para os devidos fins, que ${grammar.fullNoun} $studentName, '
        'matrícula $enrollmentCode$current $preEnrolled nesta instituição de '
        'ensino para o ano letivo de $year, $seat.',
    'A vaga está reservada em nome ${grammar.possessive} para o ano letivo '
        'de $year, conforme o processo de rematrícula/matrícula registrado '
        'no sistema da escola.',
  ];
}

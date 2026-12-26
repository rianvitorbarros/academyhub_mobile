import 'package:academyhub_mobile/model/enrollment_model.dart';
import 'package:academyhub_mobile/model/re_enrollment_request_model.dart';

/// Vaga garantida do aluno num ano letivo futuro (pré-matrícula).
class NextYearSeatReservation {
  const NextYearSeatReservation({
    required this.academicYear,
    required this.gradeName,
    this.className = '',
    this.levelName = '',
    this.shiftName = '',
    this.enrollmentId,
    this.reEnrollmentRequestId,
  });

  final int academicYear;
  final String gradeName;

  /// Vazio quando a escola aprovou a vaga na série, mas ainda não definiu a
  /// turma.
  final String className;
  final String levelName;
  final String shiftName;
  final String? enrollmentId;
  final String? reEnrollmentRequestId;

  bool get hasDefinedClass => className.trim().isNotEmpty;

  Map<String, dynamic> toMetadata() => {
        'reservationAcademicYear': academicYear,
        'reservationGrade': gradeName,
        if (hasDefinedClass) 'reservationClass': className,
        if (levelName.isNotEmpty) 'reservationLevel': levelName,
        if (shiftName.isNotEmpty) 'reservationShift': shiftName,
        if (enrollmentId != null) 'reservationEnrollmentId': enrollmentId,
        if (reEnrollmentRequestId != null)
          'reEnrollmentRequestId': reEnrollmentRequestId,
      };
}

/// Resultado da busca: a vaga, ou o motivo de não poder emitir a declaração.
class NextYearSeatReservationResult {
  const NextYearSeatReservationResult.reserved(
      NextYearSeatReservation this.reservation)
      : blockingMessage = null;
  const NextYearSeatReservationResult.blocked(String this.blockingMessage)
      : reservation = null;

  final NextYearSeatReservation? reservation;
  final String? blockingMessage;
}

/// Decide se há vaga garantida para o aluno num ano letivo depois de
/// [currentYear].
///
/// Vale como vaga garantida:
/// 1. uma matrícula ativa num ano futuro (rematrícula efetivada ou matrícula
///    feita pela secretaria) — com a turma;
/// 2. uma rematrícula APROVADA para um ano futuro, ainda sem turma — com a
///    série, turno e etapa aprovados.
///
/// Rematrícula pendente, recusada ou cancelada não garante vaga.
NextYearSeatReservationResult resolveNextYearSeatReservation({
  required List<Enrollment> enrollments,
  required List<ReEnrollmentRequest> requests,
  required int currentYear,
}) {
  final futureEnrollments = enrollments
      .where(
          (item) => item.academicYear > currentYear && item.status == 'Ativa')
      .toList()
    ..sort((a, b) => a.academicYear.compareTo(b.academicYear));

  if (futureEnrollments.isNotEmpty) {
    final enrollment = futureEnrollments.first;
    final classInfo = enrollment.classInfo;
    ReEnrollmentRequest? origin;
    for (final request in requests) {
      if (request.enrollmentId == enrollment.id) origin = request;
    }
    return NextYearSeatReservationResult.reserved(NextYearSeatReservation(
      academicYear: enrollment.academicYear,
      gradeName: classInfo.grade.trim().isNotEmpty
          ? classInfo.grade
          : (origin?.targetGradeName ?? ''),
      className: classInfo.name,
      levelName: (classInfo.level ?? '').trim().isNotEmpty
          ? classInfo.level!
          : (origin?.targetLevelName ?? ''),
      shiftName: classInfo.shift.trim().isNotEmpty
          ? classInfo.shift
          : (origin?.targetShiftName ?? ''),
      enrollmentId: enrollment.id,
      reEnrollmentRequestId: origin?.id,
    ));
  }

  final future = requests
      .where((item) => item.academicYearTo > currentYear)
      .toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  for (final request in future) {
    if (request.status != 'APPROVED') continue;
    final targetClassName = request.targetClass?['name']?.toString() ?? '';
    return NextYearSeatReservationResult.reserved(NextYearSeatReservation(
      academicYear: request.academicYearTo,
      gradeName: request.targetGradeName,
      // Sem matrícula criada, a turma sugerida ainda pode mudar: só entra no
      // documento quando a rematrícula foi efetivada (caso 1).
      className: request.enrollmentId != null ? targetClassName : '',
      levelName: request.targetLevelName,
      shiftName: request.targetShiftName,
      enrollmentId: request.enrollmentId,
      reEnrollmentRequestId: request.id,
    ));
  }

  for (final request in future) {
    if (request.status == 'PENDING') {
      return NextYearSeatReservationResult.blocked(
        'A rematrícula para ${request.academicYearTo} ainda está aguardando '
        'aprovação da escola. Aprove-a em Rematrículas para emitir a '
        'declaração de pré-matrícula.',
      );
    }
  }

  final nextYear = currentYear + 1;
  return NextYearSeatReservationResult.blocked(
    'Este aluno não tem pré-matrícula aprovada para $nextYear ou anos '
    'seguintes. Aprove a rematrícula ou faça a matrícula na turma do próximo '
    'ano letivo para emitir a declaração.',
  );
}

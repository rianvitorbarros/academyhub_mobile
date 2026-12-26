import 'dart:async';

import 'package:academyhub_mobile/model/enrollment_model.dart';
import 'package:academyhub_mobile/model/model_alunos.dart';
import 'package:academyhub_mobile/services/enrollment_service.dart';
import 'package:academyhub_mobile/services/student_service.dart';
import 'package:academyhub_mobile/util/student_directory_rules.dart';
import 'package:flutter/foundation.dart';

/// Alunos e matrículas da escola, compartilhados entre a lista e a ficha.
///
/// Uma ação na ficha atualiza só aquele aluno aqui, e a lista acompanha.
class StudentDirectory extends ChangeNotifier {
  StudentDirectory({StudentService? students, EnrollmentService? enrollments})
      : _studentService = students ?? StudentService(),
        _enrollmentService = enrollments ?? EnrollmentService();

  final StudentService _studentService;
  final EnrollmentService _enrollmentService;

  List<Student> _students = [];

  /// Todas as situações: as encerradas dizem quando o aluno entrou na escola.
  List<Enrollment> _enrollments = [];
  List<StudentEntry> _entries = [];
  bool _loaded = false;
  bool _disposed = false;
  Object? _error;

  List<StudentEntry> get entries => _entries;
  bool get loaded => _loaded;

  /// Falha do primeiro carregamento. Depois dele, a lista antiga continua.
  Object? get error => _error;

  StudentEntry? entryOf(String studentId) =>
      _entries.where((entry) => entry.student.id == studentId).firstOrNull;

  /// Matrículas ativas do aluno, inclusive a do próximo ano.
  List<Enrollment> activeEnrollmentsOf(String studentId) => _enrollments
      .where((item) => item.student.id == studentId && item.status == 'Ativa')
      .toList();

  /// Turmas com alunos hoje, em ordem de nome.
  List<(String, String)> get classes {
    final byId = <String, String>{
      for (final entry in _entries)
        if (entry.enrollment != null && entry.className.isNotEmpty)
          entry.enrollment!.classInfo.id: entry.className,
    };
    return [for (final item in byId.entries) (item.key, item.value)]
      ..sort((a, b) => foldText(a.$2).compareTo(foldText(b.$2)));
  }

  Future<void> load(String token) async {
    if (_error != null) {
      _error = null;
      notifyListeners();
    }
    try {
      final (students, enrollments) = await (
        _studentService.getStudents(token),
        _enrollmentService.getEnrollments(token),
      ).wait;
      _students = students;
      _enrollments = enrollments;
      _loaded = true;
      _rebuild();
    } on ParallelWaitError catch (failure) {
      final (studentsError, enrollmentsError) =
          failure.errors as (AsyncError?, AsyncError?);
      final error = (studentsError ?? enrollmentsError)!.error;
      if (_loaded) throw error;
      _error = error;
      _notify();
    }
  }

  /// Busca de novo um aluno e as matrículas dele.
  Future<void> refreshStudent(String studentId, String token) async {
    final (student, enrollments) = await (
      _studentService.getStudentById(studentId, token),
      _enrollmentService.getEnrollments(token, filter: {'student': studentId}),
    ).wait;
    _enrollments = [
      ..._enrollments.where((item) => item.student.id != studentId),
      ...enrollments.where((item) => item.student.id == studentId),
    ];
    putStudent(student);
  }

  /// Troca o cadastro do aluno pelo que a API acabou de devolver.
  void putStudent(Student student) {
    final index = _students.indexWhere((item) => item.id == student.id);
    _students = [..._students];
    index < 0 ? _students.add(student) : _students[index] = student;
    _rebuild();
  }

  void _rebuild() {
    _entries = buildStudentEntries(_students, _enrollments);
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

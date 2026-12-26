import 'package:academyhub_mobile/model/enrollment_model.dart';
import 'package:academyhub_mobile/model/model_alunos.dart';
import 'package:academyhub_mobile/util/student_directory_rules.dart';
import 'package:flutter_test/flutter_test.dart';

Student _student(
  String id, {
  String? name,
  String? createdAt = '2026-01-10T12:00:00Z',
  String? birthDate = '2016-06-15T00:00:00Z',
  List<(String, String)> tutors = const [],
  String phone = '94 90000-0000',
  int? score,
  Map<String, dynamic> health = const {},
}) =>
    Student.fromJson({
      '_id': id,
      'fullName': name ?? 'Aluno $id',
      'enrollmentNumber': '2026000$id',
      'createdAt': createdAt,
      'birthDate': birthDate,
      'healthInfo': health,
      'tutors': [
        for (final (index, (relationship, tutor)) in tutors.indexed)
          {
            'relationship': relationship,
            'tutorId': {
              '_id': '$id-t$index',
              'fullName': tutor,
              'phoneNumber': phone,
              if (score != null)
                'financialScore': {'value': score, 'status': 'calculated'},
            },
          },
      ],
    });

Enrollment _enrollment(
  String student, {
  required String? date,
  String status = 'Ativa',
  int year = 2026,
  String className = '5º ano A',
}) =>
    Enrollment.fromJson({
      '_id': '$student-$year-$status',
      'student': {'_id': student},
      'class': {'_id': className, 'name': className, 'schoolYear': year},
      'academicYear': year,
      'enrollmentDate': date,
      'status': status,
    });

void main() {
  final today = DateTime(2026, 7, 20, 9);
  List<String> ids(Iterable<StudentEntry> list) =>
      [for (final entry in list) entry.student.id];

  group('ordem e número', () {
    final entries = buildStudentEntries([
      _student('1', createdAt: '2024-03-01T10:00:00Z'),
      _student('2', createdAt: '2026-07-01T10:00:00Z'),
      _student('3', createdAt: null),
      _student('4', createdAt: '2026-07-01T10:00:00Z'),
      _student('5', createdAt: 'data ruim'),
      _student('6', createdAt: '2025-03-01T10:00:00Z'),
    ], []);

    test('mais novos primeiro, desempate fixo pelo id e sem data no fim', () {
      const expected = ['4', '2', '6', '1', '5', '3'];
      expect(ids(filterStudents(entries, today: today)), expected);
      expect(ids(filterStudents(entries.reversed.toList(), today: today)),
          expected);
    });

    test('número decresce do total até 1', () {
      expect(studentRowNumber(400, 0), 400);
      expect(studentRowNumber(400, 399), 1);
    });

    test('com busca ou filtro conta só os resultados', () {
      final many = buildStudentEntries([
        for (var i = 100; i < 500; i++)
          _student('$i', name: i < 128 ? 'Bruno $i' : 'Outro $i'),
      ], []);
      final found = filterStudents(many, query: 'bruno', today: today);
      expect(found, hasLength(28));
      expect(studentRowNumber(found.length, 0), 28);
      expect(studentRowNumber(found.length, found.length - 1), 1);
    });

    test('nome ignora acento e score sem histórico fica no fim', () {
      final list = buildStudentEntries([
        _student('1', name: 'Zeca', tutors: [('Mãe', 'A')], score: 800),
        _student('2', name: 'Álvaro', tutors: [('Mãe', 'B')], score: 300),
        _student('3', name: 'Bia', tutors: [('Mãe', 'C')]),
      ], []);
      List<String> by(StudentOrder order) => ids(filterStudents(list,
          filters: StudentFilters(order: order), today: today));
      expect(by(StudentOrder.name), ['2', '3', '1']);
      expect(by(StudentOrder.highScore), ['1', '2', '3']);
      expect(by(StudentOrder.lowScore), ['2', '1', '3']);
    });
  });

  group('responsável', () {
    String label(List<(String, String)> tutors) =>
        listGuardianLabel(_student('1', tutors: tutors));

    test('mãe antes do pai, em qualquer ordem', () {
      expect(label([('Pai', 'Carlos'), ('Mãe', 'Joana')]), 'Joana (mãe)');
      expect(label([('Pai', 'Carlos'), ('MAE', 'Joana')]), 'Joana (mae)');
    });
    test('sem mãe, o pai; sem os dois, outro vinculado', () {
      expect(label([('Tio', 'Rui'), ('Pai', 'Carlos')]), 'Carlos (pai)');
      expect(label([('Avó', 'Rita')]), 'Rita (avó)');
    });
    test('sem ninguém', () => expect(label([]), 'Sem responsável'));
  });

  group('etiqueta Novo', () {
    bool novo(String? date, DateTime day) =>
        isNewStudent(DateTime.tryParse(date ?? ''), day);

    test('vai até a véspera de completar 2 meses', () {
      expect(novo('2026-05-20T15:00:00', DateTime(2026, 5, 20, 8)), isTrue);
      expect(novo('2026-05-20T15:00:00', DateTime(2026, 7, 19, 23)), isTrue);
      expect(novo('2026-05-20T15:00:00', DateTime(2026, 7, 20)), isFalse);
    });

    test('mês mais curto conta até o último dia', () {
      expect(novo('2025-12-31T10:00:00', DateTime(2026, 2, 27)), isTrue);
      expect(novo('2025-12-31T10:00:00', DateTime(2026, 2, 28)), isFalse);
    });

    test('rematrícula, pré-matrícula e troca de turma não voltam a ser novo',
        () {
      final entry = buildStudentEntries([
        _student('1'),
      ], [
        _enrollment('1',
            date: '2025-01-15T10:00:00Z', year: 2025, status: 'Concluído'),
        _enrollment('1', date: '2026-07-01T10:00:00Z', className: '6º ano'),
        _enrollment('1', date: '2026-07-18T10:00:00Z', year: 2027),
      ]).single;
      expect(entry.className, '6º ano');
      expect(isNewStudent(entry.firstEnrollment, today), isFalse);
    });

    test('sem matrícula ou com data inválida não recebe', () {
      expect(novo(null, today), isFalse);
      final entries = buildStudentEntries(
          [_student('1'), _student('2')], [_enrollment('1', date: 'ontem')]);
      expect(entries.map((e) => isNewStudent(e.firstEnrollment, today)),
          [false, false]);
    });
  });

  test('data de nascimento ausente ou inválida não vira idade', () {
    for (final date in [null, 'xx']) {
      final entry = buildStudentEntries([_student('1', birthDate: date)], []);
      expect(entry.single.subtitle(today), 'Sem turma');
    }
  });

  test('turma e idade; aniversário conta no dia, em qualquer fuso', () {
    final entry =
        buildStudentEntries([_student('1')], [_enrollment('1', date: null)])
            .single;
    expect(entry.subtitle(DateTime(2026, 6, 14)), '5º ano A · 9 anos');
    expect(entry.subtitle(DateTime(2026, 6, 15)), '5º ano A · 10 anos');
  });

  group('busca e filtros', () {
    final entries = buildStudentEntries([
      _student('1',
          name: 'João Conceição Lima',
          tutors: [('Mãe', 'Mônica Lima')],
          phone: '(94) 99123-4567'),
      _student('2', name: 'Pedro Alves', health: {'hasAllergy': true}),
    ], [
      _enrollment('1', date: null),
    ]);
    List<String> find(String query, [StudentFilters? filters]) =>
        ids(filterStudents(entries,
            query: query,
            filters: filters ?? const StudentFilters(),
            today: today));

    test('acha por nome, responsável, telefone e matrícula, sem acento', () {
      expect(find('joao conceicao'), ['1']);
      expect(find('  JOÃO  lima '), ['1']);
      expect(find('monica'), ['1']);
      expect(find('(94) 99123'), ['1']);
      expect(find('991234567'), ['1']);
      expect(find('20260002'), ['2']);
      expect(find('ninguém'), isEmpty);
    });

    test('filtros', () {
      expect(find('', const StudentFilters(enrolled: true)), ['1']);
      expect(find('', const StudentFilters(enrolled: false)), ['2']);
      expect(find('', const StudentFilters(classId: '5º ano A')), ['1']);
      expect(find('', const StudentFilters(healthAlert: true)), ['2']);
      expect(find('', const StudentFilters(minAge: 11)), isEmpty);
      expect(
          find('', const StudentFilters(minAge: 10, maxAge: 10)), hasLength(2));
      expect(const StudentFilters(minAge: 3, maxAge: 5).ageLabel, '3 a 5 anos');
      expect(
          const StudentFilters(enrolled: true, order: StudentOrder.name)
              .activeCount,
          2);
    });
  });
}

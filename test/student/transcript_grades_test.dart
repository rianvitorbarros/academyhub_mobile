import 'package:academyhub_mobile/model/academic_record_model.dart';
import 'package:academyhub_mobile/model/grade_model.dart';
import 'package:academyhub_mobile/model/model_alunos.dart';
import 'package:academyhub_mobile/model/school_model.dart';
import 'package:academyhub_mobile/services/pdf_generator_service.dart';
import 'package:academyhub_mobile/widgets/transcript_pdf_generator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'pdf_text.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('pt_BR'));

  final student = Student.fromJson({
    '_id': 'a',
    'fullName': 'Aluna Exemplo',
    'birthDate': '2010-04-10',
  });
  final school = SchoolModel(id: '', name: 'Escola', legalName: 'Escola');

  AcademicRecord record(String level, int year, double grade) => AcademicRecord(
        id: '$level-$year',
        gradeLevel: level,
        schoolYear: year,
        schoolName: 'Escola $year',
        city: 'Parauapebas',
        state: 'PA',
        grades: [
          Grade(
            subjectName: 'Matemática',
            gradeValue: '$grade',
            finalGrade: grade,
          ),
        ],
        finalResult: 'Aprovado',
      );

  Future<String> transcript(
    List<AcademicRecord> history, [
    TranscriptPageOrientation orientation = TranscriptPageOrientation.portrait,
  ]) async =>
      pdfText(await PdfGeneratorService().generateSchoolTranscript(
          student, history, school,
          pageOrientation: orientation));

  // Antes, do 6º ano em diante a tabela saía sem nenhuma nota.
  final levels = [
    for (var i = 1; i <= 9; i++) '$iº Ano',
    for (var i = 1; i <= 3; i++) '$iª Série do Ensino Médio',
  ];
  for (final (index, level) in levels.indexed) {
    test('$level sai com disciplina, nota, ano e escola', () async {
      final text = await transcript([record(level, 2014 + index, 6.3)]);
      expect(text, contains('Matemática'));
      expect(text, contains('6.3'));
      expect(text, contains('${2014 + index}'));
      expect(text, contains('Escola ${2014 + index}'));
    });
  }

  test('do 1º ao 9º ano num histórico só, nenhuma nota se perde', () async {
    final text = await transcript([
      for (var i = 1; i <= 9; i++) record('$iº Ano', 2015 + i, 5 + i / 10),
    ], TranscriptPageOrientation.landscape);
    for (var i = 1; i <= 9; i++) {
      expect(text, contains('5.$i'), reason: '$iº ano');
    }
  });
}

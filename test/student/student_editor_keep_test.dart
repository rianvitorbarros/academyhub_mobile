import 'package:academyhub_mobile/services/student_editor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const current = {
    'cpf': '12345678901',
    'phoneNumber': '94999990000',
    'birthDate': '1988-05-02T00:00:00.000Z',
    'fullName': 'Maria',
  };

  test('só a escrita mudou: volta o texto que já estava gravado', () {
    final saved = StudentEditor.keepUnchanged(current, {
      'cpf': '123.456.789-01',
      'phoneNumber': '(94) 99999-0000',
      'birthDate': '1988-05-02T12:00:00.000Z',
      'fullName': 'Maria Clara',
    });
    expect(saved, {...current, 'fullName': 'Maria Clara'});
  });

  test('o que foi mudado ou apagado de verdade é gravado', () {
    final edits = {
      'cpf': '',
      'phoneNumber': '(94) 98888-0000',
      'birthDate': '1988-05-03T12:00:00.000Z',
    };
    expect(StudentEditor.keepUnchanged(current, edits), edits);
    expect(StudentEditor.keepUnchanged(const {}, edits), edits);
  });
}

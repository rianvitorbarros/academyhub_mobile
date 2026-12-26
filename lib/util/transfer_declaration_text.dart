import 'package:academyhub_mobile/util/school_attendance_declaration_text.dart';

/// Situação acadêmica informada pelo gestor ao emitir a declaração de
/// transferência. A escola nem sempre já lançou todas as notas no sistema
/// (ex.: fim de ano), então quem emite confirma o cenário antes de gerar.
enum TransferAcademicSituation {
  /// Ano letivo em andamento: o estudante concluiu só parte das etapas.
  inProgress,

  /// Ano letivo concluído com aprovação: apto a seguir para a série seguinte.
  approved,

  /// Ano letivo concluído sem aprovação: deverá cursar a série novamente.
  retained,
}

extension TransferAcademicSituationLabel on TransferAcademicSituation {
  String get metadataValue => switch (this) {
        TransferAcademicSituation.inProgress => 'in_progress',
        TransferAcademicSituation.approved => 'approved',
        TransferAcademicSituation.retained => 'retained',
      };

  String get label => switch (this) {
        TransferAcademicSituation.inProgress => 'Cursando',
        TransferAcademicSituation.approved => 'Aprovado(a)',
        TransferAcademicSituation.retained => 'Reprovado(a) / Retido(a)',
      };

  bool get closesSchoolYear => this != TransferAcademicSituation.inProgress;
}

/// Configuração escolhida no diálogo antes de gerar a declaração.
class TransferDeclarationOptions {
  final TransferAcademicSituation situation;

  /// Quantidade de etapas (bimestres) concluídas, sempre a partir da 1ª.
  final int completedTerms;

  /// Total de etapas do ano letivo (4 bimestres, 3 trimestres...).
  final int totalTerms;

  const TransferDeclarationOptions({
    required this.situation,
    required this.completedTerms,
    this.totalTerms = 4,
  });

  int get effectiveCompletedTerms => situation.closesSchoolYear
      ? totalTerms
      : completedTerms.clamp(0, totalTerms).toInt();

  String get termNoun => termNounFor(totalTerms);

  Map<String, dynamic> toMetadata() => {
        'transferSituation': situation.metadataValue,
        'completedTerms': effectiveCompletedTerms,
        'totalTerms': totalTerms,
      };
}

String termNounFor(int totalTerms) => switch (totalTerms) {
      2 => 'semestre',
      3 => 'trimestre',
      _ => 'bimestre',
    };

String _plural(String noun) => '${noun}s';

/// "1º bimestre", "1º e 2º bimestres", "1º, 2º e 3º bimestres".
String formatCompletedTermsList(int completed, String noun) {
  if (completed <= 0) return '';
  final ordinals = List.generate(completed, (i) => '${i + 1}º');
  if (ordinals.length == 1) return '${ordinals.first} $noun';
  final head = ordinals.sublist(0, ordinals.length - 1).join(', ');
  return '$head e ${ordinals.last} ${_plural(noun)}';
}

/// Rótulo curto da situação, flexionado pelo gênero do estudante.
String transferSituationLabel(
  TransferAcademicSituation situation,
  StudentGenderGrammar grammar,
) {
  final feminine = grammar.type != StudentGenderGrammarType.masculine;
  return switch (situation) {
    TransferAcademicSituation.inProgress => 'Cursando',
    TransferAcademicSituation.approved => feminine ? 'Aprovada' : 'Aprovado',
    TransferAcademicSituation.retained => feminine ? 'Retida' : 'Retido',
  };
}

/// Resumo das etapas para o quadro de situação do documento.
String transferProgressSummary(TransferDeclarationOptions options) {
  final noun = options.termNoun;
  final done = options.effectiveCompletedTerms;
  final total = options.totalTerms;
  if (done >= total)
    return 'Todos os ${_plural(noun)} concluídos ($total de $total)';
  if (done == 0) return '1º $noun em andamento';
  return '${formatCompletedTermsList(done, noun)} concluído${done == 1 ? '' : 's'}'
      ' ($done de $total)';
}

/// Parágrafos do corpo da Declaração para Fins de Transferência.
List<String> buildTransferDeclarationText({
  required StudentGenderGrammar grammar,
  required String studentName,
  required String enrollmentCode,
  required String birthDate,
  required String gradeLabel,
  required String classLabel,
  required String academicYear,
  required TransferDeclarationOptions options,
}) {
  final masculine = grammar.type == StudentGenderGrammarType.masculine;
  final neutral = grammar.type == StudentGenderGrammarType.neutral;
  String g(String m, String f) => masculine ? m : f;

  final hasBirthDate =
      birthDate.trim().isNotEmpty && birthDate.trim() != 'Não informado';
  final birth = hasBirthDate
      ? (neutral
          ? ', com nascimento em $birthDate'
          : ', ${g('nascido', 'nascida')} em $birthDate')
      : '';
  final identity =
      '${grammar.fullNoun} $studentName$birth, matrícula $enrollmentCode';

  final noun = options.termNoun;
  final done = options.effectiveCompletedTerms;
  final total = options.totalTerms;

  switch (options.situation) {
    case TransferAcademicSituation.inProgress:
      final String progress;
      if (done <= 0) {
        progress = 'encontrando-se em curso o 1º $noun';
      } else if (done >= total) {
        progress = 'tendo concluído todos os ${_plural(noun)} do ano letivo, '
            'com resultado final ainda em apuração';
      } else {
        progress = 'tendo concluído o${done == 1 ? '' : 's'} '
            '${formatCompletedTermsList(done, noun)}'
            '${done < total ? ' e encontrando-se em curso o ${done + 1}º $noun' : ''}';
      }
      return [
        'Declaramos, para os devidos fins, que $identity, encontra-se '
            'regularmente ${grammar.matriculated} nesta instituição de ensino '
            'na turma $classLabel, no ano letivo de $academicYear, $progress.',
        'Declaramos ainda que ${grammar.pronounSubject} está em situação '
            'regular para transferência, sendo as notas e a frequência das '
            'etapas concluídas registradas na documentação escolar a ser '
            'expedida por esta instituição.',
      ];
    case TransferAcademicSituation.approved:
      final approved = neutral
          ? 'obtendo aprovação'
          : 'sendo ${g('considerado APROVADO', 'considerada APROVADA')}';
      final able = neutral ? 'com habilitação' : g('habilitado', 'habilitada');
      return [
        'Declaramos, para os devidos fins, que $identity, cursou o '
            '$gradeLabel nesta instituição de ensino, na turma $classLabel, '
            'no ano letivo de $academicYear, tendo concluído todos os '
            '${_plural(noun)} letivos e $approved.',
        'Declaramos ainda que ${grammar.pronounSubject} encontra-se '
            'devidamente $able para prosseguir seus estudos na série/ano '
            'subsequente, estando apt${neutral ? 'a' : g('o', 'a')} a ser '
            '${neutral ? 'recebida' : g('recebido', 'recebida')} pela '
            'instituição de destino.',
      ];
    case TransferAcademicSituation.retained:
      final retained = neutral
          ? 'não obtendo aprovação'
          : 'ficando ${g('RETIDO', 'RETIDA')}';
      return [
        'Declaramos, para os devidos fins, que $identity, cursou o '
            '$gradeLabel nesta instituição de ensino, na turma $classLabel, '
            'no ano letivo de $academicYear, tendo concluído todos os '
            '${_plural(noun)} letivos e $retained na referida série/ano.',
        'Declaramos ainda que ${grammar.pronounSubject} deverá cursar '
            'novamente o $gradeLabel na instituição de destino.',
      ];
  }
}

/// Texto de encerramento comum a todos os cenários.
const String transferDeclarationClosingText =
    'A presente declaração é emitida para fins de transferência escolar e tem '
    'validade até a expedição do Histórico Escolar.\n\n'
    'Por ser verdade, firmamos a presente declaração.';

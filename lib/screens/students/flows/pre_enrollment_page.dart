import 'package:academyhub_mobile/model/pre_enrollment_model.dart';
import 'package:academyhub_mobile/providers/auth_provider.dart';
import 'package:academyhub_mobile/services/pre_enrollment_service.dart';
import 'package:academyhub_mobile/util/br_format.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

enum _Step { choose, review, cancel }

/// Pré-matrícula do próximo ano: escolher a turma, conferir e confirmar.
/// Também troca a turma e cancela. Devolve a mensagem de sucesso.
class PreEnrollmentPage extends StatefulWidget {
  final String studentId;
  final PreEnrollmentService? service;
  const PreEnrollmentPage({super.key, required this.studentId, this.service});

  @override
  State<PreEnrollmentPage> createState() => _PreEnrollmentPageState();
}

class _PreEnrollmentPageState extends State<PreEnrollmentPage> {
  late final _service = widget.service ?? PreEnrollmentService();
  final _notes = TextEditingController();
  final _gradeReason = TextEditingController();
  final _cancelReason = TextEditingController();
  final _scroll = ScrollController();

  PreEnrollment? _data;
  _Step _step = _Step.choose;
  bool _busy = false;
  Object? _loadError;
  String? _error;
  String? _classId;
  String? _guardianId;

  /// Série fora da progressão; nula mostra a sugerida.
  String? _otherGrade;
  bool _pickingGrade = false;
  bool _reasonMissing = false;

  String get _token => context.read<AuthProvider>().token!;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _notes.dispose();
    _gradeReason.dispose();
    _cancelReason.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_loadError != null) setState(() => _loadError = null);
    try {
      final data = await _service.options(_token, widget.studentId);
      if (!mounted) return;
      final first = _data == null;
      setState(() {
        _data = data;
        if (first) {
          _notes.text = data.request?.notes ?? '';
          _guardianId = data.guardians.firstOrNull?.id;
          // A turma que os pais pediram já vem marcada, se ainda tem vaga.
          _classId = data.request?.targetClassId;
        }
        final chosen = _find(_classId);
        if (chosen == null || chosen.full || chosen.id == data.target?.id) {
          _classId = null;
        }
      });
    } catch (error) {
      if (mounted) setState(() => _loadError = error);
    }
  }

  PreEnrollmentClass? _find(String? id) =>
      _data?.classes.where((item) => item.id == id).firstOrNull;
  PreEnrollmentClass? get _chosen => _find(_classId);

  /// Outra série precisa de justificativa.
  bool get _needsReason => _chosen != null && !_chosen!.suggested;
  bool get _hasTargetInvoices =>
      _data!.paidTargetInvoices + _data!.openTargetInvoices > 0;

  void _goTo(_Step step) {
    FocusScope.of(context).unfocus();
    setState(() {
      _step = step;
      _error = null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _review() {
    if (_needsReason && _gradeReason.text.trim().isEmpty) {
      setState(() => _reasonMissing = true);
      return;
    }
    _goTo(_Step.review);
  }

  Future<void> _run(Future<String> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final message = await action();
      if (mounted) Navigator.of(context).pop(message);
    } on PreEnrollmentException catch (error) {
      if (!mounted) return;
      // A vaga ou a situação mudou: recarrega e volta para a escolha.
      if (error.isStale) await _load();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
        if (error.isStale && _step == _Step.review) _step = _Step.choose;
        if (_step == _Step.cancel && _data?.approved != true) {
          _step = _Step.choose;
        }
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
  }

  Future<void> _confirm() {
    final data = _data!;
    final chosen = _chosen!;
    return _run(() async {
      await _service.confirm(
        _token,
        widget.studentId,
        targetYear: data.targetYear,
        targetClassId: chosen.id,
        expectedClassId: data.target?.id,
        guardianId: data.request == null ? _guardianId : null,
        notes: _notes.text.trim(),
        gradeChangeReason: _needsReason ? _gradeReason.text.trim() : '',
      );
      return data.target == null
          ? 'Pré-matrícula ${data.targetYear} confirmada em ${chosen.name}.'
          : 'Turma de ${data.targetYear} alterada para ${chosen.name}.';
    });
  }

  Future<void> _cancel() async {
    final data = _data!;
    final confirmed = await confirmAction(context,
        title: 'Cancelar a pré-matrícula ${data.targetYear}?',
        message: '${data.target == null ? '' : 'A vaga será liberada. '}'
            'A matrícula de ${data.sourceYear} não muda e os pais não são '
            'avisados.',
        confirm: 'Cancelar pré-matrícula',
        destructive: true);
    if (!confirmed || !mounted) return;
    await _run(() async {
      await _service.cancel(
        _token,
        widget.studentId,
        targetYear: data.targetYear,
        reason: _cancelReason.text.trim(),
        acknowledgeInvoices: _hasTargetInvoices,
      );
      return 'Pré-matrícula ${data.targetYear} cancelada. A vaga foi liberada.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final year = data?.targetYear ?? 0;
    return PopScope(
      canPop: !_busy && _step == _Step.choose,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) _goTo(_Step.choose);
      },
      child: AppPage(
        title: switch ((data?.state, _step)) {
          (null, _) => 'Pré-matrícula',
          (_, _Step.cancel) => 'Cancelar pré-matrícula $year',
          (PreEnrollmentState.approved, _) => 'Alterar turma $year',
          (PreEnrollmentState.approvedWithoutClass, _) => 'Definir turma $year',
          _ => 'Pré-matrícula $year',
        },
        subtitle: data?.studentName,
        scroll: false,
        body: _loadError != null && data == null
            ? AppStateView.error(_loadError!, onRetry: _load)
            : ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                children: [
                  if (data == null)
                    const AppSkeletonList(height: 96)
                  else ...[
                    if (_error != null) ...[
                      AppNotice(_error!, tone: AppTone.red),
                      const SizedBox(height: 14),
                    ],
                    ...switch (_step) {
                      _Step.choose => _chooseBody(data),
                      _Step.review => _reviewBody(data),
                      _Step.cancel => _cancelBody(data),
                    },
                  ],
                ],
              ),
        bottom: data == null ? null : _footer(data),
      ),
    );
  }

  Widget _footer(PreEnrollment data) => switch (_step) {
        _Step.choose => AppButton('Continuar',
            expand: true, onPressed: _chosen == null ? null : _review),
        _Step.review => AppButton(
            data.target == null
                ? 'Confirmar pré-matrícula'
                : 'Confirmar troca de turma',
            expand: true,
            loading: _busy,
            onPressed: _confirm),
        _Step.cancel => AppButton(
            _hasTargetInvoices
                ? 'Cancelar mesmo assim'
                : 'Cancelar pré-matrícula',
            kind: AppButtonKind.danger,
            expand: true,
            loading: _busy,
            onPressed: _cancel),
      };

  // -------------------------------------------------------------- escolher
  List<Widget> _chooseBody(PreEnrollment data) {
    final c = AppColors.of(context);
    final request = data.request;
    final suggested = data.classes.where((item) => item.suggested).toList();
    final shown = _otherGrade != null
        ? data.classes.where((item) => item.grade == _otherGrade).toList()
        : _pickingGrade
            ? const <PreEnrollmentClass>[]
            : suggested;
    final otherGrades = {
      for (final item in data.classes)
        if (!item.suggested) item.grade,
    }.toList()
      ..sort();
    final canPick = data.canChooseOtherGrade && otherGrades.isNotEmpty;
    return [
      _progression(data),
      const SizedBox(height: 14),
      if (request != null &&
          !request.madeBySchool &&
          data.state == PreEnrollmentState.pending) ...[
        AppNotice('Pedido enviado por ${request.guardianName}',
            tone: AppTone.neutral,
            text: '${[
              gradeLabel(request.targetGrade),
              request.targetShift,
            ].where((part) => part.isNotEmpty).join(' · ')}. Ao confirmar, '
                'ele é aprovado.'),
        const SizedBox(height: 14),
      ],
      AppSectionTitle(_pickingGrade
          ? 'Outra série em ${data.targetYear}'
          : 'Turmas de ${data.targetYear}'),
      if (_pickingGrade) ...[
        AppChoice<String>(
          options: [
            for (final grade in otherGrades) (grade, gradeLabel(grade))
          ],
          value: _otherGrade,
          onChanged: (grade) => setState(() {
            _otherGrade = grade;
            _classId = null;
          }),
        ),
        const SizedBox(height: 12),
      ] else if (suggested.isEmpty)
        AppNotice('Nenhuma turma para escolher',
            tone: AppTone.neutral, text: _emptyText(data))
      else if (suggested.every((item) => item.full)) ...[
        const AppNotice('Todas as turmas desta série estão lotadas'),
        const SizedBox(height: 12),
      ],
      if (shown.isNotEmpty)
        AppRows([for (final item in shown) _classRow(data, item)]),
      if (canPick) ...[
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton(
              _pickingGrade
                  ? 'Voltar à série sugerida'
                  : 'Escolher outra série',
              kind: AppButtonKind.text,
              compact: true,
              onPressed: () => setState(() {
                    _pickingGrade = !_pickingGrade;
                    _otherGrade = null;
                    _classId = null;
                    _reasonMissing = false;
                  })),
        ),
      ],
      if (!_pickingGrade && data.waitingForClass > 0)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
              data.waitingForClass == 1
                  ? 'Outra rematrícula aprovada nesta série ainda está sem turma.'
                  : 'Outras ${data.waitingForClass} rematrículas aprovadas nesta série ainda estão sem turma.',
              style: appText(13, c.textSoft)),
        ),
      const SizedBox(height: 16),
      if (_pickingGrade && _otherGrade != null) ...[
        AppField('Justificativa',
            required: true,
            controller: _gradeReason,
            hint: 'Ex.: reclassificação aprovada',
            lines: 2, onChanged: (_) {
          if (_reasonMissing) setState(() => _reasonMissing = false);
        }),
        if (_reasonMissing)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: const AppNotice(
                'Informe por que o aluno vai para outra série',
                tone: AppTone.red),
          ),
      ],
      if (shown.isNotEmpty && data.request == null && data.guardians.length > 1)
        AppLabeled(
          'Responsável pela pré-matrícula',
          child: AppChoice<String>(
            options: [
              for (final guardian in data.guardians)
                (guardian.id, '${guardian.name} (${guardian.relationship})'),
            ],
            value: _guardianId,
            onChanged: (id) => setState(() => _guardianId = id),
          ),
        ),
      // Na troca, a observação só é salva junto com uma turma nova.
      if (_chosen != null || (shown.isNotEmpty && data.target == null))
        AppField('Observação (opcional)',
            controller: _notes, hint: 'Visível só para a escola', lines: 2),
      if (data.approved)
        AppButton('Cancelar pré-matrícula',
            kind: AppButtonKind.dangerOutlined,
            onPressed: () => _goTo(_Step.cancel)),
    ];
  }

  Widget _classRow(PreEnrollment data, PreEnrollmentClass item) {
    final current = item.id == data.target?.id;
    final available = item.available ?? 0;
    final seats = item.capacity == null
        ? 'Sem limite de vagas'
        : item.full
            ? 'Lotada'
            : available == 1
                ? '1 vaga livre'
                : '$available vagas livres';
    return AppRadioRow(
      title: item.name,
      subtitle: [
        item.sameShift ? '${item.shift} (mesmo turno)' : item.shift,
        item.pending == 0 ? seats : '$seats, ${item.pending} em análise',
        _fee(item),
      ].where((part) => part.isNotEmpty).join(' · '),
      selected: item.id == _classId,
      trailing:
          current ? const AppPill('Vaga reservada', tone: AppTone.green) : null,
      onTap: item.full || current
          ? null
          : () => setState(() => _classId = item.id),
    );
  }

  String _emptyText(PreEnrollment data) {
    final current = gradeLabel(data.current?.grade ?? '');
    return switch (data.progression) {
      ProgressionKind.terminal =>
        '$current é a última série oferecida pela escola. Não há próxima série para ${data.targetYear}.',
      ProgressionKind.notConfigured =>
        'A série seguinte ao $current ainda não foi definida. Ajuste no computador, em Configurações > Configurar rematrícula.',
      _ =>
        'Nenhuma turma de ${gradeLabel(data.suggestedGrade)} foi cadastrada para ${data.targetYear}. Crie no computador, em Participantes > Ocupação ${data.targetYear}.',
    };
  }

  /// "8º ano A (2026) → 9º ano (2027)".
  Widget _progression(PreEnrollment data) {
    final c = AppColors.of(context);
    final hasNext = data.suggestedGrade.isNotEmpty;
    Widget side(String label, String value, Color color) => Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: appText(13, c.textSoft)),
            Text(value, style: appTitle(22, color)),
          ]),
        );
    final overdue = data.overdueInvoices;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          side(
              [data.sourceYear, data.current?.shift ?? '']
                  .where((part) => '$part'.isNotEmpty)
                  .join(' · '),
              data.current?.name ?? '',
              c.text),
          Icon(PhosphorIcons.arrow_right, size: 20, color: c.textSoft),
          const SizedBox(width: 14),
          side(
              '${data.targetYear}',
              hasNext ? gradeLabel(data.suggestedGrade) : 'Sem próxima série',
              hasNext ? c.green : c.textSoft),
        ]),
        if (data.progression == ProgressionKind.repeat ||
            (hasNext && !data.resultClosed)) ...[
          const SizedBox(height: 10),
          AppPill(
              data.progression == ProgressionKind.repeat
                  ? 'Reprovado em ${data.sourceYear}: repete a série'
                  : 'Sujeita ao resultado final',
              tone: AppTone.amber),
        ],
        if (overdue > 0) ...[
          const SizedBox(height: 8),
          Text(
              overdue == 1
                  ? '1 mensalidade vencida. Não impede a pré-matrícula.'
                  : '$overdue mensalidades vencidas. Não impedem a pré-matrícula.',
              style: appText(13, c.textSoft)),
        ],
      ]),
    );
  }

  String _fee(PreEnrollmentClass item) => item.feePublished
      ? '${formatCents(item.monthlyFeeCents)} por mês'
      : item.monthlyFeeCents > 0
          ? '${formatCents(item.monthlyFeeCents)} (não publicado)'
          : 'Valor ainda não definido';

  // -------------------------------------------------------------- conferir
  List<Widget> _reviewBody(PreEnrollment data) {
    final chosen = _chosen!;
    final target = data.target;
    final guardian = data.request?.guardianName ??
        data.guardians
            .where((item) => item.id == _guardianId)
            .firstOrNull
            ?.name ??
        'Sem responsável cadastrado';
    return [
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Confira antes de confirmar',
              style: appTitle(19, AppColors.of(context).text)),
          const SizedBox(height: 6),
          for (final (label, value) in [
            ('Aluno', data.studentName),
            (
              'Turma atual (${data.sourceYear})',
              '${data.current?.name ?? ''} · ${data.current?.shift ?? ''}'
            ),
            if (target != null)
              (
                'Turma de ${data.targetYear} hoje',
                '${target.name} · ${target.shift}'
              ),
            (
              target == null
                  ? 'Turma de ${data.targetYear}'
                  : 'Nova turma de ${data.targetYear}',
              '${chosen.name} · ${chosen.shift}'
            ),
            ('Mensalidade de ${data.targetYear}', _fee(chosen)),
            ('Responsável', guardian),
            if (_needsReason) ('Justificativa', _gradeReason.text.trim()),
            if (_notes.text.trim().isNotEmpty)
              ('Observação', _notes.text.trim()),
          ])
            AppFact(label, value),
        ]),
      ),
      const SizedBox(height: 14),
      AppNotice('A matrícula de ${data.sourceYear} não muda',
          tone: AppTone.neutral,
          text: 'Nenhuma cobrança ou mensagem será enviada.'),
    ];
  }

  // -------------------------------------------------------------- cancelar
  List<Widget> _cancelBody(PreEnrollment data) {
    final paid = data.paidTargetInvoices;
    final open = data.openTargetInvoices;
    final target = data.target;
    return [
      if (_hasTargetInvoices) ...[
        AppNotice(
            paid > 0
                ? 'Já existe pagamento de ${data.targetYear}'
                : 'Já existe cobrança de ${data.targetYear}',
            text: '${[
              if (paid > 0)
                paid == 1 ? '1 mensalidade paga' : '$paid mensalidades pagas',
              if (open > 0) open == 1 ? '1 em aberto' : '$open em aberto',
            ].join(' e ')}. O cancelamento não mexe em pagamentos nem '
                'cobranças: resolva depois no Financeiro.'),
        const SizedBox(height: 14),
      ],
      AppCard(
        child: Column(children: [
          AppFact('Aluno', data.studentName),
          AppFact(
              'Turma de ${data.targetYear}',
              target == null
                  ? 'A definir'
                  : '${target.name} · ${target.shift}'),
        ]),
      ),
      const SizedBox(height: 16),
      AppField('Motivo (opcional)',
          controller: _cancelReason, hint: 'Ex.: mudança de cidade', lines: 2),
    ];
  }
}

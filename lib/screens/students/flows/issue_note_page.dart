import 'dart:async';

import 'package:academyhub_mobile/model/fiscal_document_model.dart';
import 'package:academyhub_mobile/screens/students/flows/guardian_form_page.dart';
import 'package:academyhub_mobile/screens/students/flows/manual_month_page.dart';
import 'package:academyhub_mobile/screens/students/flows/pdf_page.dart';
import 'package:academyhub_mobile/screens/students/flows/quick_fix_sheet.dart';
import 'package:academyhub_mobile/screens/students/flows/received_payment.dart';
import 'package:academyhub_mobile/screens/students/student_file.dart';
import 'package:academyhub_mobile/services/student_fiscal_service.dart';
import 'package:academyhub_mobile/util/billing_competence.dart';
import 'package:academyhub_mobile/util/br_format.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';

/// "2026-08" para "Agosto de 2026".
String competenceName(String competence) {
  final parts = competence.split('-');
  final year = int.tryParse(parts.first);
  final month = parts.length == 2 ? int.tryParse(parts[1]) : null;
  if (year == null || month == null || month < 1 || month > 12) {
    return competence;
  }
  return BillingCompetence(year, month).longLabel.replaceFirst('/', ' de ');
}

/// Emissão de nota das mensalidades escolhidas. Devolve as notas criadas.
class IssueNotePage extends StatefulWidget {
  final StudentFile file;
  final List<String> invoiceIds;
  final StudentFiscalService? service;
  const IssueNotePage(
      {super.key, required this.file, required this.invoiceIds, this.service});

  @override
  State<IssueNotePage> createState() => _IssueNotePageState();
}

/// O que se sabe do pedido de emissão.
enum _Send {
  idle,
  sending,

  /// A resposta não chegou: a nota pode ter saído. Só dá para consultar.
  unknown,
  checking,
}

class _IssueNotePageState extends State<IssueNotePage> {
  /// Tempo de espera da resposta. Passou disso, a situação é consultada antes
  /// de qualquer nova tentativa.
  static const _patience = Duration(seconds: 75);

  late final _service = widget.service ?? widget.file.fiscalService;
  final _requesterName = TextEditingController();
  final _note = TextEditingController();
  final _scroll = ScrollController();

  FiscalPreview? _preview;
  Object? _loadError;
  bool _loading = true;
  int _loadRun = 0;

  /// Tomadores cujo painel de correção já abriu sozinho nesta tela.
  final Set<String> _offered = {};
  Timer? _reloadTimer;

  late final Set<String> _included = {...widget.invoiceIds};

  /// Todas as mensalidades pedidas, inclusive as desmarcadas nesta tela.
  final Map<String, FiscalDraftInvoice> _known = {};
  String _grouping = 'per_invoice';
  String? _takerId;
  String _requester = 'taker';
  String _channel = 'whatsapp';
  final Set<String> _delivery = {};
  bool _deliveryTouched = false;

  final Map<String, FiscalExternalPayment> _external = {};
  final Map<String, TextEditingController> _externalAmounts = {};
  final List<FiscalManualItem> _manual = [];
  bool _externalConfirmed = false;

  _Send _send = _Send.idle;
  FiscalApiException? _sendError;
  bool _pdfBusy = false;

  /// Notas que já existiam, para reconhecer as que nasceram neste pedido.
  Set<String> _before = const {};

  List<String> get _ids => widget.invoiceIds.where(_included.contains).toList();
  int get _count => _ids.length + _manual.length;
  bool get _declares =>
      _manual.isNotEmpty || _ids.any((id) => _external.containsKey(id));
  bool get _locked => _send != _Send.idle;
  String get _effectiveGrouping => _count > 1 ? _grouping : 'per_invoice';
  List<FiscalExternalPayment> get _externalPayments => [
        for (final id in _ids)
          if (_external[id] != null) _external[id]!
      ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reloadTimer?.cancel();
    _requesterName.dispose();
    _note.dispose();
    _scroll.dispose();
    for (final field in _externalAmounts.values) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final run = ++_loadRun;
    setState(() {
      _loading = true;
      _loadError = null;
      _sendError = null;
    });
    try {
      final preview = await _service.preview(
        token: widget.file.token,
        studentId: widget.file.studentId,
        invoiceIds: _ids,
        grouping: _effectiveGrouping,
        takerTutorId: _takerId,
        externalPayments: _externalPayments,
        manualItems: _manual,
      );
      if (!mounted || run != _loadRun) return;
      setState(() {
        _preview = preview;
        _loading = false;
        _takerId ??= preview.taker?.tutorId;
        for (final draft in preview.documents) {
          for (final invoice in draft.invoices) {
            if (widget.invoiceIds.contains(invoice.id)) {
              _known[invoice.id] = invoice;
            }
          }
        }
        _syncDelivery(preview.taker);
      });
      final taker = preview.taker;
      if (taker != null &&
          preview.takerIssues.isNotEmpty &&
          ModalRoute.of(context)?.isCurrent == true &&
          _offered.add(taker.tutorId ?? taker.type)) {
        unawaited(_fixTaker(preview));
      }
    } catch (error) {
      if (!mounted || run != _loadRun) return;
      setState(() {
        _loading = false;
        _loadError = error;
      });
    }
  }

  /// Sugere os canais que o responsável tem cadastrados.
  void _syncDelivery(FiscalTaker? taker) {
    final available = {
      if (taker?.phone != null) 'whatsapp',
      if (taker?.email != null) 'email',
    };
    if (!_deliveryTouched) {
      _delivery
        ..clear()
        ..addAll(available);
    }
    _delivery.removeWhere(
        (channel) => channel != 'download' && !available.contains(channel));
    if (_delivery.isEmpty) _delivery.add('download');
  }

  void _toggleDelivery(String channel) => setState(() {
        _deliveryTouched = true;
        if (channel == 'download') {
          _delivery
            ..clear()
            ..add('download');
          return;
        }
        _delivery.remove('download');
        _delivery.contains(channel)
            ? _delivery.remove(channel)
            : _delivery.add(channel);
        if (_delivery.isEmpty) _delivery.add('download');
      });

  void _edit(VoidCallback change, {bool wait = false}) {
    setState(change);
    _reloadTimer?.cancel();
    if (wait) {
      _reloadTimer = Timer(const Duration(milliseconds: 650), () {
        if (mounted) _load();
      });
    } else {
      _load();
    }
  }

  // ------------------------------------------------------------- quem pediu

  static String _typeOf(FiscalTaker? taker) {
    final relation = (taker?.relationship ?? '').trim().toLowerCase();
    if (taker?.type == 'student') return 'student';
    if (relation.startsWith('mãe') || relation.startsWith('mae')) {
      return 'mother';
    }
    if (relation.startsWith('pai')) return 'father';
    return 'guardian';
  }

  List<(String, String)> _requesters(FiscalTaker? taker) {
    final type = _typeOf(taker);
    final first = (taker?.name ?? '').trim().split(' ').first;
    final relation = taker?.type == 'student'
        ? 'aluno'
        : (taker?.relationship ?? 'responsável').toLowerCase();
    String named(String relationship, String fallback) {
      final link = widget.file.student.tutors
          .where((item) => item.relationship == relationship)
          .firstOrNull;
      return link == null
          ? fallback
          : '${link.tutorInfo.fullName.split(' ').first} '
              '(${relationship.toLowerCase()})';
    }

    return [
      if (first.isNotEmpty) ('taker', '$first ($relation)'),
      if (type != 'mother') ('mother', named('Mãe', 'Mãe')),
      if (type != 'father') ('father', named('Pai', 'Pai')),
      ('other', 'Outro'),
    ];
  }

  // ----------------------------------------------------------------- envio

  Future<void> _submit() async {
    final preview = _preview;
    if (preview == null || !preview.canIssue || _locked || _loading) return;
    if (_requester == 'other' && _requesterName.text.trim().isEmpty) {
      showAppMessage(context, 'Escreva o nome de quem pediu a nota.',
          error: true);
      return;
    }
    if (_declares && !_externalConfirmed) {
      showAppMessage(
          context, 'Confirme que a escola recebeu os valores por fora.',
          error: true);
      return;
    }
    // Daqui em diante o botão está travado: um segundo toque não emite de novo.
    setState(() {
      _send = _Send.sending;
      _sendError = null;
    });
    final taker = preview.taker;
    try {
      _before = {
        for (final note in await _service.listByStudent(
            token: widget.file.token, studentId: widget.file.studentId))
          note.id,
      };
    } catch (error) {
      if (!mounted) return;
      setState(() => _send = _Send.idle);
      showAppMessage(context,
          'Sem resposta do servidor. Nada foi emitido. Confira a internet e tente de novo.',
          error: true);
      return;
    }
    try {
      final result = await _service
          .issue(
            token: widget.file.token,
            studentId: widget.file.studentId,
            invoiceIds: _ids,
            grouping: _effectiveGrouping,
            takerTutorId: _takerId,
            externalPayments: _externalPayments,
            manualItems: _manual,
            requesterType: _requester == 'taker' ? _typeOf(taker) : _requester,
            requesterName: switch (_requester) {
              'taker' => taker?.name,
              'other' => _requesterName.text,
              _ => null,
            },
            channel: _channel,
            note: _note.text,
            deliveryChannels:
                _delivery.where((item) => item != 'download').toList(),
          )
          .timeout(_patience);
      if (mounted) Navigator.of(context).pop(result);
    } catch (error) {
      if (!mounted) return;
      final answered = error is FiscalApiException &&
          error.statusCode >= 400 &&
          error.statusCode < 500;
      if (answered) {
        setState(() {
          _send = _Send.idle;
          _sendError = error;
        });
        _showEnd();
      } else {
        // Sem resposta, ou erro no servidor: a nota pode ter sido emitida.
        setState(() => _send = _Send.unknown);
        _showEnd();
        await _check(automatic: true);
      }
    }
  }

  /// Procura as notas deste pedido. Só libera nova tentativa quando a consulta
  /// respondeu e nenhuma nota apareceu.
  Future<void> _check({bool automatic = false}) async {
    setState(() => _send = _Send.checking);
    if (automatic) await Future<void>.delayed(const Duration(seconds: 3));
    try {
      final notes = await _service.listByStudent(
          token: widget.file.token, studentId: widget.file.studentId);
      if (!mounted) return;
      final created = [
        for (final note in notes)
          if (!_before.contains(note.id)) note,
      ];
      if (created.isNotEmpty) {
        Navigator.of(context)
            .pop(FiscalIssueResult(documents: created, conflicts: const []));
        return;
      }
      if (automatic) {
        // Pode ainda estar chegando: quem decide consultar de novo é a pessoa.
        setState(() => _send = _Send.unknown);
        return;
      }
      setState(() {
        _send = _Send.idle;
        _sendError = const FiscalApiException(
            'A consulta não encontrou nenhuma nota deste pedido. Você já pode '
            'tentar de novo.');
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _send = _Send.unknown);
      if (!automatic) {
        showAppMessage(context,
            'Ainda sem resposta. Confira a internet e consulte de novo.',
            error: true);
      }
    }
  }

  void _showEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut);
        }
      });

  Future<void> _openPdf() async {
    final preview = _preview;
    if (preview == null || preview.documents.isEmpty || _pdfBusy) return;
    var index = 0;
    if (preview.documents.length > 1) {
      final picked =
          await pickOption<int>(context, title: 'Ver qual nota?', options: [
        for (final (i, draft) in preview.documents.indexed)
          AppOption(i, competenceName(draft.competence),
              formatCents(draft.amountCents)),
      ]);
      if (picked == null || !mounted) return;
      index = picked;
    }
    setState(() => _pdfBusy = true);
    try {
      final bytes = await _service.previewPdf(
        token: widget.file.token,
        studentId: widget.file.studentId,
        invoiceIds: _ids,
        grouping: _effectiveGrouping,
        takerTutorId: _takerId,
        externalPayments: _externalPayments,
        manualItems: _manual,
        documentIndex: index,
      );
      if (!mounted) return;
      await openAppPage<void>(
          context,
          PdfPage(
            bytes: bytes,
            fileName: 'previa-nota-${preview.documents[index].competence}.pdf',
            title: 'Prévia da nota',
            subtitle: competenceName(preview.documents[index].competence),
            notice: const AppNotice('Só para conferir',
                tone: AppTone.neutral, text: 'A prévia não tem valor fiscal.'),
          ));
    } catch (error) {
      if (mounted) showAppError(context, error);
    }
    if (mounted) setState(() => _pdfBusy = false);
  }

  Future<void> _addManual() async {
    final values = [for (final item in _known.values) item.amountCents];
    final item = await openAppPage<FiscalManualItem>(
        context,
        ManualMonthPage(
          suggestedCents: values.isEmpty ? null : values.last,
          taken: {for (final item in _manual) item.id},
        ));
    if (item == null) return;
    _edit(() {
      _manual.add(item);
      _externalConfirmed = false;
    });
  }

  /// Completa o cadastro de quem recebe a nota e confere de novo.
  Future<void> _fixTaker(FiscalPreview preview) async {
    final file = widget.file;
    final taker = preview.taker;
    final link = file.student.tutors
        .where((item) => item.tutorInfo.id == taker?.tutorId)
        .firstOrNull;
    final person = link != null || taker?.type == 'student';
    final saved = await (person
        ? openQuickFix(context, file, link: link)
        : openGuardianForm(context, file, forNote: true));
    if (saved && mounted) await _load();
  }

  // ------------------------------------------------------------------ tela

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    final first = widget.file.student.fullName.trim().split(' ').first;
    return PopScope(
      canPop: _send == _Send.idle || _send == _Send.unknown,
      child: AppPage(
        title: 'Emitir nota fiscal',
        subtitle: '$first · '
            '${_count == 1 ? '1 mensalidade' : '$_count mensalidades'}',
        scroll: false,
        body: preview == null
            ? _loadError == null
                ? const Padding(
                    padding: EdgeInsets.all(16),
                    child: AppSkeletonList(count: 4, height: 120))
                : AppStateView.error(_loadError!, onRetry: _load)
            : AbsorbPointer(
                absorbing: _locked && _send != _Send.unknown,
                child: SingleChildScrollView(
                  controller: _scroll,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _sections(preview),
                  ),
                ),
              ),
        bottom: preview == null ? null : _bottom(preview),
      ),
    );
  }

  Widget _bottom(FiscalPreview preview) {
    final c = AppColors.of(context);
    final notes = preview.documents.length;
    if (_send == _Send.unknown || _send == _Send.checking) {
      return AppButton('Consultar a situação',
          icon: PhosphorIcons.magnifying_glass,
          expand: true,
          loading: _send == _Send.checking,
          onPressed: _check);
    }
    final ready = preview.canIssue &&
        !_loading &&
        _loadError == null &&
        (!_declares || _externalConfirmed);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Total ${formatCents(preview.totalAmountCents)}',
            style: appText(15.5, c.text, weight: FontWeight.w700)),
        const SizedBox(height: 2),
        Text('Depois de emitida, só dá para cancelar no prazo da prefeitura.',
            style: appText(13, c.textSoft)),
        const SizedBox(height: 12),
        Row(children: [
          AppButton('Prévia',
              icon: PhosphorIcons.eye,
              kind: AppButtonKind.outlined,
              loading: _pdfBusy,
              onPressed: notes == 0 || _loading || _locked ? null : _openPdf),
          const SizedBox(width: 10),
          Expanded(
            child: AppButton(notes <= 1 ? 'Emitir nota' : 'Emitir $notes notas',
                expand: true,
                loading: _send == _Send.sending || _loading,
                onPressed: ready ? _submit : null),
          ),
        ]),
      ],
    );
  }

  List<Widget> _sections(FiscalPreview preview) {
    final c = AppColors.of(context);
    const gap = SizedBox(height: 12);
    final requesters = _requesters(preview.taker);
    return [
      if (preview.isTestEnvironment) ...[
        const AppNotice('Ambiente de testes',
            icon: PhosphorIcons.flask, text: 'As notas saem sem valor fiscal.'),
        gap,
      ],
      if (preview.schoolIssue != null) ...[
        AppNotice('A escola ainda não pode emitir',
            tone: AppTone.red, text: preview.schoolIssue!.message),
        gap,
      ],
      _takerCard(preview),
      gap,
      _itemsCard(preview),
      if (_checks(preview).isNotEmpty) ...[gap, ..._checks(preview)],
      gap,
      _card('Quem pediu', [
        AppChoice<String>(
          options: requesters,
          value: requesters.any((item) => item.$1 == _requester)
              ? _requester
              : null,
          onChanged: (value) => setState(() => _requester = value),
        ),
        if (_requester == 'other') ...[
          const SizedBox(height: 12),
          AppField('Nome de quem pediu',
              controller: _requesterName,
              required: true,
              hint: 'Avó, tia, padrasto…',
              capitalization: TextCapitalization.words),
        ],
        const SizedBox(height: 14),
        Text('Por onde pediu', style: appText(13.5, c.textSoft)),
        const SizedBox(height: 8),
        AppChoice<String>(
          options: const [
            ('whatsapp', 'WhatsApp'),
            ('counter', 'Balcão'),
            ('email', 'E-mail'),
            ('app', 'App'),
          ],
          value: _channel,
          onChanged: (value) => setState(() => _channel = value),
        ),
        const SizedBox(height: 14),
        AppField('Observação interna (opcional)',
            controller: _note,
            help: 'Fica no histórico da escola. Não sai na nota.',
            capitalization: TextCapitalization.sentences),
      ]),
      gap,
      _deliveryCard(preview.taker),
      if (_loadError != null) ...[
        gap,
        AppNotice('A conferência não foi atualizada',
            tone: AppTone.red,
            text: '$_loadError',
            action: AppButton('Tentar de novo',
                compact: true, kind: AppButtonKind.outlined, onPressed: _load)),
      ],
      if (_send == _Send.unknown || _send == _Send.checking) ...[
        gap,
        const AppNotice('A resposta não chegou',
            tone: AppTone.red,
            text: 'A nota pode ter sido emitida mesmo assim. Consulte a '
                'situação antes de tentar de novo, para não sair em dobro.'),
      ],
      if (_sendError != null) ...[
        gap,
        AppNotice('A nota não foi emitida',
            tone: AppTone.red,
            text: [_sendError!.message, ..._sendError!.blockingReasons]
                .join('\n')),
      ],
    ];
  }

  Widget _card(String title, List<Widget> children, {Widget? trailing}) {
    final c = AppColors.of(context);
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text(title,
                style: appText(16.5, c.text, weight: FontWeight.w700)),
          ),
          if (trailing != null) trailing,
        ]),
        const SizedBox(height: 12),
        ...children,
      ]),
    );
  }

  Widget _takerCard(FiscalPreview preview) {
    final c = AppColors.of(context);
    final taker = preview.taker;
    final complete = taker != null && preview.takerIssues.isEmpty;
    final place = taker == null
        ? ''
        : [taker.address.city, taker.address.state]
            .where((part) => part.isNotEmpty)
            .join('/');
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('Tomador', style: appText(13.5, c.textSoft))),
          AppPill(complete ? 'Dados completos' : 'Falta dado',
              tone: complete ? AppTone.green : AppTone.amber),
        ]),
        const SizedBox(height: 4),
        Text(
            taker == null || taker.name.isEmpty
                ? 'Sem responsável financeiro'
                : taker.name,
            style: appText(16.5, c.text, weight: FontWeight.w700)),
        if (taker != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
                [
                  taker.type == 'student' ? 'Aluno' : taker.relationship ?? '',
                  if (taker.maskedCpf != null) 'CPF ${taker.maskedCpf}',
                  place,
                ].where((part) => part.isNotEmpty).join(' · '),
                style: appText(14, c.textSoft)),
          ),
        for (final issue in preview.takerIssues)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(issue.message, style: appText(14, c.amber)),
          ),
        if (preview.takerIssues.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: AppButton(
                taker == null ? 'Vincular responsável' : 'Completar cadastro',
                icon: taker == null
                    ? PhosphorIcons.plus
                    : PhosphorIcons.pencil_simple,
                compact: true,
                kind: AppButtonKind.outlined,
                onPressed: () => _fixTaker(preview)),
          ),
        if (preview.takerOptions.length > 1)
          AppButton('Trocar tomador', compact: true, kind: AppButtonKind.text,
              onPressed: () async {
            final id = await pickOption<String>(context,
                title: 'Nota no nome de quem?',
                selected: _takerId,
                options: [
                  for (final option in preview.takerOptions)
                    AppOption(
                        option.tutorId,
                        option.name,
                        [
                          option.relationship ?? '',
                          if (option.isFinancial) 'responsável financeiro',
                        ].where((part) => part.isNotEmpty).join(' · ')),
                ]);
            if (id == null || id == _takerId) return;
            _edit(() {
              _takerId = id;
              _requester = 'taker';
              _deliveryTouched = false;
            });
          }),
      ]),
    );
  }

  Widget _itemsCard(FiscalPreview preview) {
    final c = AppColors.of(context);
    return _card('Como emitir', [
      if (_count > 1) ...[
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, (value, title, text)) in [
                ('per_invoice', '$_count notas', 'Uma por mês'),
                ('per_request', '1 nota só', 'Com os $_count meses'),
              ].indexed) ...[
                if (index > 0) const SizedBox(width: 10),
                Expanded(
                  child: _GroupingOption(
                      title: title,
                      text: text,
                      selected: _grouping == value,
                      onTap: () => _edit(() => _grouping = value)),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
      for (final id in widget.invoiceIds)
        if (_known[id] != null) _invoiceRow(_known[id]!),
      for (final item in _manual)
        _line(
          '${FiscalManualItem.categories[item.category] ?? 'Mensalidade'} de '
              '${competenceName(item.competence)}',
          'Antes do sistema · ${FiscalExternalPayment.methods[item.method]} em '
              '${formatDay(item.paidAt)}',
          item.amountCents,
          trailing: AppIconButton(PhosphorIcons.x,
              label: 'Tirar da nota',
              onPressed: () => _edit(() => _manual.remove(item))),
        ),
      if (widget.file.can.manageFinance)
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton('Incluir mês pago antes do sistema',
              compact: true,
              icon: PhosphorIcons.plus,
              kind: AppButtonKind.text,
              onPressed: _addManual),
        ),
      if (_declares) ...[
        Divider(height: 20, thickness: 1, color: c.divider),
        AppSwitch('A escola recebeu esses valores por fora',
            help: 'A nota sai com o valor informado. O financeiro do aluno '
                'não muda, e a declaração fica no histórico da nota.',
            value: _externalConfirmed,
            onChanged: (value) => setState(() => _externalConfirmed = value)),
      ],
    ]);
  }

  Widget _line(String title, String detail, int cents,
      {Widget? trailing, bool off = false}) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: appText(15, off ? c.textSoft : c.text,
                      weight: FontWeight.w500)),
              if (detail.isNotEmpty)
                Text(detail, style: appText(13.5, c.textSoft)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(formatCents(cents),
            style: appText(15, off ? c.textSoft : c.text,
                weight: FontWeight.w700)),
        if (trailing != null) trailing,
      ]),
    );
  }

  Widget _invoiceRow(FiscalDraftInvoice invoice) {
    final c = AppColors.of(context);
    final included = _included.contains(invoice.id);
    final external = _external[invoice.id];
    final unpaid = invoice.status != 'paid' && external == null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _line(
        competenceName(invoice.competence),
        !included
            ? 'Fora desta emissão'
            : external != null
                ? 'Recebida por fora'
                : invoice.status == 'canceled'
                    ? 'Cancelada no sistema'
                    : unpaid
                        ? 'Não consta como paga'
                        : '',
        invoice.amountCents,
        off: !included,
        trailing: widget.invoiceIds.length < 2
            ? null
            : AppIconButton(included ? PhosphorIcons.x : PhosphorIcons.plus,
                label: included
                    ? 'Tirar ${competenceName(invoice.competence)}'
                    : 'Incluir ${competenceName(invoice.competence)}',
                onPressed: included && _count == 1
                    ? null
                    : () => _edit(() => included
                        ? _included.remove(invoice.id)
                        : _included.add(invoice.id))),
      ),
      if (included && unpaid && widget.file.can.manageFinance)
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton('Foi recebida por fora do sistema',
              compact: true,
              kind: AppButtonKind.text,
              onPressed: () => _edit(() {
                    _external[invoice.id] = FiscalExternalPayment(
                        invoiceId: invoice.id,
                        paidAt: DateTime.now(),
                        method: 'pix');
                    _externalConfirmed = false;
                  })),
        ),
      if (included && external != null)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          decoration: BoxDecoration(
              color: c.background, borderRadius: BorderRadius.circular(12)),
          child: _externalFields(invoice, external),
        ),
    ]);
  }

  Widget _externalFields(
      FiscalDraftInvoice invoice, FiscalExternalPayment external) {
    final amount = _externalAmounts[invoice.id] ??=
        TextEditingController(text: formatAmount(invoice.amountCents / 100));
    void update(FiscalExternalPayment value, {bool wait = false}) => _edit(() {
          _external[invoice.id] = value;
          _externalConfirmed = false;
        }, wait: wait);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppField('Valor recebido',
          controller: amount,
          prefix: 'R\$ ',
          keyboard: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (text) {
        final cents = parseCents(text);
        if (cents != null && cents > 0) {
          update(external.copyWith(amountCents: cents), wait: true);
        }
      }),
      AppLabeled('Como foi pago',
          child: AppChoice<String>(
            options: [
              for (final item in FiscalExternalPayment.methods.entries)
                (item.key, item.value),
            ],
            value: external.method,
            onChanged: (method) => update(external.copyWith(method: method)),
          )),
      AppTapField('Data do pagamento',
          text: formatDay(external.paidAt),
          hint: 'Escolher',
          icon: PhosphorIcons.calendar_blank, onTap: () async {
        final day = await pickPastDay(context, external.paidAt);
        if (day != null) update(external.copyWith(paidAt: day));
      }),
      Align(
        alignment: Alignment.centerLeft,
        child: AppButton('Desfazer',
            compact: true,
            kind: AppButtonKind.text,
            onPressed: () => _edit(() {
                  _external.remove(invoice.id);
                  _externalAmounts.remove(invoice.id)?.dispose();
                })),
      ),
    ]);
  }

  /// Conferência fiscal: só o que precisa de atenção aparece aberto.
  List<Widget> _checks(FiscalPreview preview) {
    final errors = [
      for (final issue in preview.invoiceIssues) issue.message,
      for (final check in preview.fiscalChecks)
        if (check.isError)
          [check.label, check.detail]
              .where((part) => part.isNotEmpty)
              .join(': '),
    ];
    final warnings = [
      for (final issue in preview.warnings) issue.message,
      for (final check in preview.fiscalChecks)
        if (check.isWarning)
          [check.label, check.detail]
              .where((part) => part.isNotEmpty)
              .join(': '),
    ];
    final c = AppColors.of(context);
    return [
      if (errors.isNotEmpty)
        AppNotice('Ainda não dá para emitir',
            tone: AppTone.red, text: errors.toSet().join('\n')),
      if (errors.isNotEmpty && warnings.isNotEmpty) const SizedBox(height: 12),
      if (warnings.isNotEmpty)
        AppNotice('Confira antes de emitir', text: warnings.toSet().join('\n')),
      if (errors.isEmpty && preview.fiscalChecks.isNotEmpty)
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton('Ver conferência fiscal',
              compact: true,
              icon: PhosphorIcons.list_checks,
              kind: AppButtonKind.text,
              onPressed: () => showAppSheet<void>(
                    context,
                    title: 'Conferência fiscal',
                    subtitle: preview.issuerName,
                    builder: (context) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final check in preview.fiscalChecks)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                    check.isWarning
                                        ? PhosphorIcons.warning
                                        : PhosphorIcons.check_circle,
                                    size: 20,
                                    color: check.isWarning ? c.amber : c.green),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(check.label,
                                          style: appText(15, c.text,
                                              weight: FontWeight.w600)),
                                      if (check.detail.isNotEmpty)
                                        Text(_capital(check.detail),
                                            style: appText(14, c.textSoft)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  )),
        ),
    ];
  }

  Widget _deliveryCard(FiscalTaker? taker) {
    final c = AppColors.of(context);
    final channels = [
      if (taker?.phone != null) ('whatsapp', 'WhatsApp'),
      if (taker?.email != null) ('email', 'E-mail'),
      ('download', 'Só baixar'),
    ];
    final missing = [
      if (taker?.phone == null) 'telefone',
      if (taker?.email == null) 'e-mail',
    ];
    return _card('Enviar ao responsável', [
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (channel, label) in channels)
          AppChip(label,
              selected: _delivery.contains(channel),
              onTap: () => _toggleDelivery(channel)),
      ]),
      if (missing.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text('O tomador está sem ${missing.join(' e ')} no cadastro.',
              style: appText(13.5, c.textSoft)),
        ),
    ]);
  }
}

class _GroupingOption extends StatelessWidget {
  final String title;
  final String text;
  final bool selected;
  final VoidCallback onTap;
  const _GroupingOption(
      {required this.title,
      required this.text,
      required this.selected,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? c.greenTile : c.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
              color: selected ? c.green : c.border, width: selected ? 2 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: appText(15, c.text, weight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(text, style: appText(13.5, c.textSoft)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _capital(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

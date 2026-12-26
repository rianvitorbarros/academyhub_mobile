import 'package:academyhub_mobile/model/invoice_model.dart';
import 'package:academyhub_mobile/screens/students/flows/received_payment.dart';
import 'package:academyhub_mobile/screens/students/student_file.dart';
import 'package:academyhub_mobile/services/invoice_service.dart';
import 'package:academyhub_mobile/util/api_error.dart';
import 'package:academyhub_mobile/util/billing_competence.dart';
import 'package:academyhub_mobile/util/br_format.dart';
import 'package:academyhub_mobile/util/external_payment_helper.dart';
import 'package:academyhub_mobile/util/payment_receipt_data.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';

/// Nova cobrança do aluno, ou registro de um pagamento que já foi recebido.
Future<void> openCharge(BuildContext context, StudentFile file) =>
    openAppPage<void>(context, ChargePage(file: file));

enum _Mode { charge, received }

enum _Step { form, review, done }

class ChargePage extends StatefulWidget {
  final StudentFile file;
  const ChargePage({super.key, required this.file});

  @override
  State<ChargePage> createState() => _ChargePageState();
}

class _ChargePageState extends State<ChargePage> {
  final _form = GlobalKey<FormState>();
  final _fee = TextEditingController();
  final _dueDay = TextEditingController(text: '10');
  final _description = TextEditingController();
  final _payment = ReceivedPayment();
  final _scroll = ScrollController();

  _Mode _mode = _Mode.charge;
  _Step _step = _Step.form;
  BillingContext? _context;
  Object? _contextError;
  bool _loading = true;
  bool _busy = false;

  late final _payers = [
    if (widget.file.student.financialResp == 'STUDENT')
      studentAsPayer(widget.file.student)
    else
      ...receiptPayers(widget.file.student),
  ];
  late String? _payerId = _payers.firstOrNull?.id;

  int _year = DateTime.now().year;
  String _category = 'tuition';
  String _bank = 'cora';
  final Set<int> _months = {};
  bool _feeTouched = false;
  String? _feeSource;
  String? _monthError;

  /// Cobrança em aberto que a tela não conhecia e que pode receber a baixa.
  ({String id, int value})? _open;
  Object? _submitError;
  String? _warning;
  List<String> _result = const [];

  /// Meses criados nesta tela: só o primeiro é enviado na hora ao responsável.
  int _created = 0;

  bool get _received => _mode == _Mode.received;
  List<Invoice> get _invoices => widget.file.invoices.value ?? const [];
  String get _categoryName => chargeCategoryLabels[_category]!;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _fee.dispose();
    _dueDay.dispose();
    _description.dispose();
    _payment.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Sem as cobranças atuais não dá para saber que meses já foram cobrados;
  /// sem o contexto, vale só o ano da matrícula.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _contextError = null;
    });
    final file = widget.file;
    await file.loadInvoices();
    Object? error = file.invoices.error;
    try {
      if (file.can.issueNotes) {
        _context = await file.invoiceService
            .getBillingContext(studentId: file.studentId, token: file.token);
      }
    } catch (_) {
      _context = null;
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _contextError = error;
      final years = _years;
      if (!years.any((item) => item.year == _year)) _year = years.first.year;
      _suggestMonth();
      _suggestFee();
    });
  }

  List<BillingYear> get _years {
    final years = _context?.years ?? const <BillingYear>[];
    return years.isEmpty ? [BillingYear(year: DateTime.now().year)] : years;
  }

  BillingYear get _yearInfo => _years.firstWhere((item) => item.year == _year,
      orElse: () => BillingYear(year: _year));

  Map<int, MonthBilling> get _coverage => billingByMonth(
      invoices: _invoices,
      studentId: widget.file.studentId,
      year: _year,
      category: _category);

  bool _canPick(MonthBilling month) =>
      month.isAvailable ||
      _received && month.status == MonthBillingStatus.generated;

  /// Em "já recebi", a cobrança em aberto do mês escolhido leva a baixa.
  Invoice? get _toSettle {
    if (!_received || _months.isEmpty) return null;
    final month = _coverage[_months.first]!;
    return month.status == MonthBillingStatus.generated ? month.invoice : null;
  }

  void _suggestMonth() {
    _months.clear();
    final now = DateTime.now();
    if (_received || _year != now.year) return;
    final month = now.day > 20 ? now.month + 1 : now.month;
    if (month <= 12 && _canPick(_coverage[month]!)) _months.add(month);
  }

  void _suggestFee() {
    if (_feeTouched) return;
    final field = _received ? _payment.amount : _fee;
    int? cents;
    String? source;
    final open = _toSettle;
    final info = _yearInfo;
    final special =
        _months.length == 1 ? info.monthValues[_months.first] : null;
    if (open != null) {
      (cents, source) = (open.value, 'valor da cobrança em aberto');
    } else if (special != null) {
      (cents, source) = (special.valueCents, special.label);
    } else if (_category == 'tuition') {
      (cents, source) = (info.valueCents, info.valueLabel);
      final enrollment = widget.file.enrollment;
      // O valor deste ano nunca vale sozinho para o ano que vem.
      if (cents == null &&
          enrollment != null &&
          enrollment.academicYear == _year &&
          enrollment.agreedFee > 0) {
        (cents, source) = (
          (enrollment.agreedFee * 100).round(),
          'mensalidade combinada na matrícula'
        );
      }
    }
    field.text = cents == null ? '' : formatAmount(cents / 100);
    _feeSource = source;
  }

  void _change(VoidCallback change) => setState(() {
        change();
        _monthError = null;
        _suggestFee();
      });

  void _toggle(int month) => _change(() {
        final had = _months.contains(month);
        if (_received) _months.clear();
        had ? _months.remove(month) : _months.add(month);
      });

  String _names(Iterable<int> months) => (months.toList()..sort())
      .map((month) => BillingCompetence(_year, month).monthShort)
      .join(', ');

  void _review() {
    final valid = _form.currentState!.validate();
    String? monthError;
    if (_months.isEmpty) {
      monthError = _received
          ? 'Escolha o mês que foi pago.'
          : 'Escolha pelo menos um mês.';
    } else if (!_received) {
      final day = int.tryParse(_dueDay.text.trim());
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final late = day == null || day < 1 || day > 31
          ? const <int>[]
          : _months
              .where((month) =>
                  BillingCompetence(_year, month).dueDate(day).isBefore(today))
              .toList();
      if (late.isNotEmpty) {
        monthError = 'O dia $day já passou em ${_names(late)}. Mude o dia do '
            'vencimento ou desmarque o mês.';
      }
    }
    setState(() => _monthError = monthError);
    if (!valid || monthError != null || _payerId == null) {
      showAppMessage(context, monthError ?? 'Confira os campos marcados.',
          error: true);
      return;
    }
    setState(() {
      _step = _Step.review;
      _submitError = null;
      _open = null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _submitError = null;
    });
    try {
      _received ? await _register() : await _charge();
      if (!mounted) return;
      setState(() => _step = _Step.done);
    } on InvoiceApiException catch (error) {
      final id = error.details?['invoiceId']?.toString();
      if (_received && error.isAlreadyOpen && id != null) {
        _open = (
          id: id,
          value: (error.details?['value'] as num?)?.toInt() ?? _payment.cents!
        );
      } else {
        _submitError = error;
      }
    } catch (error) {
      _submitError = error;
    }
    if (mounted) setState(() => _busy = false);
    widget.file.loadInvoices();
  }

  Future<void> _charge() async {
    final cents = parseCents(_fee.text)!;
    final day = int.parse(_dueDay.text.trim());
    final custom = _description.text.trim();
    final created = <int>[], paid = <int>[], open = <int>[];
    try {
      for (final month in _months.toList()..sort()) {
        final competence = BillingCompetence(_year, month);
        try {
          await widget.file.invoiceService
              .createInvoice(token: widget.file.token, invoiceData: {
            'studentId': widget.file.studentId,
            'tutorId': _payerId,
            'value': cents,
            'dueDate': competence.dueDate(day).toIso8601String(),
            'competence': competence.key,
            'category': _category,
            'description': custom.isNotEmpty
                ? '$custom - ${competence.longLabel}'
                : '$_categoryName ${competence.longLabel} - '
                    '${widget.file.student.fullName}',
            'gateway': _bank,
            'paymentMethod': _bank == 'cora' ? 'boleto' : 'pix',
            'sendNow': _created == 0,
          });
          created.add(month);
          _created++;
        } on InvoiceApiException catch (error) {
          // Mês que outra pessoa cobrou enquanto esta tela estava aberta.
          if (error.isAlreadyPaid) {
            paid.add(month);
          } else if (error.isAlreadyOpen) {
            open.add(month);
          } else {
            rethrow;
          }
        }
      }
    } catch (error) {
      // O que já foi resolvido sai da lista: tentar de novo faz só o que falta.
      _months.removeAll([...created, ...paid, ...open]);
      throw ApiFailure([
        if (created.isNotEmpty)
          'Já criadas: ${_names(created)}. As outras ainda não.',
        _explain(error),
      ].join(' '));
    }
    _result = [
      if (created.isNotEmpty)
        created.length == 1
            ? 'Cobrança de ${_names(created)} de $_year criada.'
            : '${created.length} cobranças criadas: ${_names(created)} de $_year.',
      if (created.isNotEmpty)
        created.length == 1
            ? 'Ela já foi para a fila de envio ao responsável.'
            : 'A primeira já foi para a fila de envio. As outras seguem o '
                'envio automático da escola.',
      if (paid.isNotEmpty) 'Já estavam pagas: ${_names(paid)}.',
      if (open.isNotEmpty) 'Já tinham cobrança: ${_names(open)}.',
    ];
  }

  Future<void> _register() async {
    final service = widget.file.invoiceService;
    final openId = _open?.id ?? _toSettle?.id;
    final competence = BillingCompetence(_year, _months.first);
    final result = openId != null
        ? await service.registerManualPayment(
            invoiceId: openId,
            token: widget.file.token,
            method: _payment.method,
            paidAt: _payment.paidAt,
            amount: _payment.cents!,
            note: _payment.note.text,
            proof: _payment.proof)
        : await service.registerPaidInvoice(
            token: widget.file.token,
            studentId: widget.file.studentId,
            tutorId: _payerId!,
            competence: competence.key,
            category: _category,
            dueDay: 10,
            method: _payment.method,
            paidAt: _payment.paidAt,
            amount: _payment.cents!,
            description: _description.text,
            note: _payment.note.text,
            proof: _payment.proof);
    _warning = result.gatewayWarning
        ? result.message ??
            'Confira no banco se o boleto ou Pix antigo foi cancelado.'
        : null;
    _result = [
      '$_categoryName de ${competence.longLabel} registrada como paga: '
          '${formatCents(_payment.cents!)}.',
    ];
  }

  String _explain(Object error) {
    final text = friendlyError(error);
    return text.contains('customer.document.identity')
        ? 'O CPF do responsável financeiro está errado. Corrija no cadastro '
            'dele, na aba Resumo.'
        : text;
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_busy && _step != _Step.review,
        onPopInvokedWithResult: (popped, _) {
          if (!popped && !_busy && _step == _Step.review) {
            setState(() => _step = _Step.form);
          }
        },
        child: AppPage(
          title: switch (_step) {
            _Step.form => 'Nova cobrança',
            _Step.review => 'Confira antes de confirmar',
            _Step.done => _received ? 'Pagamento registrado' : 'Pronto',
          },
          subtitle: widget.file.student.fullName,
          scroll: false,
          body: _loading
              ? const Padding(
                  padding: EdgeInsets.all(16), child: AppSkeletonList())
              : _contextError != null
                  ? AppStateView.error(_contextError!, onRetry: _load)
                  : _payers.isEmpty
                      ? const AppStateView(
                          icon: PhosphorIcons.user,
                          title: 'Falta o responsável financeiro',
                          text: 'Vincule um responsável na aba Resumo para '
                              'poder cobrar este aluno.')
                      : SingleChildScrollView(
                          controller: _scroll,
                          padding: const EdgeInsets.all(16),
                          child: switch (_step) {
                            _Step.form => _formView(),
                            _Step.review => _reviewView(),
                            _Step.done => _doneView(),
                          },
                        ),
          bottom: _loading || _contextError != null || _payers.isEmpty
              ? null
              : _bottom(),
        ),
      );

  Widget _bottom() => switch (_step) {
        _Step.form => AppButton('Conferir', expand: true, onPressed: _review),
        _Step.review => Row(children: [
            AppButton('Voltar',
                kind: AppButtonKind.outlined,
                onPressed:
                    _busy ? null : () => setState(() => _step = _Step.form)),
            const SizedBox(width: 10),
            Expanded(
              child: AppButton(
                  _open != null
                      ? 'Dar baixa nela'
                      : _received
                          ? 'Registrar pagamento'
                          : _months.length == 1
                              ? 'Criar cobrança'
                              : 'Criar ${_months.length} cobranças',
                  expand: true,
                  loading: _busy,
                  onPressed: _submit),
            ),
          ]),
        _Step.done => AppButton('Fechar',
            expand: true, onPressed: () => Navigator.of(context).pop()),
      };

  Widget _formView() {
    final c = AppColors.of(context);
    final info = _yearInfo;
    final settle = _toSettle;
    final feeHelp = _feeSource == null || _feeTouched
        ? null
        : 'Preenchido com: $_feeSource.';
    return Form(
      key: _form,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.file.can.manageFinance)
          AppLabeled(
            'O que você quer fazer',
            child: AppChoice<_Mode>(
              options: const [
                (_Mode.charge, 'Gerar cobrança'),
                (_Mode.received, 'Já recebi'),
              ],
              value: _mode,
              onChanged: (mode) => _change(() {
                _mode = mode;
                _feeTouched = false;
                _suggestMonth();
              }),
            ),
          ),
        AppSelect<String>('Tipo de cobrança',
            value: _category,
            options: [
              for (final item in chargeCategoryLabels.entries)
                AppOption(item.key, item.value),
            ],
            onChanged: (value) => _change(() {
                  _category = value;
                  _months.removeWhere((m) => !_canPick(_coverage[m]!));
                })),
        if (_payers.length > 1)
          AppSelect<String>('Quem paga',
              value: _payerId,
              options: [
                for (final payer in _payers)
                  AppOption(payer.id, payer.fullName),
              ],
              onChanged: (value) => setState(() => _payerId = value)),
        if (_years.length > 1)
          AppLabeled(
            'Ano letivo',
            child: AppChoice<int>(
              options: [for (final item in _years) (item.year, '${item.year}')],
              value: _year,
              onChanged: (year) => _change(() {
                _year = year;
                _feeTouched = false;
                _suggestMonth();
              }),
            ),
          ),
        AppLabeled(
          _received ? 'Mês pago' : 'Meses',
          help: _monthError == null
              ? _received
                  ? 'Mês com cobrança em aberto recebe a baixa nela.'
                  : 'Meses já cobrados não podem ser escolhidos.'
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _MonthGrid(
                year: _year,
                coverage: _coverage,
                selected: _months,
                canPick: _canPick,
                onTap: _toggle,
              ),
              if (_monthError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_monthError!, style: appText(13.5, c.red)),
                ),
            ],
          ),
        ),
        if (_context == null && !_received)
          const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: AppNotice('Só o ano atual está disponível',
                tone: AppTone.neutral,
                text: 'Não foi possível consultar os outros anos letivos.'),
          ),
        if (_received) ...[
          if (settle != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: AppNotice(
                  'Este mês já tem cobrança de ${formatCents(settle.value)}',
                  tone: AppTone.neutral,
                  text: 'O pagamento entra nela, e o boleto ou Pix é '
                      'cancelado no banco.'),
            ),
          ReceivedPaymentFields(
              payment: _payment,
              amountHelp: feeHelp,
              onChanged: () => setState(() {})),
        ] else ...[
          AppField('Valor de cada mês',
              controller: _fee,
              prefix: 'R\$ ',
              required: true,
              help: feeHelp ??
                  (_fee.text.isEmpty && info.year > DateTime.now().year
                      ? 'O valor de $_year ainda não foi definido na turma.'
                      : null),
              keyboard: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() => _feeTouched = true),
              validator: (text) => (parseCents(text) ?? 0) > 0
                  ? null
                  : 'Informe o valor, como 560,00.'),
          AppField('Dia do vencimento',
              controller: _dueDay,
              required: true,
              keyboard: TextInputType.number, validator: (text) {
            final day = int.tryParse(text.trim());
            return day != null && day >= 1 && day <= 31
                ? null
                : 'Informe um dia de 1 a 31.';
          }),
          AppLabeled(
            'Como cobrar',
            child: AppChoice<String>(
              options: const [
                ('cora', 'Boleto (Cora)'),
                ('mercadopago', 'Pix (Mercado Pago)'),
              ],
              value: _bank,
              onChanged: (bank) => setState(() => _bank = bank),
            ),
          ),
        ],
        AppField('Descrição (opcional)',
            controller: _description,
            help: 'Em branco, sai "$_categoryName" com o mês.',
            capitalization: TextCapitalization.sentences),
      ]),
    );
  }

  Widget _reviewView() {
    final payer = _payers.firstWhere((item) => item.id == _payerId);
    final open = _open;
    final cents = _received ? _payment.cents! : parseCents(_fee.text)!;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppCard(
        child: Column(children: [
          AppFact('O que é', _categoryName),
          AppFact(_months.length == 1 ? 'Mês' : 'Meses',
              '${_names(_months)} de $_year'),
          AppFact(_received ? 'Valor recebido' : 'Valor', formatCents(cents)),
          if (_months.length > 1)
            AppFact('Total', formatCents(cents * _months.length)),
          AppFact('Quem paga', payer.fullName),
          if (_received) ...[
            AppFact('Forma', externalPaymentMethodLabels[_payment.method]!),
            AppFact('Data', formatDay(_payment.paidAt)),
            AppFact('Comprovante', _payment.proof?.name ?? 'Sem comprovante'),
          ] else ...[
            AppFact('Vencimento', 'dia ${_dueDay.text.trim()}'),
            AppFact('Cobrança',
                _bank == 'cora' ? 'Boleto (Cora)' : 'Pix (Mercado Pago)'),
          ],
        ]),
      ),
      const SizedBox(height: 14),
      if (open != null)
        AppNotice('Este mês já tem uma cobrança de ${formatCents(open.value)}',
            text: 'Ela está em aberto. Você pode registrar o pagamento nela: '
                'o boleto ou Pix é cancelado no banco.')
      else if (_submitError != null)
        AppNotice(
            _received
                ? 'O pagamento não foi registrado'
                : 'A cobrança não foi criada',
            tone: AppTone.red,
            text: '${_explain(_submitError!)} Se tentar de novo, o que já '
                'foi salvo não se repete.')
      else
        AppNotice('O que vai acontecer',
            tone: AppTone.neutral,
            text: _received
                ? 'O mês fica pago no sistema. Nada é enviado ao responsável.'
                : _months.length == 1
                    ? 'A cobrança é criada no banco e enviada ao responsável '
                        'pelo WhatsApp.'
                    : 'As cobranças são criadas no banco. A primeira é enviada '
                        'agora ao responsável pelo WhatsApp; as outras seguem '
                        'o envio automático da escola.'),
    ]);
  }

  Widget _doneView() {
    final c = AppColors.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 24),
      Icon(PhosphorIcons.check_circle, size: 56, color: c.green),
      const SizedBox(height: 16),
      for (final line in _result)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(line,
              textAlign: TextAlign.center,
              style: appText(16, c.text, height: 1.4)),
        ),
      if (_warning != null) ...[
        const SizedBox(height: 12),
        AppNotice('Confira o banco', text: _warning),
      ],
    ]);
  }
}

class _MonthGrid extends StatelessWidget {
  final int year;
  final Map<int, MonthBilling> coverage;
  final Set<int> selected;
  final bool Function(MonthBilling month) canPick;
  final ValueChanged<int> onTap;
  const _MonthGrid(
      {required this.year,
      required this.coverage,
      required this.selected,
      required this.canPick,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(10) > 12;
    final columns = large ? 3 : 4;
    return LayoutBuilder(builder: (context, box) {
      final width = (box.maxWidth - 8 * (columns - 1)) / columns;
      return Wrap(spacing: 8, runSpacing: 8, children: [
        for (var month = 1; month <= 12; month++)
          SizedBox(width: width, child: _month(context, month)),
      ]);
    });
  }

  Widget _month(BuildContext context, int month) {
    final c = AppColors.of(context);
    final billing = coverage[month]!;
    final enabled = canPick(billing);
    final on = selected.contains(month);
    final label = switch (billing.status) {
      MonthBillingStatus.paid => 'Paga',
      MonthBillingStatus.generated => 'Em aberto',
      MonthBillingStatus.review => 'Revisar',
      MonthBillingStatus.available => '',
    };
    return Semantics(
      button: true,
      selected: on,
      enabled: enabled,
      child: Material(
        color: on
            ? c.greenSoft
            : enabled
                ? c.card
                : c.neutralSoft,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: on ? c.green : c.border, width: on ? 1.6 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? () => onTap(month) : null,
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(BillingCompetence(year, month).monthShort,
                  style: appText(
                      14.5,
                      on
                          ? c.onGreenSoft
                          : enabled
                              ? c.text
                              : c.textSoft,
                      weight: FontWeight.w600)),
              if (label.isNotEmpty)
                FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label, style: appText(12, c.textSoft))),
            ]),
          ),
        ),
      ),
    );
  }
}

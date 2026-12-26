import 'package:academyhub_mobile/model/fiscal_document_model.dart';
import 'package:academyhub_mobile/screens/students/flows/received_payment.dart';
import 'package:academyhub_mobile/util/billing_competence.dart';
import 'package:academyhub_mobile/util/br_format.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';

/// Mês pago antes de a escola usar o sistema. Entra só no documento; o
/// financeiro do aluno não muda. Devolve um [FiscalManualItem].
class ManualMonthPage extends StatefulWidget {
  final int? suggestedCents;

  /// Ids "manual:AAAA-MM:categoria" que já estão no documento ou no sistema.
  final Set<String> taken;
  final Map<String, String> categories;

  /// "na nota" ou "na declaração".
  final String where;
  final bool showNote;

  const ManualMonthPage({
    super.key,
    this.suggestedCents,
    this.taken = const {},
    this.categories = FiscalManualItem.categories,
    this.where = 'na nota',
    this.showNote = true,
  });

  @override
  State<ManualMonthPage> createState() => _ManualMonthPageState();
}

class _ManualMonthPageState extends State<ManualMonthPage> {
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(
      text: widget.suggestedCents == null
          ? ''
          : formatAmount(widget.suggestedCents! / 100));
  final _note = TextEditingController();
  int _year = DateTime.now().year;
  int _month = 1;
  late String _category = widget.categories.keys.first;
  String _method = 'pix';
  late DateTime _paidAt = _guessDay();

  DateTime _guessDay() {
    final now = DateTime.now();
    final day = DateTime(_year, _month, 10);
    return day.isAfter(now) ? DateTime(now.year, now.month, now.day) : day;
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  String get _key => BillingCompetence(_year, _month).key;

  String? get _problem {
    final now = DateTime.now();
    if (DateTime(_year, _month).isAfter(now)) {
      return 'Escolha um mês até o atual.';
    }
    return widget.taken.contains('manual:$_key:$_category')
        ? 'Este mês já está ${widget.where}.'
        : null;
  }

  void _save() {
    if (!_form.currentState!.validate() || _problem != null) return;
    Navigator.of(context).pop(FiscalManualItem(
      competence: _key,
      category: _category,
      amountCents: parseCents(_amount.text)!,
      paidAt: _paidAt,
      method: _method,
      note: _note.text,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now().year;
    return AppPage(
      title: 'Mês pago antes do sistema',
      body: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: AppNotice('Entra só ${widget.where}',
                  tone: AppTone.neutral,
                  text: 'Use para meses pagos antes de a escola usar o '
                      'AcademyHub. O financeiro do aluno não muda.'),
            ),
            AppSelect<int>('Mês',
                value: _month,
                error: _problem,
                options: [
                  for (var month = 1; month <= 12; month++)
                    AppOption(
                        month,
                        BillingCompetence(_year, month)
                            .longLabel
                            .split('/')
                            .first),
                ],
                onChanged: (value) => setState(() {
                      _month = value;
                      _paidAt = _guessDay();
                    })),
            AppSelect<int>('Ano',
                value: _year,
                options: [
                  for (var year = now; year >= now - 5; year--)
                    AppOption(year, '$year'),
                ],
                onChanged: (value) => setState(() {
                      _year = value;
                      _paidAt = _guessDay();
                    })),
            AppLabeled('O que foi pago',
                child: AppChoice<String>(
                  options: [
                    for (final item in widget.categories.entries)
                      (item.key, item.value),
                  ],
                  value: _category,
                  onChanged: (value) => setState(() => _category = value),
                )),
            AppField('Valor recebido',
                controller: _amount,
                prefix: 'R\$ ',
                required: true,
                keyboard: const TextInputType.numberWithOptions(decimal: true),
                validator: (text) => (parseCents(text) ?? 0) > 0
                    ? null
                    : 'Informe o valor, como 560,00.'),
            AppLabeled('Como foi pago',
                child: AppChoice<String>(
                  options: [
                    for (final item in FiscalExternalPayment.methods.entries)
                      (item.key, item.value),
                  ],
                  value: _method,
                  onChanged: (value) => setState(() => _method = value),
                )),
            AppTapField('Data do pagamento',
                text: formatDay(_paidAt),
                hint: 'Escolher',
                icon: PhosphorIcons.calendar_blank, onTap: () async {
              final day = await pickPastDay(context, _paidAt);
              if (day != null) setState(() => _paidAt = day);
            }),
            if (widget.showNote)
              AppField('Observação (opcional)',
                  controller: _note,
                  hint: 'Pago na secretaria, recibo nº 15…',
                  capitalization: TextCapitalization.sentences),
          ],
        ),
      ),
      bottom:
          AppButton('Incluir ${widget.where}', expand: true, onPressed: _save),
    );
  }
}

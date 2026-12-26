import 'package:academyhub_mobile/util/transfer_declaration_text.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';

/// Situação do aluno para a declaração de transferência. No fim do ano as
/// notas podem não estar lançadas, então quem emite confirma o cenário.
class TransferPage extends StatefulWidget {
  final String studentName;
  final Future<({int total, int? completed})> Function() loadTerms;
  final void Function(BuildContext context, TransferDeclarationOptions options)
      onDone;
  const TransferPage(
      {super.key,
      required this.studentName,
      required this.loadTerms,
      required this.onDone});

  @override
  State<TransferPage> createState() => _TransferPageState();
}

class _TransferPageState extends State<TransferPage> {
  bool _loading = true;
  int _total = 4;
  int _completed = 0;
  var _situation = TransferAcademicSituation.inProgress;

  @override
  void initState() {
    super.initState();
    widget.loadTerms().then((terms) {
      if (!mounted) return;
      setState(() {
        _total = terms.total;
        _completed = (terms.completed ?? 0).clamp(0, terms.total);
        _loading = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final noun = termNounFor(_total);
    final options = TransferDeclarationOptions(
        situation: _situation, completedTerms: _completed, totalTerms: _total);
    return AppPage(
      title: 'Declaração de Transferência',
      subtitle: widget.studentName,
      body: _loading
          ? const AppSkeletonList()
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const AppSectionTitle('Situação do aluno'),
              AppRows([
                for (final (value, title, text) in [
                  (
                    TransferAcademicSituation.inProgress,
                    'Ainda cursando',
                    'Transferência no meio do ano.'
                  ),
                  (
                    TransferAcademicSituation.approved,
                    'Concluiu o ano e foi aprovado',
                    'Pode seguir para a próxima série.'
                  ),
                  (
                    TransferAcademicSituation.retained,
                    'Concluiu o ano e ficou retido',
                    'Vai cursar a mesma série de novo.'
                  ),
                ])
                  AppRadioRow(
                      title: title,
                      subtitle: text,
                      selected: _situation == value,
                      onTap: () => setState(() => _situation = value)),
              ]),
              const SizedBox(height: 8),
              if (_situation == TransferAcademicSituation.inProgress) ...[
                AppSectionTitle('Quantos ${noun}s já terminaram?'),
                AppChoice<int>(
                  options: [
                    (0, 'Nenhum'),
                    for (var i = 1; i <= _total; i++)
                      (i, i == 1 ? '1 $noun' : '$i ${noun}s'),
                  ],
                  value: _completed,
                  onChanged: (value) => setState(() => _completed = value),
                ),
                const SizedBox(height: 16),
              ],
              Text(
                  'Vai sair no documento: ${transferProgressSummary(options)}.',
                  style: appText(14.5, c.textMid)),
            ]),
      bottom: AppButton('Ver documento',
          expand: true,
          onPressed: _loading ? null : () => widget.onDone(context, options)),
    );
  }
}

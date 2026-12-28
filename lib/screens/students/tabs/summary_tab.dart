import 'package:academyhub_mobile/model/enrollment_model.dart';
import 'package:academyhub_mobile/model/fiscal_document_model.dart';
import 'package:academyhub_mobile/model/official_document_models.dart';
import 'package:academyhub_mobile/model/pre_enrollment_model.dart';
import 'package:academyhub_mobile/model/tutor_model.dart';
import 'package:academyhub_mobile/screens/students/flows/guardian_form_page.dart';
import 'package:academyhub_mobile/screens/students/flows/portal_access.dart';
import 'package:academyhub_mobile/screens/students/flows/quick_fix_sheet.dart';
import 'package:academyhub_mobile/screens/students/student_actions.dart';
import 'package:academyhub_mobile/screens/students/student_file.dart';
import 'package:academyhub_mobile/screens/students/student_page.dart';
import 'package:academyhub_mobile/screens/students/tabs/tab_view.dart';
import 'package:academyhub_mobile/services/guardian_portal_service.dart';
import 'package:academyhub_mobile/util/br_format.dart';
import 'package:academyhub_mobile/util/guardian_registration.dart';
import 'package:academyhub_mobile/util/student_directory_rules.dart';
import 'package:academyhub_mobile/util/student_invoices.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Resumo: matrícula, próximo ano, atalhos e responsáveis.
class SummaryTab extends StatelessWidget {
  final StudentFile file;
  final void Function(StudentTab tab, {InvoiceFilter? filter}) goTo;
  const SummaryTab({super.key, required this.file, required this.goTo});

  Future<void> _refresh(BuildContext context) async {
    try {
      await Future.wait([file.refreshStudent(), file.loadAll()]);
    } catch (error) {
      if (context.mounted) showAppError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: file,
      builder: (context, _) => TabScroll(
        onRefresh: () => _refresh(context),
        children: [
          _EnrollmentCard(file: file),
          const SizedBox(height: 14),
          _Shortcuts(file: file, goTo: goTo),
          AppSectionTitle('Responsáveis',
              action: 'Vincular',
              onAction: () => openGuardianForm(context, file)),
          if (file.student.tutors.isEmpty)
            AppCard(
              child: Text(
                  'Nenhum responsável vinculado. Vincule um para cobrar, '
                  'emitir nota e liberar o portal.',
                  style: appText(14.5, AppColors.of(context).textSoft)),
            )
          else
            AppRows([
              for (final link in file.student.tutors)
                _GuardianRow(file: file, link: link),
            ]),
        ],
      ),
    );
  }
}

class _EnrollmentCard extends StatelessWidget {
  final StudentFile file;
  const _EnrollmentCard({required this.file});

  Future<void> _actions(BuildContext context, Enrollment enrollment) async {
    final picked = await showAppSheet<int>(
      context,
      title: 'Matrícula ${_year(enrollment)}',
      subtitle: enrollment.classInfo.name,
      padding: const EdgeInsets.only(bottom: 12),
      builder: (context) => Column(children: [
        AppRow(
            icon: PhosphorIcons.swap,
            title: 'Trocar de turma',
            onTap: () => Navigator.of(context).pop(1)),
        AppRow(
            icon: PhosphorIcons.sign_out,
            title: 'Desmatricular',
            destructive: true,
            onTap: () => Navigator.of(context).pop(2)),
      ]),
    );
    if (!context.mounted) return;
    final done = await switch (picked) {
      1 => openEnrollment(context, file.directory, file.student,
          current: enrollment),
      2 => unenroll(context, file.directory, file.student, enrollment),
      _ => Future.value(false),
    };
    if (done) file.loadNext();
  }

  static int _year(Enrollment enrollment) => enrollment.academicYear > 0
      ? enrollment.academicYear
      : enrollment.classInfo.schoolYear;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final enrollment = file.enrollment;
    if (enrollment == null) {
      return AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Sem turma',
                style: appText(17, c.text, weight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('O aluno não tem matrícula ativa.',
                style: appText(14.5, c.textSoft)),
            const SizedBox(height: 14),
            AppButton('Matricular',
                icon: PhosphorIcons.graduation_cap,
                expand: true, onPressed: () async {
              if (await openEnrollment(context, file.directory, file.student)) {
                file.loadNext();
              }
            }),
          ],
        ),
      );
    }
    final since = enrollment.enrollmentDateOrNull;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text('Matrícula ${_year(enrollment)}',
                style: appText(17, c.text, weight: FontWeight.w700)),
          ),
          const AppPill('Ativa', tone: AppTone.green),
          AppIconButton(PhosphorIcons.dots_three_vertical,
              label: 'Trocar de turma ou desmatricular',
              onPressed: () => _actions(context, enrollment)),
        ]),
        const SizedBox(height: 2),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: _facts(context, c, [
            ('Turma', enrollment.classInfo.name),
            (
              'Mensalidade',
              file.hideValues
                  ? 'R\$ ••••'
                  : formatCents((enrollment.agreedFee * 100).round())
            ),
            ('Desde', since == null ? 'Sem data' : formatDay(since)),
          ]),
        ),
        if (file.can.preEnroll) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 14, 8, 12),
            child: Divider(height: 1, thickness: 1, color: c.divider),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: _nextYear(context, c),
          ),
        ],
      ]),
    );
  }

  /// Três colunas; com a fonte aumentada, uma linha para cada.
  Widget _facts(
      BuildContext context, AppColors c, List<(String, String)> facts) {
    if (largeText(context)) {
      return Column(children: [
        for (final (label, value) in facts) AppFact(label, value),
      ]);
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (label, value) in facts)
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: appText(13, c.textSoft)),
                const SizedBox(height: 2),
                Text(value,
                    style: appText(15, c.text, weight: FontWeight.w600)),
              ],
            ),
          ),
        ),
    ]);
  }

  Widget _nextYear(BuildContext context, AppColors c) {
    final next = file.next.value;
    if (next == null) {
      if (file.next.error == null) {
        return const AppSkeleton(width: 180, height: 40);
      }
      return Row(children: [
        Expanded(
          child: Text('Próximo ano: não foi possível consultar.',
              style: appText(14, c.textSoft)),
        ),
        AppButton('Tentar de novo',
            compact: true, kind: AppButtonKind.text, onPressed: file.loadNext),
      ]);
    }
    final canOpen = next.offered || next.approved;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 10,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${next.targetYear}',
                  style: appText(15, c.text, weight: FontWeight.w700)),
              Text(
                  canOpen
                      ? preEnrollmentLabel(next)
                      : 'A escola ainda não abriu turmas',
                  style: appText(14, c.textSoft)),
            ],
          ),
        ),
        if (canOpen)
          AppButton(
              next.approved
                  ? 'Ver pré-matrícula'
                  : next.state == PreEnrollmentState.pending
                      ? 'Ver pedido'
                      : 'Pré-matricular',
              icon: PhosphorIcons.graduation_cap,
              compact: true,
              kind: AppButtonKind.outlined, onPressed: () async {
            if (await openPreEnrollment(
                context, file.directory, file.student)) {
              file.loadNext();
            }
          }),
      ],
    );
  }
}

class _Shortcuts extends StatelessWidget {
  final StudentFile file;
  final void Function(StudentTab tab, {InvoiceFilter? filter}) goTo;
  const _Shortcuts({required this.file, required this.goTo});

  @override
  Widget build(BuildContext context) {
    final tiles = [
      _invoices(context),
      if (file.can.issueNotes) _notes(context),
      _documents(context),
      _score(context),
    ];
    return Column(children: [
      for (var i = 0; i < tiles.length; i += 2) ...[
        if (i > 0) const SizedBox(height: 10),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: tiles[i]),
              const SizedBox(width: 10),
              Expanded(
                  child:
                      i + 1 < tiles.length ? tiles[i + 1] : const SizedBox()),
            ],
          ),
        ),
      ],
    ]);
  }

  Widget _invoices(BuildContext context) {
    const title = 'Mensalidades';
    if (file.invoices.waiting) return const _Tile.loading(title);
    if (file.invoices.value == null) {
      return _Tile.failed(title, onTap: file.loadInvoices);
    }
    final overdue = file.invoicesIn(InvoiceFilter.overdue).length;
    final paid = file.invoicesIn(InvoiceFilter.paid);
    final year = DateTime.now().year;
    final inYear = paid.where((item) => item.dueDate.year == year).length;
    final none = file.invoices.value!.isEmpty;
    return _Tile(
      title,
      value: none
          ? 'Nenhuma'
          : overdue == 0
              ? 'Em dia'
              : overdue == 1
                  ? '1 em atraso'
                  : '$overdue em atraso',
      detail: none
          ? 'cobrança criada'
          : inYear == 1
              ? '1 paga em $year'
              : '$inYear pagas em $year',
      icon: overdue > 0 ? PhosphorIcons.warning : PhosphorIcons.check_circle,
      tone: overdue > 0 ? AppTone.red : AppTone.green,
      onTap: () => goTo(StudentTab.finance,
          filter: overdue > 0 ? InvoiceFilter.overdue : InvoiceFilter.all),
    );
  }

  Widget _notes(BuildContext context) {
    const title = 'Notas fiscais';
    if (file.notes.waiting) return const _Tile.loading(title);
    final notes = file.notes.value;
    if (notes == null) return _Tile.failed(title, onTap: file.loadNotes);
    final issued = notes
        .where((note) => note.status == FiscalDocumentStatus.issued)
        .length;
    final rejected = notes
        .where((note) => note.status == FiscalDocumentStatus.rejected)
        .length;
    final missing = file.invoicesIn(InvoiceFilter.withoutNote).length;
    return _Tile(
      title,
      value: rejected > 0
          ? rejected == 1
              ? '1 recusada'
              : '$rejected recusadas'
          : issued == 1
              ? '1 emitida'
              : '$issued emitidas',
      detail: file.invoices.value == null
          ? 'mensalidades não carregadas'
          : missing == 0
              ? 'nenhuma paga sem nota'
              : missing == 1
                  ? '1 paga sem nota'
                  : '$missing pagas sem nota',
      icon: rejected > 0 ? PhosphorIcons.warning : PhosphorIcons.receipt,
      tone: rejected > 0 ? AppTone.red : AppTone.green,
      onTap: () => goTo(StudentTab.notes),
    );
  }

  Widget _documents(BuildContext context) {
    const title = 'Documentos';
    if (file.documentsError != null) {
      return _Tile.failed(title, onTap: file.loadDocuments);
    }
    if (!file.documentsReady) return const _Tile.loading(title);
    final open = file.openRequests;
    final toApprove = open
        .where((request) => const {
              OfficialDocumentRequestStatuses.requested,
              OfficialDocumentRequestStatuses.underReview,
            }.contains(request.status))
        .length;
    final issued = file.documents.documents
        .where((item) => const {
              OfficialDocumentStatuses.signed,
              OfficialDocumentStatuses.published,
            }.contains(item.status))
        .length;
    return _Tile(
      title,
      value: open.isEmpty
          ? issued == 1
              ? '1 emitido'
              : '$issued emitidos'
          : open.length == 1
              ? '1 pedido'
              : '${open.length} pedidos',
      detail: open.isEmpty
          ? 'nenhum pedido aberto'
          : toApprove > 0
              ? 'esperando aprovação'
              : 'em andamento',
      icon: open.isEmpty ? PhosphorIcons.file_text : PhosphorIcons.warning,
      tone: open.isEmpty ? AppTone.green : AppTone.amber,
      onTap: () => goTo(StudentTab.documents),
    );
  }

  Widget _score(BuildContext context) {
    final guardian = financialGuardian(file.student);
    final score = file.entry.score;
    if (score == null) {
      return _Tile('Score',
          value: 'Sem histórico',
          detail: guardian == null
              ? 'sem responsável financeiro'
              : 'aparece após os pagamentos',
          icon: PhosphorIcons.money,
          tone: AppTone.neutral,
          onTap: null);
    }
    final data = guardian!.tutorInfo.financialScore;
    final low = const {'risk', 'high_risk'}.contains(data.classification);
    return _Tile('Score',
        value: '$score',
        detail: scoreLabels[data.classification] ?? 'Moderado',
        icon: PhosphorIcons.money,
        tone: low ? AppTone.amber : AppTone.green,
        onTap: () => _showScore(context, guardian));
  }

  void _showScore(BuildContext context, TutorInStudent guardian) {
    final data = guardian.tutorInfo.financialScore;
    final s = data.summary;
    final average = s.averageDelayDays.round();
    showAppSheet<void>(
      context,
      title: 'Score ${data.value}',
      subtitle: guardian.tutorInfo.fullName,
      builder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
              'Vai de 0 a 1000 e resume como o responsável financeiro costuma '
              'pagar.',
              style: appText(14.5, AppColors.of(context).textSoft)),
          const SizedBox(height: 12),
          AppCard(
            child: Column(children: [
              AppFact('Classificação',
                  scoreLabels[data.classification] ?? 'Moderado'),
              AppFact(
                  'Confiança',
                  switch (data.confidenceLevel) {
                    'high' => 'Alta',
                    'medium' => 'Média',
                    _ => 'Baixa, com pouco histórico',
                  }),
              AppFact('Pagas em dia', '${s.paidOnTime} de ${s.totalInvoices}'),
              AppFact('Pagas com atraso', '${s.paidLate}'),
              AppFact('Vencidas em aberto', '${s.unpaidOverdue}'),
              AppFact('Atraso médio', average == 1 ? '1 dia' : '$average dias'),
              if (s.lastCalculatedAt != null)
                AppFact('Atualizado em',
                    DateFormat('dd/MM/yyyy').format(s.lastCalculatedAt!)),
            ]),
          ),
        ],
      ),
    );
  }
}

const scoreLabels = {
  'excellent': 'Excelente pagador',
  'good': 'Bom pagador',
  'moderate': 'Moderado',
  'risk': 'Risco de atraso',
  'high_risk': 'Alto risco de atraso',
};

class _Tile extends StatelessWidget {
  final String title;
  final String? value;
  final String detail;
  final IconData? icon;
  final AppTone tone;
  final VoidCallback? onTap;

  const _Tile(this.title,
      {required this.value,
      required this.detail,
      required this.icon,
      required this.tone,
      required this.onTap});

  const _Tile.loading(this.title)
      : value = null,
        detail = '',
        icon = null,
        tone = AppTone.neutral,
        onTap = null;

  const _Tile.failed(this.title, {required this.onTap})
      : value = 'Não carregou',
        detail = 'Toque para tentar de novo',
        icon = PhosphorIcons.arrow_clockwise,
        tone = AppTone.neutral;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final color = switch (tone) {
      AppTone.green => c.green,
      AppTone.amber => c.amber,
      AppTone.red => c.red,
      AppTone.neutral => c.textSoft,
    };
    return AppCard(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(title, style: appText(13.5, c.textSoft)),
            ),
          ),
          if (icon != null) ...[
            const SizedBox(width: 6),
            Icon(icon, size: 20, color: color),
          ],
        ]),
        const SizedBox(height: 4),
        if (value == null) ...const [
          AppSkeleton(width: 84, height: 20),
          SizedBox(height: 8),
          AppSkeleton(width: 110, height: 14),
        ] else ...[
          Text(value!, style: appText(17.5, c.text, weight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(detail, style: appText(13, c.textSoft)),
        ],
      ]),
    );
  }
}

class _GuardianRow extends StatelessWidget {
  final StudentFile file;
  final TutorInStudent link;
  const _GuardianRow({required this.file, required this.link});

  Future<void> _actions(
      BuildContext context, GuardianPortalAccess? access) async {
    final tutor = link.tutorInfo;
    final picked = await showAppSheet<String>(
      context,
      title: tutor.fullName,
      subtitle: [link.relationship, formatPhone(tutor.phoneNumber)]
          .where((part) => part.trim().isNotEmpty)
          .join(' · '),
      padding: const EdgeInsets.only(bottom: 12),
      builder: (context) => Column(children: [
        AppRow(
            icon: PhosphorIcons.copy,
            title: 'Copiar telefone',
            onTap: () => Navigator.of(context).pop('copy')),
        if (access != null && access.active && access.accountId != null) ...[
          AppRow(
              icon: PhosphorIcons.key,
              title: 'Gerar acesso temporário',
              subtitle: 'Entrar no portal como o responsável, por 15 minutos',
              onTap: () => Navigator.of(context).pop('access')),
          if (access.temporaryActive)
            AppRow(
                icon: PhosphorIcons.prohibit,
                title: 'Revogar acesso temporário',
                destructive: true,
                onTap: () => Navigator.of(context).pop('revoke')),
        ],
        AppRow(
            icon: PhosphorIcons.pencil_simple,
            title: 'Editar responsável',
            onTap: () => Navigator.of(context).pop('edit')),
      ]),
    );
    if (picked == null || !context.mounted) return;
    switch (picked) {
      case 'copy':
        tutor.phoneNumber.trim().isEmpty
            ? showAppMessage(context, 'Este responsável está sem telefone.',
                error: true)
            : await copyText(
                context, formatPhone(tutor.phoneNumber), 'Telefone copiado.');
      case 'access':
        if (await createTemporaryAccess(context, link, access!)) {
          file.loadPortal();
        }
      case 'revoke':
        if (await revokeTemporaryAccess(context, link, access!)) {
          file.loadPortal();
        }
      case 'edit':
        await openGuardianForm(context, file, link: link);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final tutor = link.tutorInfo;
    final accesses = file.portal.value;
    final access = accesses?[tutor.id];
    final pays = financialGuardian(file.student)?.tutorInfo.id == tutor.id;
    final missing = pays ? missingForNoteLabel(tutor) : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
      child: Row(children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tutor.fullName,
                  style: appText(15.5, c.text, weight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(
                  [
                    link.relationship,
                    tutor.phoneNumber.trim().isEmpty
                        ? 'sem telefone'
                        : formatPhone(tutor.phoneNumber),
                  ].where((part) => part.trim().isNotEmpty).join(' · '),
                  style: appText(14, c.textSoft)),
              if (pays || accesses != null) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  if (pays) const AppPill('Financeiro', tone: AppTone.green),
                  if (missing != null) AppPill(missing, tone: AppTone.amber),
                  if (accesses != null)
                    access == null
                        ? const AppPill('Sem portal', tone: AppTone.neutral)
                        : access.temporaryActive
                            ? const AppPill('Acesso temporário ativo',
                                tone: AppTone.amber)
                            : AppPill(
                                access.active ? 'Portal ativo' : access.label,
                                tone: access.active
                                    ? AppTone.green
                                    : AppTone.amber),
                ]),
              ],
              if (missing != null) ...[
                const SizedBox(height: 10),
                AppButton('Completar cadastro',
                    icon: PhosphorIcons.pencil_simple,
                    compact: true,
                    kind: AppButtonKind.outlined,
                    onPressed: () => openQuickFix(context, file, link: link)),
              ],
            ],
          ),
        ),
        AppIconButton(PhosphorIcons.whatsapp_logo,
            label: 'WhatsApp de ${tutor.fullName}',
            color: c.green,
            onPressed: () => openWhatsappNumber(context, tutor.phoneNumber)),
        AppIconButton(PhosphorIcons.dots_three_vertical,
            label: 'Mais ações de ${tutor.fullName}',
            onPressed: () => _actions(context, access)),
      ]),
    );
  }
}

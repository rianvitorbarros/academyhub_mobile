import 'package:academyhub_mobile/model/model_alunos.dart';
import 'package:academyhub_mobile/model/tutor_model.dart';
import 'package:academyhub_mobile/providers/auth_provider.dart';
import 'package:academyhub_mobile/services/guardian_portal_service.dart';
import 'package:academyhub_mobile/util/br_format.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

Future<void> copyText(BuildContext context, String text, String message) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) showAppMessage(context, message);
}

/// Acesso dos responsáveis ao portal: gerar, copiar e revogar o temporário.
Future<void> showPortalAccess(BuildContext context, Student student) =>
    showAppSheet<void>(
      context,
      title: 'Acesso temporário',
      subtitle: 'Entrar no portal como o responsável, por 15 minutos',
      builder: (_) => _PortalAccess(student: student),
    );

class _PortalAccess extends StatefulWidget {
  final Student student;
  const _PortalAccess({required this.student});

  @override
  State<_PortalAccess> createState() => _PortalAccessState();
}

class _PortalAccessState extends State<_PortalAccess> {
  Map<String, GuardianPortalAccess>? _accesses;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_error != null) setState(() => _error = null);
    try {
      final accesses = await GuardianPortalService()
          .accessesOf(widget.student.id, context.read<AuthProvider>().token!);
      if (mounted) setState(() => _accesses = accesses);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final accesses = _accesses;
    if (_error != null) {
      return AppStateView.error(_error!, onRetry: _load);
    }
    if (accesses == null) return const AppSkeletonList(count: 2);
    if (widget.student.tutors.isEmpty) {
      return Text('O aluno não tem responsável vinculado.',
          style: appText(15, c.textMid));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final link in widget.student.tutors)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: AppCard(
            child: _guardian(link, accesses[link.tutorInfo.id]),
          ),
        ),
    ]);
  }

  Widget _guardian(TutorInStudent link, GuardianPortalAccess? access) {
    final c = AppColors.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(link.tutorInfo.fullName,
          style: appText(15.5, c.text, weight: FontWeight.w600)),
      const SizedBox(height: 2),
      Text(
          access == null
              ? 'Ainda sem conta. O primeiro acesso é feito pelo próprio '
                  'responsável, no app dos pais.'
              : access.temporaryActive
                  ? 'Acesso temporário ativo'
                      '${access.temporaryExpiresAt == null ? '' : ' até ${DateFormat('HH:mm').format(access.temporaryExpiresAt!.toLocal())}'}'
                  : access.active
                      ? 'Portal ativo'
                      : '${access.label}. Só dá para gerar com o portal ativo.',
          style: appText(13.5, c.textSoft)),
      if (access?.accountId != null && access!.active) ...[
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          AppButton(
              access.temporaryActive ? 'Gerar outra senha' : 'Gerar acesso',
              icon: PhosphorIcons.key,
              compact: true,
              kind: AppButtonKind.outlined, onPressed: () async {
            if (await createTemporaryAccess(context, link, access)) _load();
          }),
          if (access.temporaryActive)
            AppButton('Revogar',
                compact: true,
                kind: AppButtonKind.dangerOutlined, onPressed: () async {
              if (await revokeTemporaryAccess(context, link, access)) _load();
            }),
        ]),
      ],
    ]);
  }
}

/// Verdadeiro quando a senha foi criada (e mostrada).
Future<bool> createTemporaryAccess(BuildContext context, TutorInStudent link,
    GuardianPortalAccess access) async {
  final name = link.tutorInfo.fullName;
  final confirmed = await confirmAction(context,
      title: 'Gerar acesso temporário?',
      message: 'Será criada uma senha para entrar no portal como $name. Vale '
          'por 15 minutos e uma única vez. A senha do responsável não muda.',
      confirm: 'Gerar acesso');
  if (!confirmed || !context.mounted) return false;
  final token = context.read<AuthProvider>().token!;
  try {
    final created =
        await GuardianPortalService().createTemporary(access.accountId!, token);
    if (!context.mounted) return true;
    final cpf = formatCpf(link.tutorInfo.cpf);
    final expires = created.expiresAt;
    await showAppSheet<void>(
      context,
      title: 'Acesso criado',
      subtitle: name,
      builder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppCard(
            child: Column(children: [
              AppFact('CPF', cpf),
              AppFact('Senha temporária', created.password),
              if (expires != null)
                AppFact(
                    'Vale até', DateFormat('HH:mm').format(expires.toLocal())),
            ]),
          ),
          const SizedBox(height: 12),
          const AppNotice('A senha só aparece agora',
              text: 'Copie antes de fechar.'),
        ],
      ),
      footer: (context) => AppButton('Copiar CPF e senha',
          icon: PhosphorIcons.copy,
          expand: true,
          onPressed: () => copyText(
              context,
              'CPF: $cpf\nSenha temporária: ${created.password}',
              'CPF e senha copiados.')),
    );
    return true;
  } catch (error) {
    if (context.mounted) showAppError(context, error);
    return false;
  }
}

Future<bool> revokeTemporaryAccess(BuildContext context, TutorInStudent link,
    GuardianPortalAccess access) async {
  final confirmed = await confirmAction(context,
      title: 'Revogar o acesso temporário?',
      message: 'A senha temporária para de funcionar agora. A senha de '
          '${link.tutorInfo.fullName} não muda.',
      confirm: 'Revogar acesso',
      destructive: true);
  if (!confirmed || !context.mounted) return false;
  final token = context.read<AuthProvider>().token!;
  try {
    await GuardianPortalService().revokeTemporary(access.accountId!, token);
    if (context.mounted) showAppMessage(context, 'Acesso temporário revogado.');
    return true;
  } catch (error) {
    if (context.mounted) showAppError(context, error);
    return false;
  }
}

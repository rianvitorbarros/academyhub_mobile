import 'package:academyhub_mobile/model/enrollment_model.dart';
import 'package:academyhub_mobile/model/model_alunos.dart';
import 'package:academyhub_mobile/model/pre_enrollment_model.dart';
import 'package:academyhub_mobile/providers/auth_provider.dart';
import 'package:academyhub_mobile/screens/students/flows/enrollment_page.dart';
import 'package:academyhub_mobile/screens/students/flows/portal_access.dart';
import 'package:academyhub_mobile/screens/students/flows/pre_enrollment_page.dart';
import 'package:academyhub_mobile/screens/students/student_directory.dart';
import 'package:academyhub_mobile/services/enrollment_service.dart';
import 'package:academyhub_mobile/services/pre_enrollment_service.dart';
import 'package:academyhub_mobile/util/br_format.dart';
import 'package:academyhub_mobile/util/student_directory_rules.dart';
import 'package:academyhub_mobile/util/student_permissions.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

StudentPermissions permissionsOf(BuildContext context) =>
    StudentPermissions(context.read<AuthProvider>().user?.roles ?? const []);

/// Atualiza o aluno na lista depois de uma ação que já deu certo. Se a busca
/// falhar, diz isso em vez de deixar o dado velho calado.
Future<void> refreshAfterAction(BuildContext context,
    StudentDirectory directory, String studentId, String message) async {
  try {
    await directory.refreshStudent(
        studentId, context.read<AuthProvider>().token!);
    if (context.mounted) showAppMessage(context, message);
  } catch (_) {
    if (context.mounted) {
      showAppMessage(context,
          '$message Não deu para atualizar a tela: puxe a lista para baixo.');
    }
  }
}

/// Matricular ou, com [current], trocar de turma.
Future<bool> openEnrollment(
    BuildContext context, StudentDirectory directory, Student student,
    {Enrollment? current}) async {
  final message = await openAppPage<String>(
      context, EnrollmentPage(student: student, current: current));
  if (message == null || !context.mounted) return false;
  await refreshAfterAction(context, directory, student.id, message);
  return true;
}

Future<bool> openPreEnrollment(
    BuildContext context, StudentDirectory directory, Student student) async {
  final message = await openAppPage<String>(
      context, PreEnrollmentPage(studentId: student.id));
  if (message == null || !context.mounted) return false;
  await refreshAfterAction(context, directory, student.id, message);
  return true;
}

Future<bool> unenroll(BuildContext context, StudentDirectory directory,
    Student student, Enrollment enrollment) async {
  final year = enrollment.academicYear == 0
      ? enrollment.classInfo.schoolYear
      : enrollment.academicYear;
  final confirmed = await confirmAction(context,
      title: 'Desmatricular ${student.fullName.trim().split(' ').first}?',
      message: 'A matrícula de $year no ${enrollment.classInfo.name} será '
          'apagada e a vaga fica livre. O cadastro, as cobranças já criadas, '
          'as notas fiscais e os documentos continuam.',
      confirm: 'Desmatricular',
      destructive: true);
  if (!confirmed || !context.mounted) return false;
  final token = context.read<AuthProvider>().token!;
  try {
    await EnrollmentService().deleteEnrollment(enrollment.id, token);
  } catch (error) {
    if (context.mounted) showAppError(context, error);
    return false;
  }
  if (!context.mounted) return true;
  await refreshAfterAction(
      context, directory, student.id, 'Matrícula apagada. A vaga está livre.');
  return true;
}

/// Número com o 55 na frente, como o WhatsApp pede.
String? whatsappNumber(String? phone) {
  final digits = onlyDigits(phone ?? '');
  if (digits.length < 10) return null;
  return digits.startsWith('55') && digits.length > 11 ? digits : '55$digits';
}

Future<void> openWhatsappNumber(BuildContext context, String? phone) async {
  final number = whatsappNumber(phone);
  if (number == null) {
    showAppMessage(
        context, 'O telefone cadastrado está incompleto. Corrija o cadastro.',
        error: true);
    return;
  }
  var opened = false;
  try {
    opened = await launchUrl(Uri.parse('https://wa.me/$number'),
        mode: LaunchMode.externalApplication);
  } catch (_) {
    opened = false;
  }
  if (!opened && context.mounted) {
    showAppMessage(context,
        'Não foi possível abrir o WhatsApp. O número é ${formatPhone(phone)}.',
        error: true);
  }
}

/// Conversa com o responsável; com mais de um telefone, pergunta com quem.
Future<void> openStudentWhatsapp(BuildContext context, Student student) async {
  final contacts = [
    for (final link in student.tutors)
      if (whatsappNumber(link.tutorInfo.phoneNumber) != null)
        AppOption(
            link.tutorInfo.phoneNumber,
            link.tutorInfo.fullName,
            [link.relationship, formatPhone(link.tutorInfo.phoneNumber)]
                .where((part) => part.trim().isNotEmpty)
                .join(' · ')),
    if (whatsappNumber(student.phoneNumber) != null)
      AppOption(student.phoneNumber!, student.fullName,
          'Aluno · ${formatPhone(student.phoneNumber)}'),
  ];
  if (contacts.isEmpty) {
    showAppMessage(
        context, 'Nenhum telefone cadastrado para o aluno ou responsável.',
        error: true);
    return;
  }
  final phone = contacts.length == 1
      ? contacts.single.value
      : await pickOption<String>(context,
          title: 'Conversar com quem?', options: contacts);
  if (phone != null && context.mounted) {
    await openWhatsappNumber(context, phone);
  }
}

/// O que a lista pede para a ficha abrir.
enum StudentShortcut { note, document, charge, open, edit }

/// Painel do botão ⋮. Devolve o atalho que abre a ficha; as outras ações
/// acontecem aqui mesmo.
Future<StudentShortcut?> showStudentActions(BuildContext context,
    StudentDirectory directory, StudentEntry entry) async {
  final student = entry.student;
  final can = permissionsOf(context);
  final number = student.enrollmentNumber?.trim() ?? '';
  final picked = await showAppSheet<Object>(
    context,
    title: student.fullName,
    subtitle: [
      entry.className.isEmpty ? 'Sem turma' : entry.className,
      if (number.isNotEmpty) 'Matrícula $number',
    ].join(' · '),
    padding: const EdgeInsets.fromLTRB(0, 8, 0, 12),
    builder: (context) => _ActionList(entry: entry, can: can),
  );
  if (picked is StudentShortcut) return picked;
  if (picked == null || !context.mounted) return null;
  switch (picked as _QuickAction) {
    case _QuickAction.whatsapp:
      await openStudentWhatsapp(context, student);
    case _QuickAction.enroll:
      await openEnrollment(context, directory, student);
    case _QuickAction.changeClass:
      await openEnrollment(context, directory, student,
          current: entry.enrollment);
    case _QuickAction.preEnroll:
      await openPreEnrollment(context, directory, student);
    case _QuickAction.portal:
      await showPortalAccess(context, student);
    case _QuickAction.unenroll:
      await unenroll(context, directory, student, entry.enrollment!);
  }
  return null;
}

enum _QuickAction { whatsapp, enroll, changeClass, preEnroll, portal, unenroll }

class _ActionList extends StatefulWidget {
  final StudentEntry entry;
  final StudentPermissions can;
  const _ActionList({required this.entry, required this.can});

  @override
  State<_ActionList> createState() => _ActionListState();
}

class _ActionListState extends State<_ActionList> {
  PreEnrollment? _next;

  @override
  void initState() {
    super.initState();
    if (widget.can.preEnroll && widget.entry.enrollment != null) _loadNext();
  }

  Future<void> _loadNext() async {
    try {
      final next = await PreEnrollmentService()
          .status(context.read<AuthProvider>().token!, widget.entry.student.id);
      if (mounted) setState(() => _next = next);
    } catch (_) {
      // Sem a situação, a ação continua disponível e a tela dela diz o erro.
    }
  }

  @override
  Widget build(BuildContext context) {
    final enrollment = widget.entry.enrollment;
    final can = widget.can;
    final next = _next;
    void pick(Object action) => Navigator.of(context).pop(action);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, (icon, label, action)) in [
                if (can.issueNotes)
                  (PhosphorIcons.receipt, 'Nota fiscal', StudentShortcut.note),
                (
                  PhosphorIcons.file_text,
                  'Documento',
                  StudentShortcut.document
                ),
                (PhosphorIcons.money, 'Cobrança', StudentShortcut.charge),
                (
                  PhosphorIcons.whatsapp_logo,
                  'WhatsApp',
                  _QuickAction.whatsapp
                ),
              ].indexed) ...[
                if (index > 0) const SizedBox(width: 8),
                Expanded(
                    child: _Tile(
                        icon: icon, label: label, onTap: () => pick(action))),
              ],
            ],
          ),
        ),
      ),
      for (final row in [
        AppRow(
            icon: PhosphorIcons.user,
            title: 'Abrir ficha completa',
            arrow: true,
            onTap: () => pick(StudentShortcut.open)),
        AppRow(
            icon: PhosphorIcons.pencil_simple,
            title: 'Editar cadastro',
            onTap: () => pick(StudentShortcut.edit)),
        if (enrollment == null)
          AppRow(
              icon: PhosphorIcons.graduation_cap,
              title: 'Matricular',
              subtitle: 'Hoje sem turma',
              onTap: () => pick(_QuickAction.enroll))
        else
          AppRow(
              icon: PhosphorIcons.swap,
              title: 'Trocar de turma',
              subtitle: 'Hoje no ${enrollment.classInfo.name}',
              onTap: () => pick(_QuickAction.changeClass)),
        if (can.preEnroll &&
            enrollment != null &&
            (next == null ||
                next.offered &&
                    next.state != PreEnrollmentState.noCurrentEnrollment))
          AppRow(
              icon: PhosphorIcons.graduation_cap,
              title: next == null
                  ? 'Pré-matricular para o próximo ano'
                  : next.approved
                      ? 'Pré-matrícula ${next.targetYear}'
                      : 'Pré-matricular para ${next.targetYear}',
              subtitle: next == null ? null : preEnrollmentLabel(next),
              onTap: () => pick(_QuickAction.preEnroll)),
        if (can.portalAccess)
          AppRow(
              icon: PhosphorIcons.key,
              title: 'Acesso temporário ao portal',
              subtitle: 'Para o responsável',
              onTap: () => pick(_QuickAction.portal)),
        if (enrollment != null)
          AppRow(
              icon: PhosphorIcons.sign_out,
              title: 'Desmatricular',
              destructive: true,
              onTap: () => pick(_QuickAction.unenroll)),
      ]) ...[
        Divider(height: 1, thickness: 1, color: AppColors.of(context).divider),
        row,
      ],
    ]);
  }
}

/// "Sem pré-matrícula", "Vaga no 9º ano A"…
String preEnrollmentLabel(PreEnrollment next) => switch (next.state) {
      PreEnrollmentState.approved => 'Vaga no ${next.target?.name ?? ''}',
      PreEnrollmentState.approvedWithoutClass => 'Aprovada, turma a definir',
      PreEnrollmentState.pending => 'Pedido dos pais em análise',
      _ => 'Sem pré-matrícula',
    };

class _Tile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _Tile({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Semantics(
      button: true,
      child: Material(
        color: c.greenTile,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 76),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 24, color: c.green),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label,
                        maxLines: 1,
                        style: appText(13, c.onGreenSoft,
                            weight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

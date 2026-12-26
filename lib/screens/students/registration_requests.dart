import 'package:academyhub_mobile/model/registration_request_model.dart';
import 'package:academyhub_mobile/providers/auth_provider.dart';
import 'package:academyhub_mobile/services/registration_request_service.dart';
import 'package:academyhub_mobile/util/br_format.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

/// Pedido de matrícula na aba Solicitações.
class RegistrationRequestCard extends StatelessWidget {
  final RegistrationRequest request;
  final VoidCallback onReview;
  const RegistrationRequestCard(
      {super.key, required this.request, required this.onReview});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final guardian = request.tutorData?['fullName']?.toString() ?? '';
    return AppCard(
      onTap: onReview,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(requestStudentName(request),
            style: appText(16, c.text, weight: FontWeight.w600)),
        const SizedBox(height: 2),
        Text(
            guardian.isEmpty
                ? 'O próprio aluno é o responsável'
                : 'Responsável: $guardian',
            style: appText(13.5, c.textMid)),
        Text(
            'Enviado em ${DateFormat("dd/MM 'às' HH:mm").format(request.createdAt.toLocal())}',
            style: appText(13.5, c.textSoft)),
        const SizedBox(height: 12),
        AppButton('Revisar pedido',
            kind: AppButtonKind.outlined,
            compact: true,
            expand: true,
            onPressed: onReview),
      ]),
    );
  }
}

String requestStudentName(RegistrationRequest request) {
  final name = request.studentData['fullName']?.toString().trim() ?? '';
  return name.isEmpty ? 'Sem nome' : name;
}

enum RequestDecision { approved, rejected }

/// Dados do pedido em tela cheia, com aprovar e recusar.
class RegistrationRequestPage extends StatefulWidget {
  final RegistrationRequest request;
  const RegistrationRequestPage({super.key, required this.request});

  @override
  State<RegistrationRequestPage> createState() =>
      _RegistrationRequestPageState();
}

class _RegistrationRequestPageState extends State<RegistrationRequestPage> {
  final _service = RegistrationRequestService();
  RequestDecision? _running;

  Future<void> _decide(RequestDecision decision) async {
    final name = requestStudentName(widget.request);
    final approving = decision == RequestDecision.approved;
    final confirmed = await confirmAction(
      context,
      title: approving ? 'Aprovar o pedido?' : 'Recusar o pedido?',
      message: approving
          ? '$name será cadastrado como aluno, com o responsável informado. '
              'Depois é só escolher a turma na ficha.'
          : 'O pedido de $name sai da lista e o aluno não é cadastrado.',
      confirm: approving ? 'Aprovar pedido' : 'Recusar pedido',
      destructive: !approving,
    );
    if (!confirmed || !mounted) return;
    setState(() => _running = decision);
    final token = context.read<AuthProvider>().token!;
    try {
      approving
          ? await _service.approveRequest(token, widget.request.id)
          : await _service.rejectRequest(
              token, widget.request.id, 'Rejeitado pelo gestor');
      if (mounted) Navigator.of(context).pop(decision);
    } catch (error) {
      if (!mounted) return;
      setState(() => _running = null);
      showAppError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    final student = request.studentData;
    final tutor = request.tutorData;
    final address = _map(student['address']);
    final health = _map(student['healthInfo']);
    final busy = _running != null;
    return AppPage(
      title: requestStudentName(request),
      subtitle:
          'Pedido de ${DateFormat("dd/MM/yyyy 'às' HH:mm").format(request.createdAt.toLocal())}',
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _section('Dados do aluno', {
          'Nascimento': _date(student['birthDate']),
          'CPF': formatCpf(student['cpf']?.toString()),
          'RG': student['rg'],
          'Gênero': student['gender'],
          'Nacionalidade': student['nationality'],
          'Celular': student['phoneNumber'],
          'E-mail': student['email'],
        }),
        if (tutor == null)
          const Padding(
            padding: EdgeInsets.only(bottom: 14),
            child: AppNotice('O próprio aluno é o responsável financeiro',
                tone: AppTone.neutral),
          )
        else
          _section('Responsável', {
            'Nome': tutor['fullName'],
            'Parentesco': tutor['relationship'],
            'CPF': formatCpf(tutor['cpf']?.toString()),
            'Celular': tutor['phoneNumber'],
            'E-mail': tutor['email'],
          }),
        _section('Saúde', {
          'Problema de saúde':
              _health(health, 'hasHealthProblem', 'healthProblemDetails'),
          'Medicamento':
              _health(health, 'takesMedication', 'medicationDetails'),
          'Alergia': _health(health, 'hasAllergy', 'allergyDetails'),
          'Deficiência': _health(health, 'hasDisability', 'disabilityDetails'),
          'Em caso de febre': health['feverMedication'],
          'Alimentação': health['foodObservations'],
        }),
        _section('Endereço', {
          'Rua': address['street'],
          'Número': address['number'],
          'Bairro': address['neighborhood'],
          'Cidade': [address['city'], address['state']]
              .where((part) => '${part ?? ''}'.trim().isNotEmpty)
              .join('/'),
          'CEP': address['cep'] ?? address['zipCode'],
        }),
      ]),
      bottom: Row(children: [
        Expanded(
          child: AppButton('Recusar',
              kind: AppButtonKind.dangerOutlined,
              expand: true,
              loading: _running == RequestDecision.rejected,
              onPressed: busy ? null : () => _decide(RequestDecision.rejected)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: AppButton('Aprovar',
              expand: true,
              loading: _running == RequestDecision.approved,
              onPressed: busy ? null : () => _decide(RequestDecision.approved)),
        ),
      ]),
    );
  }

  Widget _section(String title, Map<String, dynamic> rows) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: AppCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: appTitle(19, AppColors.of(context).text)),
            const SizedBox(height: 6),
            for (final MapEntry(:key, :value) in rows.entries)
              AppFact(key, value?.toString()),
          ]),
        ),
      );

  static Map<String, dynamic> _map(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : const {};

  static String? _date(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    return date == null ? null : DateFormat('dd/MM/yyyy').format(date);
  }

  static String _health(
      Map<String, dynamic> health, String flag, String details) {
    if (health[flag] != true) return 'Não';
    final text = health[details]?.toString().trim() ?? '';
    return text.isEmpty ? 'Sim' : 'Sim: $text';
  }
}

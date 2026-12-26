import 'dart:convert';

import 'package:academyhub_mobile/model/fiscal_document_model.dart';
import 'package:academyhub_mobile/screens/students/flows/ask_reason.dart';
import 'package:academyhub_mobile/screens/students/flows/guardian_form_page.dart';
import 'package:academyhub_mobile/screens/students/flows/issue_note_page.dart';
import 'package:academyhub_mobile/screens/students/flows/pdf_page.dart';
import 'package:academyhub_mobile/screens/students/flows/student_form_page.dart';
import 'package:academyhub_mobile/screens/students/student_file.dart';
import 'package:academyhub_mobile/util/br_format.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

AppTone noteTone(FiscalDocumentStatus status) => switch (status) {
      FiscalDocumentStatus.issued => AppTone.green,
      FiscalDocumentStatus.processing => AppTone.amber,
      FiscalDocumentStatus.rejected => AppTone.red,
      FiscalDocumentStatus.canceled => AppTone.neutral,
    };

String noteFileName(FiscalDocument note) =>
    'nfse-${note.number ?? note.id}-${note.competence}';

/// Notas que têm XML guardado.
bool noteHasXml(FiscalDocument note) =>
    note.status == FiscalDocumentStatus.issued ||
    note.status == FiscalDocumentStatus.canceled;

/// O PDF vem da API nas notas do emissor nacional; nas outras, de um link.
bool noteHasPdf(FiscalDocument note) =>
    note.provider == 'national' && noteHasXml(note) ||
    (note.pdfUrl ?? '').isNotEmpty;

enum _Action { pdf, xml, copy, consult, fix, retry, cancel }

/// Detalhes da nota e as ações que a situação dela permite.
Future<void> openNote(
    BuildContext context, StudentFile file, FiscalDocument note) async {
  final action = await showAppSheet<_Action>(
    context,
    title: competenceName(note.competence),
    subtitle: note.number == null
        ? 'Nota ${note.status.label.toLowerCase()}'
        : 'Nota nº ${note.number} · ${note.status.label.toLowerCase()}',
    padding: const EdgeInsets.only(bottom: 12),
    builder: (context) => _NoteDetails(file: file, note: note),
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case _Action.pdf:
      await openNotePdf(context, file, note);
    case _Action.xml:
      await _guarded(context, file, () async {
        final xml =
            await file.fiscalService.getXml(token: file.token, id: note.id);
        if (context.mounted) {
          await saveFile(
              context, utf8.encode(xml), '${noteFileName(note)}.xml');
        }
      });
    case _Action.copy:
      await Clipboard.setData(ClipboardData(text: note.verificationCode!));
      if (context.mounted) showAppMessage(context, 'Código copiado.');
    case _Action.consult:
      await _consult(context, file, note);
    case _Action.fix:
      await fixAndRetry(context, file, note);
    case _Action.retry:
      await _retry(context, file, note);
    case _Action.cancel:
      await _cancel(context, file, note);
  }
}

Future<void> _guarded(BuildContext context, StudentFile file,
    Future<void> Function() task) async {
  final close = showAppProgress(context);
  try {
    await task();
  } catch (error) {
    // A ação pode ter valido mesmo sem resposta: mostra a situação de agora.
    file.loadNotes();
    if (context.mounted) showAppError(context, error);
  } finally {
    close();
  }
}

Future<void> openNotePdf(
    BuildContext context, StudentFile file, FiscalDocument note) async {
  if (note.provider != 'national') {
    final url = Uri.tryParse(note.pdfUrl ?? '');
    final opened = url != null &&
        await launchUrl(url, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      showAppMessage(context, 'Não foi possível abrir o PDF desta nota.',
          error: true);
    }
    return;
  }
  Uint8List? bytes;
  await _guarded(context, file, () async {
    bytes = await file.fiscalService.getPdf(token: file.token, id: note.id);
  });
  if (bytes == null || !context.mounted) return;
  await openAppPage<void>(
      context,
      PdfPage(
          bytes: bytes!,
          fileName: '${noteFileName(note)}.pdf',
          title: 'Nota nº ${note.number ?? ''}'.trim(),
          subtitle: competenceName(note.competence)));
}

Future<void> _consult(
    BuildContext context, StudentFile file, FiscalDocument note) async {
  FiscalDocument? now;
  await _guarded(context, file, () async {
    now = await file.fiscalService.getById(token: file.token, id: note.id);
    await file.loadNotes();
  });
  if (now == null || !context.mounted) return;
  if (now!.status != FiscalDocumentStatus.processing) {
    _tell(context, now!);
    return;
  }
  if (now!.provider != 'national') {
    showAppMessage(
        context, 'A prefeitura ainda não respondeu. Consulte mais tarde.');
    return;
  }
  final confirmed = await confirmAction(context,
      title: 'A nota ainda está sem resposta',
      message: 'Quer conferir com a Receita agora? Se a nota já foi '
          'autorizada, ela é aproveitada. Se o envio não chegou, ele é '
          'refeito, sem duplicar.',
      confirm: 'Conferir agora',
      cancel: 'Esperar');
  if (confirmed && context.mounted) await _resend(context, file, note);
}

/// Corrige quem recebe a nota e, com o cadastro salvo, envia de novo.
Future<void> fixAndRetry(
    BuildContext context, StudentFile file, FiscalDocument note) async {
  final taker = note.taker;
  final tutors = file.student.tutors;
  final link = taker?.type == 'student'
      ? null
      : tutors
              .where((item) =>
                  item.tutorInfo.id == note.tutorId ||
                  item.tutorInfo.fullName == taker?.name)
              .firstOrNull ??
          tutors
              .where(
                  (item) => item.tutorInfo.id == file.student.financialTutorId)
              .firstOrNull;
  if (link != null) {
    if (!await openGuardianForm(context, file, link: link)) return;
  } else {
    final before = file.student;
    await openStudentForm(context, file, StudentFormSection.address);
    if (identical(before, file.student)) return;
  }
  if (context.mounted) await _retry(context, file, note);
}

Future<void> _retry(
    BuildContext context, StudentFile file, FiscalDocument note) async {
  final confirmed = await confirmAction(context,
      title: 'Emitir a nota de novo?',
      message: 'A nota de ${competenceName(note.competence)}, de '
          '${formatCents(note.amountCents)}, vai para '
          '${note.isTest ? 'o ambiente de testes' : 'a prefeitura'} com '
          'os dados atuais do cadastro.',
      confirm: 'Emitir de novo',
      cancel: 'Agora não');
  if (confirmed && context.mounted) await _resend(context, file, note);
}

Future<void> _resend(
        BuildContext context, StudentFile file, FiscalDocument note) =>
    _guarded(context, file, () async {
      final result =
          await file.fiscalService.retry(token: file.token, id: note.id);
      await file.loadNotes();
      if (context.mounted) _tell(context, result);
    });

void _tell(BuildContext context, FiscalDocument note) => showAppMessage(
    context,
    switch (note.status) {
      FiscalDocumentStatus.issued =>
        'Nota ${note.number == null ? '' : 'nº ${note.number} '}emitida.',
      FiscalDocumentStatus.processing =>
        'Nota enviada. Esperando a resposta da prefeitura.',
      FiscalDocumentStatus.rejected =>
        'Nota recusada: ${note.rejectionMessage ?? 'sem motivo informado.'}',
      FiscalDocumentStatus.canceled => 'Esta nota está cancelada.',
    },
    error: note.status == FiscalDocumentStatus.rejected);

Future<void> _cancel(
    BuildContext context, StudentFile file, FiscalDocument note) async {
  final code = await pickOption<int>(context,
      title: 'Por que cancelar a nota?',
      options: const [
        AppOption(1, 'Erro na emissão', 'Valor, mês ou tomador errado'),
        AppOption(2, 'Serviço não prestado', 'O aluno não teve a aula do mês'),
        AppOption(9, 'Outro motivo'),
      ]);
  if (code == null || !context.mounted) return;
  final reason = await askReason(context,
      title: 'Cancelar nota${note.number == null ? '' : ' nº ${note.number}'}',
      text: 'A nota perde o valor fiscal na prefeitura e não dá para desfazer. '
          'Depois, a cobrança pode receber uma nota nova.',
      hint: 'Conte o que aconteceu',
      minLength: 15,
      confirm: 'Cancelar nota');
  if (reason == null || !context.mounted) return;
  await _guarded(context, file, () async {
    await file.fiscalService.cancel(
        token: file.token, id: note.id, reason: reason, reasonCode: code);
    await file.loadNotes();
    if (context.mounted) showAppMessage(context, 'Nota cancelada.');
  });
}

class _NoteDetails extends StatelessWidget {
  final StudentFile file;
  final FiscalDocument note;
  const _NoteDetails({required this.file, required this.note});

  static String _moment(DateTime? at) {
    if (at == null) return '';
    final time = at.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${formatDay(time)} às ${two(time.hour)}:${two(time.minute)}';
  }

  /// "Mariana Souza (mãe), pelo WhatsApp".
  String get _request {
    final type = fiscalRequesterLabels[note.requesterType] ?? 'Responsável';
    final who = (note.requesterName ?? '').isEmpty
        ? type
        : '${note.requesterName} (${type.toLowerCase()})';
    final how = switch (note.channel) {
      'counter' => 'no balcão',
      'whatsapp' => 'pelo WhatsApp',
      'email' => 'por e-mail',
      'app' => 'pelo app',
      'phone' => 'por telefone',
      _ => '',
    };
    return how.isEmpty ? who : '$who, $how';
  }

  String get _delivery {
    if (note.deliveryChannels.isEmpty) return 'Não pedido';
    final channels = note.deliveryChannels
        .map((channel) => fiscalChannelLabels[channel] ?? channel)
        .join(' e ');
    return note.deliveryStatus == 'sent' ? channels : '$channels (pendente)';
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final status = note.status;
    final taker = note.taker;
    final code = note.verificationCode ?? '';

    Widget row(IconData icon, String title, _Action action,
            {String? subtitle, bool destructive = false}) =>
        AppRow(
            icon: icon,
            title: title,
            subtitle: subtitle,
            horizontal: 20,
            destructive: destructive,
            onTap: () => Navigator.of(context).pop(action));

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (note.isTest)
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: AppNotice('Ambiente de testes',
                  text: 'Esta nota não tem valor fiscal.'),
            ),
          if (status == FiscalDocumentStatus.rejected)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppNotice('Nota recusada',
                  tone: AppTone.red,
                  text: note.rejectionMessage ?? 'Sem motivo informado.'),
            ),
          AppFact('Valor', formatCents(note.amountCents)),
          if (taker != null)
            AppFact(
                'Tomador',
                [
                  taker.name,
                  if ((taker.cpf ?? '').isNotEmpty)
                    'CPF ${taker.cpf!.replaceAll('*', '•')}',
                ].join('\n')),
          AppFact('Pedida por', _request),
          AppFact('Envio ao responsável', _delivery),
          if (code.isNotEmpty) AppFact('Código de verificação', code),
          if ((note.note ?? '').isNotEmpty)
            AppFact('Observação interna', note.note!),
          if (status == FiscalDocumentStatus.canceled &&
              (note.cancellationReason ?? '').isNotEmpty)
            AppFact('Motivo do cancelamento', note.cancellationReason!),
        ]),
      ),
      if (status == FiscalDocumentStatus.rejected) ...[
        row(PhosphorIcons.pencil_simple, 'Corrigir cadastro e reemitir',
            _Action.fix),
        row(PhosphorIcons.arrow_clockwise, 'Reemitir com o cadastro atual',
            _Action.retry),
      ],
      if (status == FiscalDocumentStatus.processing)
        row(PhosphorIcons.arrow_clockwise, 'Consultar situação',
            _Action.consult),
      if (noteHasPdf(note))
        row(PhosphorIcons.file_pdf, 'Ver PDF', _Action.pdf,
            subtitle: 'Baixar ou compartilhar'),
      if (noteHasXml(note))
        row(PhosphorIcons.file_code, 'Baixar XML', _Action.xml),
      if (code.isNotEmpty)
        row(PhosphorIcons.copy, 'Copiar código de verificação', _Action.copy),
      if (status == FiscalDocumentStatus.issued && file.can.manageFinance)
        row(PhosphorIcons.prohibit, 'Cancelar nota', _Action.cancel,
            destructive: true),
      if (note.events.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const AppSectionTitle('Andamento'),
            for (final event in note.events)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Icon(PhosphorIcons.circle_fill,
                            size: 8,
                            color: event.type == 'rejected' ? c.red : c.green),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text.rich(TextSpan(children: [
                          TextSpan(
                              text: event.label,
                              style: appText(14.5, c.text,
                                  weight: FontWeight.w600)),
                          TextSpan(
                              text: [
                                '',
                                _moment(event.at),
                                if ((event.actorName ?? '').isNotEmpty)
                                  event.actorName!,
                              ].join(' · '),
                              style: appText(13.5, c.textSoft)),
                        ])),
                      ),
                    ]),
              ),
          ]),
        ),
    ]);
  }
}

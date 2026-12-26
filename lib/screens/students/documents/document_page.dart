import 'dart:typed_data';

import 'package:academyhub_mobile/model/official_document_models.dart';
import 'package:academyhub_mobile/screens/students/documents/document_drafts.dart';
import 'package:academyhub_mobile/screens/students/flows/pdf_page.dart';
import 'package:academyhub_mobile/screens/students/student_file.dart';
import 'package:academyhub_mobile/services/fiscal_service.dart';
import 'package:academyhub_mobile/util/api_error.dart';
import 'package:academyhub_mobile/util/br_format.dart';
import 'package:academyhub_mobile/util/overdue_invoices.dart';
import 'package:academyhub_mobile/util/student_invoices.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';

/// Gera o documento, mostra a prévia, assina e publica, tudo na mesma tela.
class DocumentPage extends StatefulWidget {
  final StudentFile file;
  final String type;
  final Future<DocumentDraft> Function() build;

  /// Pedido que este documento atende.
  final OfficialDocumentRequestModel? request;

  const DocumentPage(
      {super.key,
      required this.file,
      required this.type,
      required this.build,
      this.request});

  @override
  State<DocumentPage> createState() => _DocumentPageState();
}

class _DocumentPageState extends State<DocumentPage> {
  DocumentDraft? _draft;
  Object? _error;

  /// Preenchidos depois de assinar.
  OfficialDocumentModel? _signed;
  Uint8List? _signedBytes;

  String get _title => OfficialStudentDocumentTypes.label(widget.type);

  @override
  void initState() {
    super.initState();
    _generate();
  }

  Future<void> _generate() async {
    setState(() => _error = null);
    try {
      final draft = await widget.build();
      if (mounted) setState(() => _draft = draft);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _sign(BuildContext context) async {
    final draft = _draft!;
    final file = widget.file;
    String? owner;
    DateTime? validUntil;
    try {
      final certificate =
          (await FiscalService().getConfig(file.token)).certificate;
      owner = certificate?.subject;
      validUntil = certificate?.validUntil;
      if (validUntil == null) {
        if (context.mounted) await _explainMissing(context, draft);
        return;
      }
    } catch (_) {
      // Sem acesso à configuração: o servidor confere na hora de assinar.
    }
    if (!context.mounted) return;
    final confirmed = await confirmAction(context,
        title: 'Assinar documento?',
        message: [
          '$_title de ${file.student.fullName} será assinado com o '
              'certificado digital da escola e guardado em Documentos.',
          [
            if ((owner ?? '').isNotEmpty) 'Certificado: $owner.',
            if (validUntil != null) 'Válido até ${formatDay(validUntil)}.',
          ].join(' '),
          'Os responsáveis só veem depois que você publicar.',
        ].where((part) => part.isNotEmpty).join('\n\n'),
        confirm: 'Assinar documento');
    if (!confirmed || !context.mounted) return;

    final request = widget.request;
    try {
      if (request?.status == OfficialDocumentRequestStatuses.approved) {
        await file.documents.updateRequestStatus(
            token: file.token,
            requestId: request!.id,
            status: OfficialDocumentRequestStatuses.awaitingSignature,
            notes: 'Documento enviado para assinatura com o certificado da '
                'escola.');
      }
      final document = await file.documents.signWithSchoolCertificate(
        token: file.token,
        payload: {
          'studentId': file.studentId,
          'documentType': widget.type,
          if (request != null) 'requestId': request.id,
          if (documentGuardianIds(file).isNotEmpty)
            'guardianIds': documentGuardianIds(file),
          'signatureReason': 'Assinatura digital do documento $_title do aluno '
              '${file.student.fullName}.',
        },
        fileBytes: draft.bytes,
        fileName: draft.fileName,
      );
      final signed = await file.documents
          .downloadSchoolFile(token: file.token, documentId: document.id);
      if (!mounted) return;
      setState(() {
        _signed = document;
        _signedBytes = signed.bytes;
      });
      if (context.mounted) showAppMessage(context, 'Documento assinado.');
    } catch (error) {
      if (!context.mounted) return;
      final code = error is ApiFailure ? error.code : null;
      if (code == 'SCHOOL_CERTIFICATE_MISSING' ||
          code == 'SCHOOL_CERTIFICATE_EXPIRED') {
        await _explainMissing(context, draft,
            expired: code == 'SCHOOL_CERTIFICATE_EXPIRED');
      } else {
        showAppError(context, error);
      }
    }
  }

  /// Sem certificado A1, diz o que falta e oferece o arquivo sem assinatura.
  Future<void> _explainMissing(BuildContext context, DocumentDraft draft,
      {bool expired = false}) async {
    final c = AppColors.of(context);
    final download = await showAppSheet<bool>(
      context,
      title: expired
          ? 'O certificado da escola venceu'
          : 'Falta o certificado digital da escola',
      builder: (context) => Text(
          'Para assinar, a direção precisa enviar o certificado A1 (.pfx) '
          '${expired ? 'novo ' : ''}em Configurações, Nota fiscal. É o mesmo '
          'usado para emitir as notas.\n\nEnquanto isso, você pode baixar o '
          'documento sem assinatura e assinar no papel.',
          style: appText(15, c.textMid, height: 1.45)),
      footer: (context) => AppButton('Baixar sem assinatura',
          icon: PhosphorIcons.download_simple,
          expand: true,
          onPressed: () => Navigator.of(context).pop(true)),
    );
    if (download == true && context.mounted) {
      await saveFile(context, draft.bytes, draft.fileName);
    }
  }

  Future<void> _publish(BuildContext context) async {
    final published = await publishDocument(context, widget.file, _signed!);
    if (published != null && mounted) {
      setState(() => _signed = published);
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    final name = widget.file.student.fullName;
    if (draft == null) {
      return AppPage(
        title: _title,
        subtitle: name,
        scroll: false,
        body: _error == null
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: AppSkeletonList(count: 1, height: 420),
              )
            : _failure(context, _error!),
      );
    }
    final signed = _signed;
    final published = signed?.status == OfficialDocumentStatuses.published;
    return PdfPage(
      key: ValueKey(signed?.id),
      bytes: _signedBytes ?? draft.bytes,
      fileName: draft.fileName,
      title: _title,
      subtitle: name,
      notice: signed == null
          ? null
          : AppNotice(
              published
                  ? 'Assinado e publicado no app'
                  : 'Assinado e guardado em Documentos',
              tone: AppTone.green,
              icon: PhosphorIcons.check_circle),
      actionLabel: signed == null
          ? 'Assinar documento'
          : published
              ? null
              : 'Publicar no app',
      actionIcon: signed == null
          ? PhosphorIcons.pen_nib
          : PhosphorIcons.paper_plane_tilt,
      action: signed == null
          ? widget.file.can.issueNotes
              ? _sign
              : null
          : published
              ? null
              : _publish,
    );
  }

  Widget _failure(BuildContext context, Object error) {
    final c = AppColors.of(context);
    if (error is OverdueInvoicesException) {
      return ListView(padding: const EdgeInsets.all(16), children: [
        AppNotice('O Nada Consta não pode sair',
            tone: AppTone.red, text: '$error'),
        const SizedBox(height: 16),
        AppRows([
          for (final invoice in error.invoices)
            AppRow(
              title: invoiceTitle(invoice),
              subtitle: invoiceDetail(invoice),
              trailing: Text(formatCents(invoice.value),
                  style: appText(15, c.text, weight: FontWeight.w700)),
            ),
        ]),
        const SizedBox(height: 16),
        AppButton('Conferir de novo',
            kind: AppButtonKind.outlined, onPressed: _generate),
      ]);
    }
    if (error is DocumentBlockedException) {
      return AppStateView(
          icon: PhosphorIcons.file_text,
          title: 'Este documento ainda não pode sair',
          text: '$error',
          action: 'Tentar de novo',
          onAction: _generate);
    }
    return AppStateView.error(error, onRetry: _generate);
  }
}

/// Responsáveis que recebem o documento quando ele é publicado.
List<String> documentGuardianIds(StudentFile file) => {
      file.student.financialTutorId?.trim() ?? '',
      for (final link in file.student.tutors) link.tutorInfo.id.trim(),
    }.where((id) => id.isNotEmpty).toList();

/// Quem vê o documento no app. Nulo quando a pessoa desiste.
Future<({bool guardian, bool student})?> _pickAudience(BuildContext context,
    {required String title,
    required bool guardian,
    required bool student,
    required String confirm,
    required bool allowNobody}) {
  var toGuardian = guardian;
  var toStudent = student;
  final changed = ValueNotifier(0);
  return showAppSheet<({bool guardian, bool student})>(
    context,
    title: title,
    builder: (context) => ValueListenableBuilder(
      valueListenable: changed,
      builder: (context, _, __) => Column(children: [
        AppSwitch('Responsáveis',
            help: 'Aparece no app dos responsáveis vinculados ao aluno.',
            value: toGuardian, onChanged: (value) {
          toGuardian = value;
          changed.value++;
        }),
        AppSwitch('Aluno',
            help: 'Aparece no app do próprio aluno.',
            value: toStudent, onChanged: (value) {
          toStudent = value;
          changed.value++;
        }),
      ]),
    ),
    footer: (context) => ValueListenableBuilder(
      valueListenable: changed,
      builder: (context, _, __) => AppButton(confirm,
          expand: true,
          onPressed: toGuardian || toStudent || allowNobody
              ? () => Navigator.of(context)
                  .pop((guardian: toGuardian, student: toStudent))
              : null),
    ),
  );
}

/// Publica no app para quem a pessoa escolher, com confirmação.
Future<OfficialDocumentModel?> publishDocument(BuildContext context,
    StudentFile file, OfficialDocumentModel document) async {
  final audience = await _pickAudience(context,
      title: 'Quem vai ver no app?',
      guardian: true,
      student: document.isVisibleToStudent,
      confirm: 'Continuar',
      allowNobody: false);
  if (audience == null || !context.mounted) return null;
  final who = [
    if (audience.guardian) 'os responsáveis',
    if (audience.student) 'o aluno',
  ].join(' e ');
  final confirmed = await confirmAction(context,
      title: 'Publicar no app?',
      message: '${OfficialStudentDocumentTypes.label(document.documentType)}: '
          '$who ${audience.guardian ? 'vão' : 'vai'} poder ver e baixar no app. '
          'Você pode esconder ou cancelar depois.',
      confirm: 'Publicar no app');
  if (!confirmed || !context.mounted) return null;
  try {
    final result = await file.documents.publishDocument(
        token: file.token,
        documentId: document.id,
        isVisibleToGuardian: audience.guardian,
        isVisibleToStudent: audience.student);
    if (context.mounted) showAppMessage(context, 'Publicado no app.');
    return result;
  } catch (error) {
    if (context.mounted) showAppError(context, error);
    return null;
  }
}

/// Muda quem vê um documento já publicado.
Future<void> changeAudience(BuildContext context, StudentFile file,
    OfficialDocumentModel document) async {
  final audience = await _pickAudience(context,
      title: 'Quem vê no app',
      guardian: document.isVisibleToGuardian,
      student: document.isVisibleToStudent,
      confirm: 'Salvar',
      allowNobody: true);
  if (audience == null || !context.mounted) return;
  try {
    await file.documents.updateDocumentVisibility(
        token: file.token,
        documentId: document.id,
        isVisibleToGuardian: audience.guardian,
        isVisibleToStudent: audience.student);
    if (context.mounted) {
      showAppMessage(
          context,
          audience.guardian || audience.student
              ? 'Pronto. A mudança já vale no app.'
              : 'Pronto. Ninguém vê este documento no app.');
    }
  } catch (error) {
    if (context.mounted) showAppError(context, error);
  }
}

/// Abre o PDF assinado, com baixar e compartilhar.
Future<void> openSignedDocument(BuildContext context, StudentFile file,
    OfficialDocumentModel document) async {
  await openAppPage<void>(
      context, _SignedDocumentPage(file: file, document: document));
}

class _SignedDocumentPage extends StatefulWidget {
  final StudentFile file;
  final OfficialDocumentModel document;
  const _SignedDocumentPage({required this.file, required this.document});

  @override
  State<_SignedDocumentPage> createState() => _SignedDocumentPageState();
}

class _SignedDocumentPageState extends State<_SignedDocumentPage> {
  Uint8List? _bytes;
  String _name = '';
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final file = await widget.file.documents.downloadSchoolFile(
          token: widget.file.token, documentId: widget.document.id);
      if (!mounted) return;
      setState(() {
        _bytes = file.bytes;
        _name = file.fileName;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title =
        OfficialStudentDocumentTypes.label(widget.document.documentType);
    final bytes = _bytes;
    if (bytes != null) {
      return PdfPage(
          bytes: bytes,
          fileName: _name,
          title: title,
          subtitle: widget.file.student.fullName);
    }
    return AppPage(
      title: title,
      subtitle: widget.file.student.fullName,
      scroll: false,
      body: _error == null
          ? const Padding(
              padding: EdgeInsets.all(16),
              child: AppSkeletonList(count: 1, height: 420))
          : AppStateView.error(_error!, onRetry: _load),
    );
  }
}

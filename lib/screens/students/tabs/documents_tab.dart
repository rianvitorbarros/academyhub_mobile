import 'package:academyhub_mobile/model/official_document_models.dart';
import 'package:academyhub_mobile/screens/students/documents/document_page.dart';
import 'package:academyhub_mobile/screens/students/documents/open_document.dart';
import 'package:academyhub_mobile/screens/students/documents/transcript_page.dart';
import 'package:academyhub_mobile/screens/students/flows/ask_reason.dart';
import 'package:academyhub_mobile/screens/students/flows/pdf_page.dart';
import 'package:academyhub_mobile/screens/students/student_file.dart';
import 'package:academyhub_mobile/screens/students/tabs/tab_view.dart';
import 'package:academyhub_mobile/services/app_files.dart';
import 'package:academyhub_mobile/util/br_format.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

/// Passo em que o pedido está, dos quatro que dependem da escola.
int requestStep(String status) => switch (status) {
      OfficialDocumentRequestStatuses.approved => 2,
      OfficialDocumentRequestStatuses.awaitingSignature => 3,
      OfficialDocumentRequestStatuses.signed => 4,
      _ => 1,
    };

String _requestLabel(String status) => switch (status) {
      OfficialDocumentRequestStatuses.requested ||
      OfficialDocumentRequestStatuses.underReview =>
        'Aprovar',
      OfficialDocumentRequestStatuses.approved => 'Gerar',
      OfficialDocumentRequestStatuses.awaitingSignature => 'Assinar',
      OfficialDocumentRequestStatuses.signed => 'Publicar',
      OfficialDocumentRequestStatuses.published => 'Publicado',
      OfficialDocumentRequestStatuses.downloaded => 'Entregue',
      OfficialDocumentRequestStatuses.rejected => 'Recusado',
      OfficialDocumentRequestStatuses.cancelled => 'Cancelado',
      _ => status,
    };

/// Pedidos, emissão dos nove tipos e documentos já emitidos.
class DocumentsTab extends StatefulWidget {
  final StudentFile file;
  const DocumentsTab({super.key, required this.file});

  @override
  State<DocumentsTab> createState() => _DocumentsTabState();
}

class _DocumentsTabState extends State<DocumentsTab> {
  /// Pedido ou documento com uma ação em andamento.
  String? _busy;
  bool _showOld = false;

  StudentFile get _file => widget.file;

  Future<void> _run(String id, Future<void> Function() task,
      [String? done]) async {
    if (_busy != null) return;
    setState(() => _busy = id);
    try {
      await task();
      if (mounted && done != null) showAppMessage(context, done);
    } catch (error) {
      if (mounted) showAppError(context, error);
    }
    if (mounted) setState(() => _busy = null);
  }

  // --------------------------------------------------------------- pedidos

  Future<void> _register() async {
    final reason = TextEditingController();
    final type = await showAppSheet<String>(
      context,
      title: 'Registrar pedido',
      subtitle: 'Para acompanhar um documento pedido na secretaria.',
      builder: (context) => _RegisterRequest(reason: reason),
    );
    final text = reason.text.trim();
    WidgetsBinding.instance.addPostFrameCallback((_) => reason.dispose());
    if (type == null || !mounted) return;
    final guardians = documentGuardianIds(_file);
    await _run(
        'new',
        () => _file.documents.createSchoolRequest(token: _file.token, payload: {
              'studentId': _file.studentId,
              'documentType': type,
              if (text.isNotEmpty) 'reason': text,
              if (guardians.isNotEmpty) 'targetGuardianIds': guardians,
            }),
        'Pedido registrado.');
  }

  Future<void> _advance(OfficialDocumentRequestModel request) async {
    if (request.status == OfficialDocumentRequestStatuses.signed) {
      final document = _file.documents.documents
          .where((item) =>
              item.requestId == request.id &&
              item.status == OfficialDocumentStatuses.signed)
          .firstOrNull;
      if (document == null) {
        showAppMessage(context,
            'O documento deste pedido não foi encontrado. Puxe a tela para atualizar.',
            error: true);
        return;
      }
      await publishDocument(context, _file, document);
      return;
    }
    var current = request;
    if (requestStep(request.status) == 1) {
      await _run(request.id, () async {
        await _file.documents
            .approveRequest(token: _file.token, requestId: request.id);
      });
      if (!mounted) return;
      current = _file.documents.requests
              .where((item) => item.id == request.id)
              .firstOrNull ??
          request;
      if (requestStep(current.status) == 1) return;
    }
    await openDocument(context, _file, current.documentType, request: current);
  }

  Future<void> _reject(OfficialDocumentRequestModel request) async {
    final reason = await askReason(context,
        title: 'Recusar pedido',
        text: 'Quem pediu vai ver o motivo no app.',
        hint: 'Falta entregar a certidão de nascimento…',
        confirm: 'Recusar pedido');
    if (reason == null) return;
    await _run(
        request.id,
        () => _file.documents.rejectRequest(
            token: _file.token, requestId: request.id, rejectionReason: reason),
        'Pedido recusado.');
  }

  Future<void> _cancelRequest(OfficialDocumentRequestModel request) async {
    final confirmed = await confirmAction(context,
        title: 'Cancelar este pedido?',
        message: 'O pedido de '
            '${OfficialStudentDocumentTypes.label(request.documentType)} é '
            'encerrado sem documento.',
        confirm: 'Cancelar pedido',
        destructive: true);
    if (!confirmed) return;
    await _run(
        request.id,
        () => _file.documents
            .cancelRequest(token: _file.token, requestId: request.id),
        'Pedido cancelado.');
  }

  // ------------------------------------------------------------ documentos

  Future<void> _openIssued(OfficialDocumentModel document) async {
    final active = document.status == OfficialDocumentStatuses.signed ||
        document.status == OfficialDocumentStatuses.published;
    final published = document.status == OfficialDocumentStatuses.published;
    final picked = await showAppSheet<String>(
      context,
      title: OfficialStudentDocumentTypes.label(document.documentType),
      subtitle: _documentDetail(document),
      padding: const EdgeInsets.only(bottom: 12),
      builder: (context) {
        void pick(String action) => Navigator.of(context).pop(action);
        return Column(children: [
          AppRow(
              icon: PhosphorIcons.file_pdf,
              title: 'Ver documento',
              onTap: () => pick('open')),
          AppRow(
              icon: PhosphorIcons.download_simple,
              title: 'Baixar',
              onTap: () => pick('save')),
          AppRow(
              icon: PhosphorIcons.share_network,
              title: 'Compartilhar',
              onTap: () => pick('share')),
          if (active && !published)
            AppRow(
                icon: PhosphorIcons.paper_plane_tilt,
                title: 'Publicar no app',
                onTap: () => pick('publish')),
          if (published)
            AppRow(
                icon: PhosphorIcons.eye,
                title: 'Quem vê no app',
                subtitle: _audience(document),
                onTap: () => pick('audience')),
          if (active) ...[
            AppRow(
                icon: PhosphorIcons.arrows_clockwise,
                title: 'Enviar nova versão',
                subtitle: 'Escolher um PDF já assinado',
                onTap: () => pick('replace')),
            AppRow(
                icon: PhosphorIcons.prohibit,
                title: 'Cancelar documento',
                destructive: true,
                onTap: () => pick('cancel')),
          ],
        ]);
      },
    );
    if (picked == null || !mounted) return;
    switch (picked) {
      case 'open':
        await openSignedDocument(context, _file, document);
      case 'save' || 'share':
        await _run(document.id, () async {
          final file = await _file.documents
              .downloadSchoolFile(token: _file.token, documentId: document.id);
          if (!mounted) return;
          picked == 'save'
              ? await saveFile(context, file.bytes, file.fileName)
              : await shareFile(
                  context, file.bytes, file.fileName, AppFiles.pdf);
        });
      case 'publish':
        await publishDocument(context, _file, document);
      case 'audience':
        await changeAudience(context, _file, document);
      case 'replace':
        await _replace(document);
      case 'cancel':
        await _cancelDocument(document);
    }
  }

  Future<void> _replace(OfficialDocumentModel document) async {
    final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        withData: true);
    final file = picked?.files.firstOrNull;
    final bytes = file?.bytes;
    if (file == null || !mounted) return;
    if (bytes == null ||
        bytes.length < 5 ||
        String.fromCharCodes(bytes.take(4)) != '%PDF') {
      showAppMessage(context, 'Este arquivo não é um PDF. Escolha outro.',
          error: true);
      return;
    }
    final confirmed = await confirmAction(context,
        title: 'Trocar por esta versão?',
        message: '${file.name} passa a valer no lugar da versão '
            '${document.version}, que fica guardada como substituída. Depois '
            'é preciso publicar a nova.',
        confirm: 'Trocar versão');
    if (!confirmed) return;
    await _run(
        document.id,
        () => _file.documents.replaceDocument(
            token: _file.token,
            documentId: document.id,
            payload: const {},
            fileBytes: bytes,
            fileName: file.name),
        'Nova versão guardada. Publique para aparecer no app.');
  }

  Future<void> _cancelDocument(OfficialDocumentModel document) async {
    final reason = await askReason(context,
        title: 'Cancelar documento',
        text: 'O documento deixa de valer e some do app. Não dá para desfazer.',
        hint: 'Saiu com a série errada…',
        confirm: 'Cancelar documento');
    if (reason == null) return;
    await _run(
        document.id,
        () => _file.documents.cancelDocument(
            token: _file.token, documentId: document.id, reason: reason),
        'Documento cancelado.');
  }

  static String _audience(OfficialDocumentModel document) => [
        if (document.isVisibleToGuardian) 'Responsáveis',
        if (document.isVisibleToStudent) 'Aluno',
      ].join(' e ').ifEmpty('Ninguém');

  static String _documentDetail(OfficialDocumentModel document) {
    final day = document.publishedAt ?? document.signedAt ?? document.createdAt;
    final when = day == null ? '' : ' em ${formatDay(day.toLocal())}';
    return [
      switch (document.status) {
        OfficialDocumentStatuses.signed => 'Assinado$when',
        OfficialDocumentStatuses.published => 'Publicado$when',
        OfficialDocumentStatuses.superseded => 'Substituído por outra versão',
        OfficialDocumentStatuses.cancelled => 'Cancelado',
        _ => 'Rascunho',
      },
      if (document.version > 1) 'versão ${document.version}',
    ].join(' · ');
  }

  // ------------------------------------------------------------------ tela

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: _file, builder: (context, _) => _tab(context));

  Widget _tab(BuildContext context) {
    final documents = _file.documents.documents;
    bool old(OfficialDocumentModel item) =>
        item.status == OfficialDocumentStatuses.superseded ||
        item.status == OfficialDocumentStatuses.cancelled;
    final issued = documents.where((item) => _showOld || !old(item)).toList();
    final hidden = documents.where(old).length;
    final closed = _file.documents.requests
        .where((item) => !_file.openRequests.contains(item))
        .toList();
    return TabScroll(onRefresh: _file.loadDocuments, children: [
      if (_file.documentsError != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: AppNotice('Pedidos e documentos não carregaram',
              tone: AppTone.red,
              text: '${_file.documentsError}',
              action: AppButton('Tentar de novo',
                  compact: true,
                  kind: AppButtonKind.outlined,
                  onPressed: _file.loadDocuments)),
        )
      else if (!_file.documentsReady)
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: AppSkeletonList(count: 1, height: 150),
        ),
      for (final request in _file.openRequests)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _RequestCard(
            request: request,
            studentName: _file.student.fullName,
            requester: _requester(request),
            busy: _busy == request.id,
            onAdvance: () => _advance(request),
            onReject: requestStep(request.status) == 1
                ? () => _reject(request)
                : null,
            onCancel: requestStep(request.status) > 1 &&
                    request.status != OfficialDocumentRequestStatuses.signed
                ? () => _cancelRequest(request)
                : null,
          ),
        ),
      const AppSectionTitle('Emitir documento'),
      AppRows([
        for (final type in _order)
          AppRow(
              title: OfficialStudentDocumentTypes.label(type),
              arrow: true,
              onTap: () => openDocument(context, _file, type)),
      ]),
      const SizedBox(height: 4),
      Wrap(spacing: 24, children: [
        AppButton('Editar notas e histórico',
            compact: true,
            kind: AppButtonKind.text,
            onPressed: () =>
                openAppPage<void>(context, TranscriptPage(file: _file))),
        AppButton('Registrar pedido',
            compact: true,
            kind: AppButtonKind.text,
            loading: _busy == 'new',
            onPressed: _register),
      ]),
      if (_file.documentsReady) ...[
        const AppSectionTitle('Documentos emitidos'),
        if (issued.isEmpty)
          AppCard(
            child: Text('Nenhum documento assinado ainda.',
                style: appText(14.5, AppColors.of(context).textSoft)),
          )
        else
          AppRows([
            for (final document in issued)
              AppRow(
                title:
                    OfficialStudentDocumentTypes.label(document.documentType),
                subtitle: _documentDetail(document),
                trailing: _busy == document.id
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : document.status == OfficialDocumentStatuses.signed
                        ? const AppPill('Publicar', tone: AppTone.amber)
                        : null,
                arrow: true,
                onTap: () => _openIssued(document),
              ),
          ]),
        if (hidden > 0)
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(
                _showOld
                    ? 'Esconder cancelados e substituídos'
                    : hidden == 1
                        ? 'Ver 1 cancelado ou substituído'
                        : 'Ver $hidden cancelados ou substituídos',
                compact: true,
                kind: AppButtonKind.text,
                onPressed: () => setState(() => _showOld = !_showOld)),
          ),
        if (closed.isNotEmpty) ...[
          const AppSectionTitle('Pedidos encerrados'),
          AppRows([
            for (final request in closed)
              AppRow(
                title: OfficialStudentDocumentTypes.label(request.documentType),
                subtitle: [
                  _requestLabel(request.status),
                  if (request.createdAt != null)
                    'pedido em ${formatDay(request.createdAt!.toLocal())}',
                  if ((request.rejectionReason ?? '').isNotEmpty)
                    request.rejectionReason!,
                ].join(' · '),
              ),
          ]),
        ],
      ],
    ]);
  }

  /// Os mais pedidos primeiro.
  static const _order = [
    OfficialStudentDocumentTypes.enrollmentConfirmation,
    OfficialStudentDocumentTypes.enrollmentStatus,
    OfficialStudentDocumentTypes.schoolAttendanceDeclaration,
    OfficialStudentDocumentTypes.schoolTranscript,
    OfficialStudentDocumentTypes.transferDeclaration,
    OfficialStudentDocumentTypes.nothingPending,
    OfficialStudentDocumentTypes.incomeTax,
    OfficialStudentDocumentTypes.paymentReceipt,
    OfficialStudentDocumentTypes.preEnrollmentDeclaration,
  ];

  /// "por Mariana pelo app", "pela escola".
  String _requester(OfficialDocumentRequestModel request) {
    if (request.requesterType == 'student') return 'pelo aluno no app';
    if (request.requesterType == 'guardian') {
      final name = _file.student.tutors
          .where((link) => link.tutorInfo.id == request.requesterId)
          .firstOrNull
          ?.tutorInfo
          .fullName
          .split(' ')
          .first;
      return name == null ? 'pelo responsável no app' : 'por $name pelo app';
    }
    return 'pela escola';
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

class _RequestCard extends StatelessWidget {
  final OfficialDocumentRequestModel request;
  final String studentName;
  final String requester;
  final bool busy;
  final VoidCallback onAdvance;
  final VoidCallback? onReject;
  final VoidCallback? onCancel;

  const _RequestCard(
      {required this.request,
      required this.studentName,
      required this.requester,
      required this.busy,
      required this.onAdvance,
      required this.onReject,
      required this.onCancel});

  static String _when(DateTime? date) {
    if (date == null) return '';
    final day = date.toLocal();
    final now = DateTime.now();
    final days = DateTime(now.year, now.month, now.day)
        .difference(DateTime(day.year, day.month, day.day))
        .inDays;
    return switch (days) {
      0 => ', hoje',
      1 => ', ontem',
      _ => ' em ${formatDay(day)}',
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final step = requestStep(request.status);
    final reason = [request.reason, request.purpose, request.notes]
        .map((text) => (text ?? '').trim())
        .where((text) => text.isNotEmpty)
        .firstOrNull;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
              child: Text('Pedido em andamento',
                  style: appText(13.5, c.textSoft))),
          AppPill(_requestLabel(request.status), tone: AppTone.amber),
        ]),
        const SizedBox(height: 4),
        Text(OfficialStudentDocumentTypes.label(request.documentType),
            style: appText(16.5, c.text, weight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(
            [
              'Pedido $requester${_when(request.createdAt)}.',
              if (reason != null)
                'Motivo: ${reason.endsWith('.') ? reason : '$reason.'}',
              'Etapa $step de 4.',
            ].join(' '),
            style: appText(14, c.textMid, height: 1.4)),
        const SizedBox(height: 14),
        Row(children: [
          if (onReject != null || onCancel != null) ...[
            AppButton(onReject != null ? 'Recusar' : 'Cancelar',
                kind: AppButtonKind.dangerOutlined,
                onPressed: busy ? null : onReject ?? onCancel),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: AppButton(
                switch (step) {
                  1 => 'Aprovar e gerar',
                  2 => 'Gerar documento',
                  3 => 'Assinar documento',
                  _ => 'Publicar no app',
                },
                expand: true,
                loading: busy,
                onPressed: onAdvance),
          ),
        ]),
      ]),
    );
  }
}

class _RegisterRequest extends StatefulWidget {
  final TextEditingController reason;
  const _RegisterRequest({required this.reason});

  @override
  State<_RegisterRequest> createState() => _RegisterRequestState();
}

class _RegisterRequestState extends State<_RegisterRequest> {
  String? _type;

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSelect<String>('Documento',
            value: _type,
            hint: 'Escolher documento',
            options: [
              for (final type in _DocumentsTabState._order)
                AppOption(type, OfficialStudentDocumentTypes.label(type)),
            ],
            onChanged: (value) => setState(() => _type = value)),
        AppField('Motivo (opcional)',
            controller: widget.reason,
            hint: 'Matrícula em outra escola, plano de saúde…',
            capitalization: TextCapitalization.sentences),
        AppButton('Registrar pedido',
            expand: true,
            onPressed:
                _type == null ? null : () => Navigator.of(context).pop(_type)),
      ]);
}

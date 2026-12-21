import 'package:academyhub_mobile/model/fiscal_model.dart';
import 'package:academyhub_mobile/providers/auth_provider.dart';
import 'package:academyhub_mobile/services/fiscal_service.dart';
import 'package:academyhub_mobile/widgets/fiscal/fiscal_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_phosphor_icons/flutter_phosphor_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart' as intl;
import 'package:provider/provider.dart';

/// Nota fiscal de uma cobranca paga: mostra a previa e emite, ou abre a nota
/// que ja existe para ela.
Future<void> showFiscalInvoiceSheet(
  BuildContext context, {
  required String studentId,
  required String invoiceId,
  FiscalService? service,
}) {
  return _open(context, _FiscalSheet(service: service ?? FiscalService(), studentId: studentId, invoiceId: invoiceId));
}

/// Detalhes e acoes (PDF, cancelar, reenviar) de uma nota.
Future<void> showFiscalDocumentSheet(BuildContext context, {required String documentId, FiscalService? service}) {
  return _open(context, _FiscalSheet(service: service ?? FiscalService(), documentId: documentId));
}

Future<void> _open(BuildContext context, Widget child) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => child,
  );
}

class _FiscalSheet extends StatefulWidget {
  final FiscalService service;
  final String? studentId;
  final String? invoiceId;
  final String? documentId;

  const _FiscalSheet({required this.service, this.studentId, this.invoiceId, this.documentId});

  @override
  State<_FiscalSheet> createState() => _FiscalSheetState();
}

class _FiscalSheetState extends State<_FiscalSheet> {
  FiscalPreview? _preview;
  FiscalDocument? _document;
  String? _error;
  bool _loading = true;
  bool _busy = false;
  bool _confirmedProduction = false;

  String get _token => Provider.of<AuthProvider>(context, listen: false).token ?? '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (widget.documentId != null) {
        _document = await widget.service.getById(_token, widget.documentId!);
      } else {
        final preview = await widget.service.preview(_token, studentId: widget.studentId!, invoiceIds: [widget.invoiceId!]);
        final existing = preview.existingDocumentId;
        if (existing != null) {
          _document = await widget.service.getById(_token, existing);
        } else {
          _preview = preview;
        }
      }
    } on FiscalApiException catch (e) {
      _error = e.message;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toast(String message, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message), backgroundColor: error ? FiscalColors.red : null));
  }

  Future<void> _issue() async {
    setState(() => _busy = true);
    try {
      final docs = await widget.service.issue(_token, studentId: widget.studentId!, invoiceIds: [widget.invoiceId!]);
      if (!mounted) return;
      setState(() {
        _document = docs.isNotEmpty ? docs.first : null;
        _preview = null;
      });
      final doc = _document;
      if (doc != null && doc.isIssued) HapticFeedback.mediumImpact();
    } on FiscalApiException catch (e) {
      if (mounted) _toast(e.reasons.isEmpty ? e.message : '${e.message}\n${e.reasons.join('\n')}', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _retry() async {
    final doc = _document;
    if (doc == null) return;
    setState(() => _busy = true);
    try {
      final updated = await widget.service.retry(_token, doc.id);
      if (mounted) setState(() => _document = updated);
    } on FiscalApiException catch (e) {
      if (mounted) _toast(e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    final doc = _document;
    if (doc == null) return;
    final result = await showDialog<_CancelRequest>(context: context, builder: (_) => const _CancelDialog());
    if (result == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final updated = await widget.service.cancel(_token, doc.id, reason: result.reason, reasonCode: result.code);
      if (mounted) {
        setState(() => _document = updated);
        _toast('Nota cancelada.');
      }
    } on FiscalApiException catch (e) {
      if (mounted) _toast(e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    Widget body;
    if (_loading) {
      body = const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()));
    } else if (_error != null) {
      body = Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            FiscalNotice(icon: PhosphorIcons.x_circle_fill, color: FiscalColors.red, title: _error!),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: _load, child: const Text('Tentar de novo')),
          ],
        ),
      );
    } else if (_document != null) {
      body = _buildDocument(_document!);
    } else {
      body = _buildPreview(_preview!);
    }
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SingleChildScrollView(child: body),
    );
  }

  // ── Previa ──

  Widget _buildPreview(FiscalPreview p) {
    final draft = p.documents.isNotEmpty ? p.documents.first : null;
    final blocking = <String>[
      if (p.schoolIssue != null) p.schoolIssue!.message,
      ...p.takerIssues.map((i) => i.message),
      ...p.invoiceIssues.map((i) => i.message),
    ];
    final needsConfirm = p.isProduction && !p.isSimulation;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Emitir nota fiscal', style: GoogleFonts.inter(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          FiscalEnvironmentBanner(environment: p.environment, provider: p.provider),
          const SizedBox(height: 16),
          _row(PhosphorIcons.user, 'Tomador',
              [p.takerName ?? 'Não definido', if (p.takerRelationship != null) p.takerRelationship!].join(' · '),
              detail: p.takerCpf == null ? null : 'CPF ${_maskCpf(p.takerCpf!)}'),
          if (draft != null) ...[
            _row(PhosphorIcons.calendar_blank, 'Competência', formatCompetence(draft.competence)),
            _row(PhosphorIcons.money, 'Valor da nota', formatCents(draft.amountCents),
                detail: [
                  if (draft.discountCents > 0) 'desconto de ${formatCents(draft.discountCents)}',
                  if (draft.lateFeesCents > 0) 'inclui ${formatCents(draft.lateFeesCents)} de juros/multa',
                ].join(' · ').ifEmpty(null)),
            const SizedBox(height: 8),
            Text('Texto da nota', style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w600, color: FiscalColors.slate)),
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.grey.withOpacity(0.08), borderRadius: BorderRadius.circular(10)),
              child: Text(draft.description, style: GoogleFonts.inter(fontSize: 13, height: 1.35)),
            ),
          ],
          if (p.warnings.isNotEmpty) ...[
            const SizedBox(height: 12),
            FiscalNotice(
              icon: PhosphorIcons.info_fill,
              color: FiscalColors.slate,
              title: 'Atenção',
              lines: p.warnings.map((w) => w.message).toList(),
            ),
          ],
          if (blocking.isNotEmpty) ...[
            const SizedBox(height: 12),
            FiscalNotice(
              icon: PhosphorIcons.warning_circle_fill,
              color: FiscalColors.red,
              title: 'Corrija antes de emitir',
              lines: blocking,
            ),
          ],
          if (needsConfirm && p.canIssue) ...[
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _confirmedProduction,
              onChanged: (v) => setState(() => _confirmedProduction = v ?? false),
              title: Text('Conferi os dados. Emitir nota com valor fiscal.', style: GoogleFonts.inter(fontSize: 13)),
              controlAffinity: ListTileControlAffinity.leading,
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: FiscalColors.navy),
              onPressed: !p.canIssue || _busy || (needsConfirm && !_confirmedProduction) ? null : _issue,
              icon: _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(PhosphorIcons.paper_plane_tilt_fill),
              label: Text(_busy ? 'Enviando à Receita...' : 'Emitir nota de ${formatCents(p.totalAmountCents)}'),
            ),
          ),
        ],
      ),
    );
  }

  // ── Nota ──

  Widget _buildDocument(FiscalDocument d) {
    final dateTime = intl.DateFormat("dd/MM/yyyy 'às' HH:mm");
    final title = d.number == null ? 'Nota fiscal' : 'NFS-e nº ${d.number}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: GoogleFonts.inter(fontSize: 20, fontWeight: FontWeight.w800))),
              FiscalStatusChip(document: d),
            ],
          ),
          const SizedBox(height: 12),
          if (d.isIssued)
            FiscalNotice(
              icon: PhosphorIcons.check_circle_fill,
              color: FiscalColors.green,
              title: d.isSimulation
                  ? 'Nota de teste gerada (sem envio à Receita)'
                  : d.isTestEnvironment
                      ? 'Nota autorizada no ambiente de testes da Receita'
                      : 'Nota autorizada pela Receita',
              lines: [if (d.issuedAt != null) 'Emitida em ${dateTime.format(d.issuedAt!)}'],
            ),
          if (d.isRejected)
            FiscalNotice(
              icon: PhosphorIcons.x_circle_fill,
              color: FiscalColors.red,
              title: 'A nota foi recusada',
              lines: [d.rejectionMessage ?? 'Sem detalhes do emissor.'],
            ),
          if (d.isProcessing)
            FiscalNotice(
              icon: PhosphorIcons.hourglass_medium_fill,
              color: FiscalColors.amber,
              title: 'A Receita ainda não confirmou esta nota',
              lines: [
                d.rejectionMessage ?? 'O envio não teve resposta.',
                'Toque em "Conferir na Receita": se a nota já existir, ela é recuperada, sem emitir de novo.',
              ],
            ),
          if (d.isCanceled)
            FiscalNotice(
              icon: PhosphorIcons.prohibit_fill,
              color: FiscalColors.slate,
              title: 'Nota cancelada',
              lines: [if (d.cancelReason != null) d.cancelReason!],
            ),
          const SizedBox(height: 14),
          _row(PhosphorIcons.user, 'Tomador', d.takerName ?? '-'),
          _row(PhosphorIcons.student, 'Aluno', d.studentName ?? '-'),
          _row(PhosphorIcons.money, 'Valor', formatCents(d.amountCents), detail: 'Competência ${formatCompetence(d.competence)}'),
          if (d.accessKey != null)
            _row(PhosphorIcons.key, 'Chave de acesso', d.accessKey!, copy: true),
          const SizedBox(height: 16),
          if (d.hasPdf)
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: FiscalColors.navy),
                onPressed: () => openFiscalPdf(
                  context,
                  () => widget.service.downloadPdf(_token, d.id),
                  'nfse-${d.number ?? d.id}.pdf',
                ),
                icon: const Icon(PhosphorIcons.file_pdf_fill),
                label: const Text('Abrir PDF da nota'),
              ),
            ),
          if (d.isRejected || d.isProcessing) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton.icon(
                onPressed: _busy ? null : _retry,
                icon: _busy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(PhosphorIcons.arrow_clockwise),
                label: Text(d.isProcessing ? 'Conferir na Receita' : 'Corrigi, enviar de novo'),
              ),
            ),
          ],
          if (d.isIssued) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                onPressed: _busy ? null : _cancel,
                icon: const Icon(PhosphorIcons.prohibit, color: FiscalColors.red),
                label: const Text('Cancelar nota', style: TextStyle(color: FiscalColors.red)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(IconData icon, String label, String value, {String? detail, bool copy = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: FiscalColors.navy),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: GoogleFonts.inter(fontSize: 11.5, color: FiscalColors.slate)),
                Text(value, style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600)),
                if (detail != null) Text(detail, style: GoogleFonts.inter(fontSize: 12, color: FiscalColors.slate)),
              ],
            ),
          ),
          if (copy)
            IconButton(
              tooltip: 'Copiar',
              icon: const Icon(PhosphorIcons.copy_simple, size: 18),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: value));
                _toast('Chave copiada.');
              },
            ),
        ],
      ),
    );
  }

  String _maskCpf(String cpf) => cpf.contains('*') ? cpf : cpf.replaceAllMapped(RegExp(r'^(\d{3})\d{6}(\d{2})$'), (m) => '${m[1]}.***.***-${m[2]}');
}

extension on String {
  String? ifEmpty(String? fallback) => isEmpty ? fallback : this;
}

class _CancelRequest {
  final int code;
  final String reason;

  const _CancelRequest(this.code, this.reason);
}

class _CancelDialog extends StatefulWidget {
  const _CancelDialog();

  @override
  State<_CancelDialog> createState() => _CancelDialogState();
}

class _CancelDialogState extends State<_CancelDialog> {
  final _reason = TextEditingController();
  int _code = 1;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final valid = _reason.text.trim().length >= 15;
    return AlertDialog(
      title: const Text('Cancelar nota'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<int>(
            value: _code,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Motivo', border: OutlineInputBorder()),
            items: const [
              DropdownMenuItem(value: 1, child: Text('Erro na emissão')),
              DropdownMenuItem(value: 2, child: Text('Serviço não prestado')),
              DropdownMenuItem(value: 9, child: Text('Outros')),
            ],
            onChanged: (v) => setState(() => _code = v ?? 1),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _reason,
            maxLines: 3,
            maxLength: 255,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Explique (mínimo 15 letras)',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Voltar')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: FiscalColors.red),
          onPressed: valid ? () => Navigator.pop(context, _CancelRequest(_code, _reason.text.trim())) : null,
          child: const Text('Cancelar nota'),
        ),
      ],
    );
  }
}

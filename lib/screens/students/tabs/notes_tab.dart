import 'dart:convert';

import 'package:academyhub_mobile/model/fiscal_document_model.dart';
import 'package:academyhub_mobile/screens/students/flows/issue_note_page.dart';
import 'package:academyhub_mobile/screens/students/flows/note_sheet.dart';
import 'package:academyhub_mobile/screens/students/flows/pdf_page.dart';
import 'package:academyhub_mobile/screens/students/student_file.dart';
import 'package:academyhub_mobile/screens/students/student_page.dart';
import 'package:academyhub_mobile/screens/students/tabs/tab_view.dart';
import 'package:academyhub_mobile/util/billing_competence.dart';
import 'package:academyhub_mobile/util/br_format.dart';
import 'package:academyhub_mobile/util/student_invoices.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Notas fiscais do aluno, com as recusadas no topo.
class NotesTab extends StatefulWidget {
  final StudentFile file;
  final void Function(StudentTab tab, {InvoiceFilter? filter}) goTo;
  const NotesTab({super.key, required this.file, required this.goTo});

  @override
  State<NotesTab> createState() => _NotesTabState();
}

class _NotesTabState extends State<NotesTab> {
  static const _allYears = 'todas';
  FiscalDocumentStatus? _status;

  /// Nulo até a pessoa escolher: vale o ano atual ou o último com nota.
  String? _picked;
  bool _zipping = false;

  StudentFile get _file => widget.file;
  List<FiscalDocument> get _all => _file.notes.value ?? const [];

  static String _yearOf(FiscalDocument note) =>
      note.competence.split('-').first;

  String get _year {
    if (_picked != null) return _picked!;
    final years = _all.map(_yearOf).toSet().toList()..sort();
    final now = '${DateTime.now().year}';
    return years.isEmpty || years.contains(now) ? now : years.last;
  }

  List<FiscalDocument> get _inYear => _year == _allYears
      ? _all
      : _all.where((note) => _yearOf(note) == _year).toList();

  int get _withoutNote => _file
      .invoicesIn(InvoiceFilter.withoutNote)
      .where((invoice) =>
          _year == _allYears || '${invoiceCompetence(invoice).year}' == _year)
      .length;

  Future<void> _pickYear() async {
    final years = {'${DateTime.now().year}', ..._all.map(_yearOf)}.toList()
      ..sort((a, b) => b.compareTo(a));
    final picked = await pickOption<String>(context,
        title: 'Notas de qual ano?',
        selected: _year,
        options: [
          for (final year in years) AppOption(year, year),
          const AppOption(_allYears, 'Todos os anos'),
        ]);
    if (picked != null && mounted) setState(() => _picked = picked);
  }

  Future<void> _downloadZip(List<FiscalDocument> notes) async {
    setState(() => _zipping = true);
    try {
      final archive = Archive();
      for (final note in notes) {
        final xml =
            await _file.fiscalService.getXml(token: _file.token, id: note.id);
        archive.addFile(
            ArchiveFile.bytes('${noteFileName(note)}.xml', utf8.encode(xml)));
      }
      final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
      if (mounted) await saveFile(context, bytes, 'notas-fiscais-$_year.zip');
    } catch (error) {
      if (mounted) showAppError(context, error);
    }
    if (mounted) setState(() => _zipping = false);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: _file,
      builder: (context, _) =>
          TabScroll(onRefresh: _file.loadNotes, children: _content(context)));

  List<Widget> _content(BuildContext context) {
    final c = AppColors.of(context);
    if (!_file.can.issueNotes) {
      return const [
        SizedBox(
          height: 420,
          child: AppStateView(
              icon: PhosphorIcons.lock_simple,
              title: 'Seu perfil não vê as notas fiscais',
              text: 'Peça acesso à direção da escola.'),
        ),
      ];
    }
    if (_file.notes.waiting) return const [AppSkeletonList(count: 6)];
    if (_file.notes.value == null) {
      return [
        SizedBox(
            height: 420,
            child: AppStateView.error(_file.notes.error!,
                onRetry: _file.loadNotes)),
      ];
    }

    final inYear = _inYear;
    final rejected = [
      for (final note in inYear)
        if (note.status == FiscalDocumentStatus.rejected) note,
    ];
    final others = [
      for (final note in inYear)
        if (note.status != FiscalDocumentStatus.rejected &&
            (_status == null || note.status == _status))
          note,
    ];
    final showRejected =
        _status == null || _status == FiscalDocumentStatus.rejected;
    int count(FiscalDocumentStatus status) =>
        inYear.where((note) => note.status == status).length;
    final issued = [
      for (final note in inYear)
        if (note.status == FiscalDocumentStatus.issued) note,
    ];
    final total = issued.fold<int>(0, (sum, note) => sum + note.amountCents);
    final missing = _withoutNote;
    final zip = inYear.where(noteHasXml).toList();
    final when = _year == _allYears ? 'no total' : 'em $_year';

    return [
      Row(children: [
        Expanded(
          child: InkWell(
            onTap: _pickYear,
            borderRadius: BorderRadius.circular(8),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(
                  child: Text(
                      issued.isEmpty
                          ? 'Nenhuma emitida $when'
                          : '${issued.length} '
                              '${issued.length == 1 ? 'emitida' : 'emitidas'} '
                              '$when',
                      style: appText(17, c.text, weight: FontWeight.w700)),
                ),
                const SizedBox(width: 4),
                Icon(PhosphorIcons.caret_down, size: 16, color: c.textSoft),
              ]),
              Text(
                  [
                    if (issued.isNotEmpty) formatCents(total),
                    if (missing > 0)
                      missing == 1
                          ? '1 mês sem nota'
                          : '$missing meses sem nota',
                    if (issued.isEmpty && missing == 0)
                      'Toque para mudar o ano',
                  ].join(' · '),
                  style: appText(14, c.textSoft)),
            ]),
          ),
        ),
        if (zip.isNotEmpty) ...[
          const SizedBox(width: 8),
          AppButton('Baixar ZIP',
              icon: PhosphorIcons.download_simple,
              kind: AppButtonKind.outlined,
              compact: true,
              loading: _zipping,
              onPressed: () => _downloadZip(zip)),
        ],
      ]),
      const SizedBox(height: 14),
      if (inYear.isNotEmpty) ...[
        Bleed(
          child: AppChipBar<FiscalDocumentStatus?>(
            options: [
              (null, 'Todas', inYear.length),
              for (final (status, label) in const [
                (FiscalDocumentStatus.issued, 'Emitidas'),
                (FiscalDocumentStatus.rejected, 'Rejeitadas'),
                (FiscalDocumentStatus.processing, 'Processando'),
                (FiscalDocumentStatus.canceled, 'Canceladas'),
              ])
                if (count(status) > 0 || _status == status)
                  (status, label, count(status)),
            ],
            value: _status,
            onChanged: (status) => setState(() => _status = status),
          ),
        ),
        const SizedBox(height: 14),
      ],
      if (showRejected)
        for (final note in rejected)
          Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _rejected(context, note)),
      if (others.isNotEmpty)
        AppRows([for (final note in others) _row(context, note)])
      else if (!showRejected || rejected.isEmpty)
        AppCard(
          child: Text(
              inYear.isEmpty
                  ? 'Nenhuma nota ${_year == _allYears ? 'deste aluno' : 'de $_year'}.'
                  : 'Nenhuma nota nesta situação.',
              style: appText(14.5, c.textSoft)),
        ),
      if (missing > 0) ...[
        const SizedBox(height: 12),
        AppButton(
            missing == 1
                ? 'Ver o mês sem nota'
                : 'Ver os $missing meses sem nota',
            kind: AppButtonKind.text,
            compact: true,
            onPressed: () => widget.goTo(StudentTab.finance,
                filter: InvoiceFilter.withoutNote)),
      ],
    ];
  }

  Widget _rejected(BuildContext context, FiscalDocument note) {
    final c = AppColors.of(context);
    return AppCard(
      borderColor: c.red.withValues(alpha: .4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text(competenceName(note.competence),
                style: appText(16, c.text, weight: FontWeight.w600)),
          ),
          const AppPill('Rejeitada', tone: AppTone.red),
          AppIconButton(PhosphorIcons.dots_three_vertical,
              label: 'Mais opções da nota',
              onPressed: () => openNote(context, _file, note)),
        ]),
        Text(
            '${formatCents(note.amountCents)} · '
            '${note.rejectionMessage ?? 'Sem motivo informado.'}',
            style: appText(14, c.textSoft, height: 1.4)),
        const SizedBox(height: 14),
        AppButton('Corrigir cadastro e reemitir',
            expand: true, onPressed: () => fixAndRetry(context, _file, note)),
      ]),
    );
  }

  Widget _row(BuildContext context, FiscalDocument note) {
    final c = AppColors.of(context);
    // Em tela estreita a etiqueta desce, e "Emitida", que é o normal, some.
    final narrow = MediaQuery.sizeOf(context).width < 390;
    return InkWell(
      onTap: () => openNote(context, _file, note),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
        child: Row(children: [
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(competenceName(note.competence),
                  style: appText(15.5, c.text, weight: FontWeight.w600)),
              Text(
                  [
                    if (note.number != null) 'Nota nº ${note.number}',
                    formatCents(note.amountCents),
                  ].join(' · '),
                  style: appText(13.5, c.textSoft)),
              if (narrow && note.status != FiscalDocumentStatus.issued)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child:
                      AppPill(note.status.label, tone: noteTone(note.status)),
                ),
            ]),
          ),
          const SizedBox(width: 6),
          if (!narrow) AppPill(note.status.label, tone: noteTone(note.status)),
          if (noteHasPdf(note))
            AppIconButton(PhosphorIcons.download_simple,
                label: 'Abrir PDF da nota',
                color: c.green,
                onPressed: () => openNotePdf(context, _file, note)),
          AppIconButton(PhosphorIcons.dots_three_vertical,
              label: 'Mais opções da nota',
              onPressed: () => openNote(context, _file, note)),
        ]),
      ),
    );
  }
}

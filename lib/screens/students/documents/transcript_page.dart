import 'package:academyhub_mobile/model/academic_record_model.dart';
import 'package:academyhub_mobile/model/official_document_models.dart';
import 'package:academyhub_mobile/screens/students/documents/document_drafts.dart';
import 'package:academyhub_mobile/screens/students/documents/document_page.dart';
import 'package:academyhub_mobile/screens/students/documents/record_form_page.dart';
import 'package:academyhub_mobile/screens/students/documents/term_grades_page.dart';
import 'package:academyhub_mobile/screens/students/flows/student_form_page.dart';
import 'package:academyhub_mobile/screens/students/student_file.dart';
import 'package:academyhub_mobile/services/student_service.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:academyhub_mobile/widgets/transcript_pdf_generator.dart';
import 'package:flutter/material.dart';

/// Histórico escolar: os anos cadastrados, as notas dos boletins e o documento.
class TranscriptPage extends StatefulWidget {
  final StudentFile file;
  final OfficialDocumentRequestModel? request;
  const TranscriptPage({super.key, required this.file, this.request});

  @override
  State<TranscriptPage> createState() => _TranscriptPageState();
}

class _TranscriptPageState extends State<TranscriptPage> {
  var _orientation = TranscriptPageOrientation.portrait;
  bool _withTerms = false;
  bool _busy = false;

  List<AcademicRecord> get _records => [...widget.file.student.academicHistory]
    ..sort((a, b) => b.schoolYear.compareTo(a.schoolYear));

  Future<void> _edit([AcademicRecord? record]) async {
    final saved = await openAppPage<bool>(
        context, RecordFormPage(file: widget.file, record: record));
    if (saved == true && mounted) {
      showAppMessage(context, 'Histórico salvo.');
    }
  }

  Future<void> _actions(AcademicRecord record) async {
    final year = '${record.gradeLevel} de ${record.schoolYear}';
    final picked = await showAppSheet<String>(
      context,
      title: year,
      subtitle: record.schoolName,
      padding: const EdgeInsets.only(bottom: 12),
      builder: (context) => Column(children: [
        AppRow(
            icon: PhosphorIcons.pencil_simple,
            title: 'Editar este ano',
            onTap: () => Navigator.of(context).pop('edit')),
        AppRow(
            icon: PhosphorIcons.trash,
            title: 'Excluir este ano',
            destructive: true,
            onTap: () => Navigator.of(context).pop('delete')),
      ]),
    );
    if (picked == null || !mounted) return;
    if (picked == 'edit') return _edit(record);
    final confirmed = await confirmAction(context,
        title: 'Excluir $year?',
        message: 'As notas e os dados deste ano saem do histórico do aluno. '
            'Não dá para desfazer.',
        confirm: 'Excluir este ano',
        destructive: true);
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      await StudentService().deleteHistoryRecord(
          widget.file.token, widget.file.studentId, record.id);
      await widget.file.refreshStudent();
      if (mounted) showAppMessage(context, 'Ano excluído do histórico.');
    } catch (error) {
      if (mounted) showAppError(context, error);
    }
    if (mounted) setState(() => _busy = false);
  }

  void _generate() => openAppPage<void>(
      context,
      DocumentPage(
        file: widget.file,
        type: OfficialStudentDocumentTypes.schoolTranscript,
        request: widget.request,
        build: () => DocumentDrafts(widget.file)
            .transcript(orientation: _orientation, withTermGrades: _withTerms),
      ));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: widget.file, builder: (context, _) => _page(context));

  Widget _page(BuildContext context) {
    final c = AppColors.of(context);
    final file = widget.file;
    final can = file.can.editGrades;
    final records = _records;
    final landscape = DocumentDrafts.needsLandscape(records);
    final mother = file.student.resolvedMotherName.trim();
    return PopScope(
      canPop: !_busy,
      child: AppPage(
        title: 'Notas e histórico',
        subtitle: file.student.fullName,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (can)
            AppRows([
              AppRow(
                icon: PhosphorIcons.exam,
                title: 'Notas por bimestre',
                subtitle: 'As notas dos boletins do aluno',
                arrow: true,
                onTap: () =>
                    openAppPage<void>(context, TermGradesPage(file: file)),
              ),
            ]),
          AppSectionTitle('Histórico por ano',
              action: can ? 'Adicionar' : null,
              actionIcon: PhosphorIcons.plus,
              onAction: _busy ? null : _edit),
          if (records.isEmpty)
            AppCard(
              child: Text(
                  'Nenhum ano cadastrado. Adicione pelo menos um para gerar '
                  'o histórico.',
                  style: appText(14.5, c.textSoft)),
            )
          else
            AppRows([
              for (final record in records)
                AppRow(
                  title: '${record.gradeLevel} · ${record.schoolYear}',
                  subtitle: [
                    record.schoolName,
                    '${record.grades.length} '
                        '${record.grades.length == 1 ? 'disciplina' : 'disciplinas'}',
                    record.finalResult,
                  ].where((part) => part.trim().isNotEmpty).join(' · '),
                  arrow: can,
                  onTap: can && !_busy ? () => _actions(record) : null,
                ),
            ]),
          const AppSectionTitle('No documento'),
          AppRows([
            AppRow(
              title: 'Nome da mãe',
              subtitle: mother.isEmpty ? 'Não informado' : mother,
              trailing: Text(mother.isEmpty ? 'Informar' : 'Alterar',
                  style: appText(14.5, c.green, weight: FontWeight.w600)),
              onTap: () =>
                  openStudentForm(context, file, StudentFormSection.basic),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: AppSwitch('Incluir notas por bimestre',
                  help: 'Acrescenta as notas deste ano, mesmo sem o resultado '
                      'final.',
                  value: _withTerms,
                  onChanged: (value) => setState(() => _withTerms = value)),
            ),
          ]),
          const SizedBox(height: 16),
          AppLabeled(
            'Posição da folha',
            help: landscape
                ? 'Este histórico junta Fundamental 1 e 2, então sai deitado.'
                : null,
            child: AppChoice<TranscriptPageOrientation>(
              options: [
                if (!landscape) (TranscriptPageOrientation.portrait, 'Em pé'),
                (TranscriptPageOrientation.landscape, 'Deitada'),
              ],
              value: landscape
                  ? TranscriptPageOrientation.landscape
                  : _orientation,
              onChanged: (value) => setState(() => _orientation = value),
            ),
          ),
        ]),
        bottom: AppButton('Ver histórico escolar',
            expand: true,
            loading: _busy,
            onPressed: records.isEmpty ? null : _generate),
      ),
    );
  }
}

import 'package:academyhub_mobile/providers/auth_provider.dart';
import 'package:academyhub_mobile/screens/students/flows/charge_page.dart';
import 'package:academyhub_mobile/screens/students/flows/student_form_page.dart';
import 'package:academyhub_mobile/screens/students/student_actions.dart';
import 'package:academyhub_mobile/screens/students/student_directory.dart';
import 'package:academyhub_mobile/screens/students/student_file.dart';
import 'package:academyhub_mobile/screens/students/tabs/data_tab.dart';
import 'package:academyhub_mobile/screens/students/tabs/documents_tab.dart';
import 'package:academyhub_mobile/screens/students/tabs/finance_tab.dart';
import 'package:academyhub_mobile/screens/students/tabs/notes_tab.dart';
import 'package:academyhub_mobile/screens/students/tabs/summary_tab.dart';
import 'package:academyhub_mobile/util/student_directory_rules.dart';
import 'package:academyhub_mobile/util/student_invoices.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:academyhub_mobile/widgets/kit/student_avatar.dart';
import 'package:academyhub_mobile/widgets/kit/tab_panels.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Abas da ficha, na ordem em que aparecem.
enum StudentTab {
  summary('Resumo'),
  finance('Financeiro'),
  documents('Documentos'),
  notes('Notas'),
  data('Dados');

  final String label;
  const StudentTab(this.label);
}

/// Ficha do aluno em tela cheia: cabeçalho fixo e cinco abas.
class StudentPage extends StatefulWidget {
  final StudentDirectory directory;
  final String studentId;
  final StudentShortcut shortcut;

  const StudentPage({
    super.key,
    required this.directory,
    required this.studentId,
    this.shortcut = StudentShortcut.open,
  });

  @override
  State<StudentPage> createState() => _StudentPageState();
}

class _StudentPageState extends State<StudentPage>
    with SingleTickerProviderStateMixin {
  late final StudentFile _file;
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _file = StudentFile(
      directory: widget.directory,
      studentId: widget.studentId,
      token: context.read<AuthProvider>().token!,
      can: permissionsOf(context),
    );
    final reduced = WidgetsBinding
        .instance.platformDispatcher.accessibilityFeatures.disableAnimations;
    _tabs = TabController(
      length: StudentTab.values.length,
      vsync: this,
      animationDuration: reduced ? Duration.zero : TabMotion.duration,
      initialIndex: switch (widget.shortcut) {
        StudentShortcut.note => StudentTab.finance.index,
        StudentShortcut.charge => StudentTab.finance.index,
        StudentShortcut.document => StudentTab.documents.index,
        StudentShortcut.edit => StudentTab.data.index,
        StudentShortcut.open => StudentTab.summary.index,
      },
    );

    if (widget.shortcut == StudentShortcut.note) {
      _file.filter = InvoiceFilter.withoutNote;
    }
    _file.loadAll();
    WidgetsBinding.instance.addPostFrameCallback((_) => _runShortcut());
  }

  Future<void> _runShortcut() async {
    if (!mounted) return;
    switch (widget.shortcut) {
      case StudentShortcut.charge:
        await openCharge(context, _file);
      case StudentShortcut.edit:
        await openStudentForm(context, _file, StudentFormSection.basic);
      default:
        break;
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    _file.dispose();
    super.dispose();
  }

  void _goTo(StudentTab tab, {InvoiceFilter? filter}) {
    if (filter != null) _file.setFilter(filter);
    _tabs.animateTo(tab.index);
  }

  Future<void> _more() async {
    final entry = _file.entry;
    final action = await showStudentActions(context, _file.directory, entry);
    if (!mounted) return;
    switch (action) {
      case StudentShortcut.note:
        _goTo(StudentTab.finance, filter: InvoiceFilter.withoutNote);
      case StudentShortcut.document:
        _goTo(StudentTab.documents);
      case StudentShortcut.charge:
        await openCharge(context, _file);
      case StudentShortcut.edit:
        await openStudentForm(context, _file, StudentFormSection.basic);
      case StudentShortcut.open || null:
        break;
    }
    // Pré-matrícula e acesso ao portal mudam por aqui também.
    _file.loadNext();
    _file.loadPortal();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: c.background,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          ColoredBox(
            color: c.card,
            child: Column(children: [
              ListenableBuilder(
                listenable: _file,
                builder: (context, _) =>
                    _StudentHeader(entry: _file.entry, onMore: _more),
              ),
              ListenableBuilder(
                listenable: _file,
                builder: (context, _) => _tabBar(c),
              ),
            ]),
          ),
          Divider(height: 1, thickness: 1, color: c.divider),
          Expanded(
            child: TabPanels(controller: _tabs, children: [
              SummaryTab(file: _file, goTo: _goTo),
              FinanceTab(file: _file),
              DocumentsTab(file: _file),
              NotesTab(file: _file, goTo: _goTo),
              DataTab(file: _file),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _tabBar(AppColors c) {
    final pending = _file.openRequests.isNotEmpty;
    return TabBar(
      controller: _tabs,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      labelPadding: const EdgeInsets.symmetric(horizontal: 10),
      labelColor: c.green,
      unselectedLabelColor: c.textSoft,
      labelStyle: appText(14.5, c.green, weight: FontWeight.w700),
      unselectedLabelStyle: appText(14.5, c.textSoft, weight: FontWeight.w500),
      indicatorSize: TabBarIndicatorSize.label,
      indicator: UnderlineTabIndicator(
        borderSide: BorderSide(color: c.green, width: 3),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
      ),
      dividerColor: Colors.transparent,
      overlayColor: WidgetStatePropertyAll(c.green.withValues(alpha: .06)),
      tabs: [
        for (final tab in StudentTab.values)
          Tab(
            height: 46,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(tab.label, maxLines: 1, softWrap: false),
              if (tab == StudentTab.documents && pending)
                Semantics(
                  label: 'pedido esperando a escola',
                  child: Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.only(left: 6),
                    decoration: const BoxDecoration(
                        color: Color(0xFFD97706), shape: BoxShape.circle),
                  ),
                ),
            ]),
          ),
      ],
    );
  }
}

class _StudentHeader extends StatelessWidget {
  final StudentEntry entry;
  final VoidCallback onMore;
  const _StudentHeader({required this.entry, required this.onMore});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final student = entry.student;
    final shift = entry.enrollment?.classInfo.shift.trim() ?? '';
    final age = entry.age(DateTime.now());
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
      child: Row(children: [
        AppIconButton(PhosphorIcons.caret_left,
            label: 'Voltar', onPressed: () => Navigator.of(context).maybePop()),
        const SizedBox(width: 2),
        StudentAvatar(studentId: student.id, name: student.fullName, size: 48),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(student.fullName.trim(),
                    maxLines: largeText(context) ? 3 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: appTitle(21, c.text)),
              ),
              const SizedBox(height: 2),
              Text(
                [
                  entry.className.isEmpty ? 'Sem turma' : entry.className,
                  if (entry.className.isNotEmpty && shift.isNotEmpty) shift,
                  if (age != null) age == 1 ? '1\u00a0ano' : '$age\u00a0anos',
                ].join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: appText(13.5, c.textSoft),
              ),
            ],
          ),
        ),
        AppIconButton(PhosphorIcons.dots_three_vertical,
            label: 'Mais ações', onPressed: onMore),
      ]),
    );
  }
}

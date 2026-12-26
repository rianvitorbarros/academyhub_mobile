import 'dart:async';

import 'package:academyhub_mobile/model/model_alunos.dart';
import 'package:academyhub_mobile/model/registration_request_model.dart';
import 'package:academyhub_mobile/providers/auth_provider.dart';
import 'package:academyhub_mobile/providers/school_provider.dart';
import 'package:academyhub_mobile/screens/students/flows/new_student_page.dart';
import 'package:academyhub_mobile/screens/students/registration_requests.dart';
import 'package:academyhub_mobile/screens/students/student_actions.dart';
import 'package:academyhub_mobile/screens/students/student_directory.dart';
import 'package:academyhub_mobile/screens/students/student_filters_sheet.dart';
import 'package:academyhub_mobile/screens/students/student_list_row.dart';
import 'package:academyhub_mobile/screens/students/student_page.dart';
import 'package:academyhub_mobile/services/notification.service.dart';
import 'package:academyhub_mobile/services/registration_request_service.dart';
import 'package:academyhub_mobile/services/websocket.dart';
import 'package:academyhub_mobile/util/student_directory_rules.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:academyhub_mobile/widgets/kit/collapsing_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';

/// Alunos da escola e pedidos de matrícula.
class ScreenparticipantesMobile extends StatefulWidget {
  /// Menu inferior que se recolhe ao descer a lista.
  final CollapsingMenuController? menu;
  final StudentDirectory? directory;

  const ScreenparticipantesMobile({super.key, this.menu, this.directory});

  @override
  State<ScreenparticipantesMobile> createState() =>
      _ScreenparticipantesMobileState();
}

class _ScreenparticipantesMobileState extends State<ScreenparticipantesMobile> {
  late final _directory = widget.directory ?? StudentDirectory();
  final _requestService = RegistrationRequestService();
  final _search = TextEditingController();
  final _scroll = ScrollController();
  StreamSubscription? _socket;
  Timer? _typing;

  bool _showingRequests = false;
  String _query = '';
  StudentFilters _filters = const StudentFilters();
  List<StudentEntry> _visible = const [];
  List<RegistrationRequest>? _requests;
  Object? _requestsError;

  @override
  void initState() {
    super.initState();
    _directory.addListener(_refilter);
    _search.addListener(_onTyping);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _load();
      _socket = WebSocketService().stream.listen((message) {
        final type = message['type'];
        if (type == 'NEW_REGISTRATION_REQUEST' ||
            type == 'registration:created') {
          _loadRequests();
        }
      });
    });
  }

  @override
  void dispose() {
    _typing?.cancel();
    _socket?.cancel();
    _directory.removeListener(_refilter);
    if (widget.directory == null) _directory.dispose();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ----------------------------------------------------------------- dados
  Future<void> _load() async {
    final auth = context.read<AuthProvider>();
    final school = context.read<SchoolProvider>();
    final token = auth.token;
    if (token == null) return;
    final schoolId = auth.user?.schoolId;
    if (schoolId != null && school.school == null) {
      unawaited(school.loadSchoolData(schoolId, token));
    }
    unawaited(_loadRequests());
    try {
      await _directory.load(token);
    } catch (error) {
      if (mounted) showAppError(context, error);
    }
  }

  Future<void> _loadRequests() async {
    final token = context.read<AuthProvider>().token;
    if (token == null) return;
    try {
      final requests = await _requestService.getPendingRequests(token);
      if (mounted) {
        setState(() {
          _requests = requests;
          _requestsError = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _requestsError = error);
    }
  }

  void _onTyping() {
    if (_search.text == _query) return;
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 250), () {
      if (!mounted || _search.text == _query) return;
      _query = _search.text;
      _refilter();
      _backToTop();
    });
    // O X de limpar aparece na hora.
    setState(() {});
  }

  void _refilter() {
    if (!mounted) return;
    setState(() => _visible = filterStudents(_directory.entries,
        query: _query, filters: _filters, today: DateTime.now()));
  }

  void _backToTop() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    widget.menu?.show();
  }

  void _applyFilters(StudentFilters filters) {
    _filters = filters;
    _refilter();
    _backToTop();
  }

  void _clearAll() {
    _typing?.cancel();
    _query = '';
    _search.clear();
    _applyFilters(const StudentFilters());
  }

  // ----------------------------------------------------------------- ações
  void _copyLink() {
    final link = context.read<SchoolProvider>().publicRegistrationLink;
    if (link.isEmpty) {
      showAppMessage(
          context, 'O link ainda não carregou. Tente de novo em instantes.',
          error: true);
      return;
    }
    Clipboard.setData(ClipboardData(text: link));
    showAppMessage(context, 'Link de matrícula copiado.');
  }

  Future<void> _addStudent() async {
    final token = context.read<AuthProvider>().token;
    if (token == null) return;
    final student =
        await openAppPage<Student>(context, NewStudentPage(token: token));
    if (student == null || !mounted) return;
    await _load();
    if (mounted) {
      showAppMessage(
          context, 'Aluno cadastrado. Falta matricular em uma turma.');
    }
  }

  Future<void> _openFilters() async {
    final picked = await showStudentFilters(
      context,
      filters: _filters,
      classes: _directory.classes,
      count: (filters) => filterStudents(_directory.entries,
              query: _query, filters: filters, today: DateTime.now())
          .length,
    );
    if (picked != null && mounted) _applyFilters(picked);
  }

  Future<void> _openStudent(StudentEntry entry,
      [StudentShortcut shortcut = StudentShortcut.open]) async {
    FocusScope.of(context).unfocus();
    await openAppPage<void>(
        context,
        StudentPage(
            directory: _directory,
            studentId: entry.student.id,
            shortcut: shortcut));
    widget.menu?.show();
  }

  Future<void> _openActions(StudentEntry entry) async {
    FocusScope.of(context).unfocus();
    final shortcut = await showStudentActions(context, _directory, entry);
    if (shortcut != null && mounted) await _openStudent(entry, shortcut);
  }

  Future<void> _review(RegistrationRequest request) async {
    final decision = await openAppPage<RequestDecision>(
        context, RegistrationRequestPage(request: request));
    if (decision == null || !mounted) return;
    if (decision == RequestDecision.approved) {
      NotificationService.instance
          .showApprovalSuccessNotification(requestStudentName(request));
    } else {
      showAppMessage(context, 'Pedido recusado.');
    }
    await _load();
  }

  // ------------------------------------------------------------------ tela
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final lists = _showingRequests ? _requestList() : _studentList();
    return ColoredBox(
      color: c.background,
      child: SafeArea(
        bottom: false,
        child: Column(children: [
          _header(c),
          Expanded(
            child: CollapseMenuOnScroll(
              controller: widget.menu,
              enabled: _showingRequests
                  ? (_requests?.isNotEmpty ?? false)
                  : _visible.isNotEmpty,
              child: lists,
            ),
          ),
        ]),
      ),
    );
  }

  Widget _header(AppColors c) {
    final total = _directory.entries.length;
    final searching = _query.trim().isNotEmpty || _filters.activeCount > 0;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 8, 0),
        child: Row(children: [
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 10,
              children: [
                Semantics(
                  header: true,
                  child: Text('Participantes', style: appTitle(30, c.text)),
                ),
                if (_directory.loaded)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(total == 1 ? '1 aluno' : '$total alunos',
                        style: appText(14, c.textSoft)),
                  ),
              ],
            ),
          ),
          AppIconButton(PhosphorIcons.link,
              label: 'Copiar link de matrícula',
              color: c.text,
              onPressed: _copyLink),
          const SizedBox(width: 4),
          Tooltip(
            message: 'Cadastrar aluno',
            excludeFromSemantics: true,
            child: Semantics(
              button: true,
              label: 'Cadastrar aluno',
              child: Material(
                color: c.primary,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _addStudent,
                  child: const SizedBox.square(
                    dimension: 44,
                    child:
                        Icon(PhosphorIcons.plus, size: 22, color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
      _tabs(c),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Row(children: [
          Expanded(child: _searchField(c)),
          if (!_showingRequests) ...[
            const SizedBox(width: 10),
            _filterButton(c),
          ],
        ]),
      ),
      if (_showingRequests)
        const SizedBox(height: 12)
      else ...[
        if (_filters.activeCount > 0) _activeFilters(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
                !_directory.loaded
                    ? _filters.order.description
                    : searching
                        ? '${_visible.length == 1 ? '1 encontrado' : '${_visible.length} encontrados'} · ${_filters.order.description}'
                        : _filters.order.description,
                style: appText(13, c.textSoft)),
          ),
        ),
      ],
    ]);
  }

  Widget _tabs(AppColors c) {
    final pending = _requests?.length ?? 0;
    Widget tab(String label, bool requests, [Widget? badge]) {
      final active = _showingRequests == requests;
      return Semantics(
        selected: active,
        button: true,
        child: InkWell(
          onTap: () {
            if (active) return;
            setState(() => _showingRequests = requests);
            widget.menu?.show();
          },
          child: Container(
            constraints: const BoxConstraints(minHeight: 46),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                    width: 3, color: active ? c.green : Colors.transparent),
              ),
            ),
            child: Row(children: [
              Text(label,
                  style: appText(15, active ? c.green : c.textMid,
                      weight: active ? FontWeight.w600 : FontWeight.w500)),
              if (badge != null) ...[const SizedBox(width: 6), badge],
            ]),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration:
          BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
      child: Row(children: [
        tab('Alunos', false),
        const SizedBox(width: 16),
        tab(
          'Solicitações',
          true,
          pending == 0
              ? null
              : Container(
                  constraints:
                      const BoxConstraints(minWidth: 20, minHeight: 20),
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: c.redFill,
                      borderRadius: BorderRadius.circular(10)),
                  child: Text('$pending',
                      style: appText(12, Colors.white,
                          weight: FontWeight.w700, height: 1.2)),
                ),
        ),
      ]),
    );
  }

  Widget _searchField(AppColors c) => Semantics(
        label: _showingRequests ? 'Buscar pedido' : 'Buscar aluno',
        child: TextField(
          controller: _search,
          textInputAction: TextInputAction.search,
          style: appText(15.5, c.text),
          decoration: appInput(context,
                  hint: _showingRequests
                      ? 'Nome do aluno'
                      : 'Nome, responsável ou matrícula',
                  suffix: _search.text.isEmpty
                      ? null
                      : AppIconButton(PhosphorIcons.x,
                          label: 'Limpar busca',
                          size: 18,
                          onPressed: _search.clear))
              .copyWith(
            prefixIcon: Icon(PhosphorIcons.magnifying_glass,
                size: 20, color: c.textSoft),
          ),
        ),
      );

  Widget _filterButton(AppColors c) {
    final count = _filters.activeCount;
    return Badge(
      isLabelVisible: count > 0,
      label: Text('$count'),
      backgroundColor: c.primary,
      textColor: Colors.white,
      child: Material(
        color: c.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: count > 0 ? c.green : c.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: SizedBox.square(
          dimension: 48,
          child: AppIconButton(PhosphorIcons.funnel_simple,
              label: count == 0 ? 'Filtros' : 'Filtros, $count ativos',
              color: count > 0 ? c.green : c.text,
              onPressed: _directory.loaded ? _openFilters : null),
        ),
      ),
    );
  }

  Widget _activeFilters() {
    final f = _filters;
    final className = _directory.classes
        .where((item) => item.$1 == f.classId)
        .firstOrNull
        ?.$2;
    final chips = <(String, StudentFilters)>[
      if (f.enrolled != null)
        (
          f.enrolled! ? 'Matriculados' : 'Sem matrícula',
          f.copyWith(enrolled: () => null)
        ),
      if (f.classId != null)
        (className ?? 'Turma', f.copyWith(classId: () => null)),
      if (f.healthAlert != null)
        (
          f.healthAlert! ? 'Com alerta de saúde' : 'Sem alerta de saúde',
          f.copyWith(healthAlert: () => null)
        ),
      if (f.ageLabel != null)
        (f.ageLabel!, f.copyWith(minAge: () => null, maxAge: () => null)),
      if (f.order != StudentOrder.newest)
        (f.order.label, f.copyWith(order: StudentOrder.newest)),
    ];
    return SizedBox(
      width: double.infinity,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        child: Row(children: [
          for (final (label, without) in chips)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child:
                  _RemovableChip(label, onRemove: () => _applyFilters(without)),
            ),
        ]),
      ),
    );
  }

  /// Espaço para o último aluno não ficar atrás do menu inferior.
  EdgeInsets get _listPadding => EdgeInsets.only(bottom: 110.h);

  /// Estado vazio que ainda dá para puxar para atualizar.
  Widget _scrollableState(Widget child) => LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: _listPadding,
          child: ConstrainedBox(
            constraints: BoxConstraints(
                minHeight: (box.maxHeight - _listPadding.bottom)
                    .clamp(0, double.infinity)),
            child: child,
          ),
        ),
      );

  Widget _refreshable(Widget child) => RefreshIndicator(
        color: AppColors.of(context).green,
        backgroundColor: AppColors.of(context).card,
        onRefresh: _load,
        child: child,
      );

  Widget _studentList() {
    if (!_directory.loaded) {
      final error = _directory.error;
      return error != null
          ? AppStateView.error(error, onRetry: _load)
          : Semantics(
              label: 'Carregando alunos',
              child: ListView.builder(
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                itemCount: 9,
                itemBuilder: (_, __) => const StudentListRowSkeleton(),
              ),
            );
    }
    if (_visible.isEmpty) {
      return _refreshable(_scrollableState(_directory.entries.isEmpty
          ? AppStateView(
              icon: PhosphorIcons.student,
              title: 'Nenhum aluno ainda',
              text: 'Cadastre o primeiro aluno ou envie o link de matrícula '
                  'para os pais.',
              action: 'Cadastrar aluno',
              onAction: _addStudent)
          : AppStateView(
              icon: PhosphorIcons.magnifying_glass,
              title: 'Nenhum aluno encontrado',
              text: 'Confira a busca ou tire algum filtro.',
              action: 'Limpar busca e filtros',
              onAction: _clearAll)));
    }
    final today = DateTime.now();
    final visible = _visible;
    return _refreshable(ListView.builder(
      key: const PageStorageKey('alunos'),
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: _listPadding,
      itemCount: visible.length,
      itemBuilder: (_, index) {
        final entry = visible[index];
        return StudentListRow(
          key: ValueKey(entry.student.id),
          entry: entry,
          number: studentRowNumber(visible.length, index),
          today: today,
          onOpen: () => _openStudent(entry),
          onActions: () => _openActions(entry),
        );
      },
    ));
  }

  Widget _requestList() {
    final requests = _requests;
    if (requests == null) {
      return _requestsError != null
          ? AppStateView.error(_requestsError!, onRetry: _loadRequests)
          : const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: SingleChildScrollView(child: AppSkeletonList(height: 140)),
            );
    }
    final query = foldText(_query);
    final visible = requests
        .where((item) => foldText(requestStudentName(item)).contains(query))
        .toList();
    if (visible.isEmpty) {
      return _refreshable(_scrollableState(requests.isEmpty
          ? AppStateView(
              icon: PhosphorIcons.tray,
              title: 'Nenhum pedido esperando',
              text: 'Os pedidos feitos pelo link de matrícula aparecem aqui.',
              action: 'Copiar link de matrícula',
              onAction: _copyLink)
          : AppStateView(
              icon: PhosphorIcons.magnifying_glass,
              title: 'Nenhum pedido encontrado',
              text: 'Confira o nome digitado.',
              action: 'Limpar busca',
              onAction: _search.clear)));
    }
    return _refreshable(ListView.separated(
      key: const PageStorageKey('solicitacoes'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: _listPadding.copyWith(left: 16, right: 16),
      itemCount: visible.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (_, index) => RegistrationRequestCard(
          request: visible[index], onReview: () => _review(visible[index])),
    ));
  }
}

/// Filtro ativo: tocar tira o filtro.
class _RemovableChip extends StatelessWidget {
  final String label;
  final VoidCallback onRemove;
  const _RemovableChip(this.label, {required this.onRemove});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Semantics(
      button: true,
      label: 'Tirar o filtro $label',
      excludeSemantics: true,
      child: Material(
        color: c.greenSoft,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onRemove,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.only(left: 15, right: 11),
              child: Row(children: [
                Text(label,
                    style: appText(14, c.onGreenSoft,
                        weight: FontWeight.w600, height: 1.2)),
                const SizedBox(width: 7),
                Icon(PhosphorIcons.x, size: 16, color: c.onGreenSoft),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

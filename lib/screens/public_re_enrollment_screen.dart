// Public re-enrollment link: /rematricula/:schoolId
//
// Flow: child's full name -> pick a registered guardian (name + last 3 CPF
// digits) and confirm with that CPF -> pick a class of next year -> review
// -> success screen with the mascot holding the receipt.
import 'dart:math' as math;

import 'package:academyhub_mobile/model/public_re_enrollment_model.dart';
import 'package:academyhub_mobile/services/public_re_enrollment_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:mask_text_input_formatter/mask_text_input_formatter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

const _navy = Color(0xFF26307A);
const _brand = Color(0xFF00A859);
const _cta = Color(0xFF047857);
const _yellow = Color(0xFFFFD400);
const _heroMuted = Color(0xFFC7CDF5);
const _arcColors = [
  Color(0xFF00A651),
  Color(0xFFFFD400),
  Color(0xFFF7941D),
  Color(0xFF4F6BFF),
];
const _themePrefKey = 'public_re_enrollment_dark_mode';

class _Palette {
  final bool isDark;
  const _Palette(this.isDark);

  Color get sheet => isDark ? const Color(0xFF0B1220) : Colors.white;
  Color get surfaceAlt =>
      isDark ? const Color(0xFF172033) : const Color(0xFFF8FAFC);
  Color get card => isDark ? const Color(0xFF111827) : Colors.white;
  Color get border =>
      isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
  Color get borderStrong =>
      isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1);
  Color get text => isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
  Color get textSecondary =>
      isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
  Color get muted => isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
  Color get chip => isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
  Color get chipText =>
      isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
  Color get selected =>
      isDark ? const Color(0xFF0F3B2E) : const Color(0xFFF3FCF7);
  Color get greenSoft =>
      isDark ? const Color(0xFF0F2D24) : const Color(0xFFE8F8EF);
  Color get greenText =>
      isDark ? const Color(0xFFA7F3D0) : const Color(0xFF065F46);
  Color get greenStrong =>
      isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857);
  Color get indigoSoft =>
      isDark ? const Color(0xFF1E2550) : const Color(0xFFEEF1FF);
  Color get indigoText =>
      isDark ? const Color(0xFFC7CDF5) : const Color(0xFF26307A);
  Color get amberSoft =>
      isDark ? const Color(0xFF3A2E0B) : const Color(0xFFFFF4D6);
  Color get amberText =>
      isDark ? const Color(0xFFFCD34D) : const Color(0xFF92400E);
  Color get orangeSoft =>
      isDark ? const Color(0xFF3B2312) : const Color(0xFFFFEDD5);
  Color get orangeText =>
      isDark ? const Color(0xFFFDBA74) : const Color(0xFF9A3412);
  Color get redSoft =>
      isDark ? const Color(0xFF3A1518) : const Color(0xFFFEE2E2);
  Color get redText =>
      isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C);
  Color get pinkSoft =>
      isDark ? const Color(0xFF3B1530) : const Color(0xFFFCE7F3);
  Color get pinkText =>
      isDark ? const Color(0xFFF9A8D4) : const Color(0xFF9D174D);
  Color get stepCurrent => isDark ? const Color(0xFF4652C9) : _navy;
  Color get stepRing =>
      isDark ? const Color(0xFF2A3370) : const Color(0xFFE0E4FF);
  Color get footerBorder =>
      isDark ? const Color(0xFF1E293B) : const Color(0xFFEEF1F6);
  Color get disabledCta =>
      isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
}

TextStyle _title(Color color, double size) => GoogleFonts.baloo2(
    fontSize: size, height: 1.1, fontWeight: FontWeight.w800, color: color);
TextStyle _inter(Color color, double size,
        {FontWeight weight = FontWeight.w400, double? height}) =>
    GoogleFonts.inter(
        fontSize: size, fontWeight: weight, color: color, height: height);

enum _Stage {
  loading,
  loadError,
  name,
  guardian,
  classes,
  review,
  done,
  blocked
}

enum _Block { cpfMismatch, financial, already, closed, unavailable }

class PublicReEnrollmentScreen extends StatefulWidget {
  final String schoolId;
  final PublicReEnrollmentService? service;

  const PublicReEnrollmentScreen({
    super.key,
    required this.schoolId,
    this.service,
  });

  @override
  State<PublicReEnrollmentScreen> createState() =>
      _PublicReEnrollmentScreenState();
}

class _PublicReEnrollmentScreenState extends State<PublicReEnrollmentScreen> {
  late final PublicReEnrollmentService _service =
      widget.service ?? PublicReEnrollmentService();
  final _nameController = TextEditingController();
  final _cpfController = TextEditingController();
  final _nameFocus = FocusNode();
  final _cpfFocus = FocusNode();
  final _cpfMask = MaskTextInputFormatter(
    mask: '###.###.###-##',
    filter: {'#': RegExp(r'[0-9]')},
  );

  _Stage _stage = _Stage.loading;
  bool _isDark = false;
  bool _busy = false;
  String? _loadError;
  String? _inlineError;

  PublicReEnrollmentContext? _context;
  PublicReEnrollmentIdentity? _identity;
  PublicReEnrollmentGuardian? _guardian;
  String? _token;
  PublicReEnrollmentOptions? _options;
  String? _selectedClassId;
  bool _consent = false;
  PublicReEnrollmentReceipt? _receipt;
  _Block? _block;
  int? _attemptsLeft;

  _Palette get _p => _Palette(_isDark);
  int get _year =>
      _options?.targetYear ?? _context?.targetYear ?? DateTime.now().year + 1;
  int get _fromYear => _context?.currentYear ?? _year - 1;
  String get _schoolName => _context?.schoolName ?? 'Escola';

  @override
  void initState() {
    super.initState();
    _nameController.addListener(_onInputChanged);
    _cpfController.addListener(_onInputChanged);
    _loadContext();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_stage == _Stage.loading && _context == null) {
      _isDark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
      SharedPreferences.getInstance().then((prefs) {
        final saved = prefs.getBool(_themePrefKey);
        if (saved != null && mounted && saved != _isDark) {
          setState(() => _isDark = saved);
        }
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _cpfController.dispose();
    _nameFocus.dispose();
    _cpfFocus.dispose();
    super.dispose();
  }

  void _onInputChanged() {
    if (!mounted) return;
    setState(() {
      if (_inlineError != null) _inlineError = null;
    });
  }

  void _toggleTheme() {
    setState(() => _isDark = !_isDark);
    SharedPreferences.getInstance()
        .then((prefs) => prefs.setBool(_themePrefKey, _isDark));
  }

  Future<void> _loadContext() async {
    setState(() {
      _stage = _Stage.loading;
      _loadError = null;
    });
    try {
      final data = await _service.fetchContext(widget.schoolId);
      if (!mounted) return;
      setState(() {
        _context = data;
        if (data.isOpen) {
          _stage = _Stage.name;
        } else {
          _stage = _Stage.blocked;
          _block = _Block.closed;
        }
      });
    } on PublicReEnrollmentException catch (error) {
      if (!mounted) return;
      setState(() {
        _stage = _Stage.loadError;
        _loadError = error.message;
      });
    }
  }

  // ---------------------------------------------------------------- actions

  bool get _nameReady =>
      _nameController.text
          .trim()
          .split(RegExp(r'\s+'))
          .where((p) => p.length > 1)
          .length >=
      2;

  String get _cpfDigits => _cpfController.text.replaceAll(RegExp(r'\D'), '');

  bool get _cpfComplete => _cpfDigits.length == 11;

  bool get _cpfMatchesEnd =>
      _guardian != null &&
      _cpfComplete &&
      _cpfDigits.endsWith(_guardian!.cpfEnd);

  Future<void> _identify() async {
    if (!_nameReady || _busy) {
      if (!_nameReady) {
        setState(
            () => _inlineError = 'Digite o nome e o sobrenome da criança.');
      }
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _inlineError = null;
    });
    try {
      final identity =
          await _service.identify(widget.schoolId, _nameController.text.trim());
      if (!mounted) return;
      setState(() {
        _identity = identity;
        _guardian =
            identity.guardians.length == 1 ? identity.guardians.first : null;
        _cpfController.clear();
        _stage = _Stage.guardian;
      });
    } on PublicReEnrollmentException catch (error) {
      if (!mounted) return;
      setState(() {
        if (error.code == 'RE_ENROLLMENT_PERIOD_CLOSED') {
          _block = _Block.closed;
          _stage = _Stage.blocked;
        } else {
          _inlineError = error.message;
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    final guardian = _guardian;
    if (guardian == null || _busy) return;
    if (!_cpfMatchesEnd) {
      setState(() => _inlineError = _cpfComplete
          ? 'Esse CPF não termina em ${guardian.cpfEnd}. Confira se escolheu o responsável certo.'
          : 'Digite os 11 números do CPF.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _inlineError = null;
    });
    try {
      final result =
          await _service.verify(widget.schoolId, guardian, _cpfDigits);
      if (!mounted) return;
      _token = result.token;
      _applyOptions(result.options);
    } on PublicReEnrollmentException catch (error) {
      if (!mounted) return;
      setState(() {
        if (error.code == 'CPF_MISMATCH' || error.code == 'TOO_MANY_ATTEMPTS') {
          _attemptsLeft = error.attemptsLeft ?? 0;
          _block = _Block.cpfMismatch;
          _stage = _Stage.blocked;
        } else if (error.code == 'RE_ENROLLMENT_PERIOD_CLOSED') {
          _block = _Block.closed;
          _stage = _Stage.blocked;
        } else {
          _inlineError = error.message;
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _applyOptions(PublicReEnrollmentOptions options, {String? keepClassId}) {
    setState(() {
      _options = options;
      _consent = false;
      switch (options.eligibility) {
        case 'ELIGIBLE':
          final selectable = options.classes.where((c) => !c.isFull).toList();
          if (selectable.isEmpty) {
            _block = _Block.unavailable;
            _stage = _Stage.blocked;
            return;
          }
          final kept = selectable.where((c) => c.id == keepClassId);
          final same = selectable.where((c) => c.sameShift);
          _selectedClassId = kept.isNotEmpty
              ? kept.first.id
              : same.isNotEmpty
                  ? same.first.id
                  : selectable.first.id;
          _stage = _Stage.classes;
          break;
        case 'FINANCIAL_BLOCK':
          _block = _Block.financial;
          _stage = _Stage.blocked;
          break;
        case 'ALREADY_REQUESTED':
        case 'APPROVED':
          _block = _Block.already;
          _stage = _Stage.blocked;
          break;
        default:
          _block = _Block.unavailable;
          _stage = _Stage.blocked;
      }
    });
  }

  Future<void> _submit() async {
    final token = _token;
    final classId = _selectedClassId;
    if (token == null || classId == null || !_consent || _busy) return;
    setState(() => _busy = true);
    try {
      final receipt = await _service.submit(widget.schoolId, token, classId);
      if (!mounted) return;
      setState(() {
        _receipt = receipt;
        _stage = _Stage.done;
      });
    } on PublicReEnrollmentException catch (error) {
      if (!mounted) return;
      if (error.code == 'SESSION_EXPIRED') {
        setState(() {
          _cpfController.clear();
          _stage = _Stage.guardian;
        });
        _toast(error.message);
      } else if (error.code == 'TARGET_CLASS_FULL') {
        _toast(error.message);
        try {
          final options = await _service.fetchOptions(widget.schoolId, token);
          if (mounted) _applyOptions(options);
        } on PublicReEnrollmentException catch (_) {
          if (mounted) setState(() => _stage = _Stage.classes);
        }
      } else if (error.code == 'RE_ENROLLMENT_FINANCIAL_BLOCK') {
        setState(() {
          _block = _Block.financial;
          _stage = _Stage.blocked;
        });
      } else {
        _toast(error.message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _restart() {
    setState(() {
      _nameController.clear();
      _cpfController.clear();
      _identity = null;
      _guardian = null;
      _token = null;
      _options = null;
      _selectedClassId = null;
      _receipt = null;
      _consent = false;
      _block = null;
      _inlineError = null;
      _stage = _context?.isOpen == true ? _Stage.name : _Stage.blocked;
      if (_stage == _Stage.blocked) _block = _Block.closed;
    });
  }

  void _back() {
    setState(() {
      _inlineError = null;
      switch (_stage) {
        case _Stage.guardian:
          _stage = _Stage.name;
          break;
        case _Stage.classes:
          _cpfController.clear();
          _stage = _Stage.guardian;
          break;
        case _Stage.review:
          _stage = _Stage.classes;
          break;
        case _Stage.blocked:
          if (_block == _Block.cpfMismatch) {
            _cpfController.clear();
            _stage = _Stage.guardian;
          } else {
            _restart();
          }
          break;
        default:
          break;
      }
    });
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _contactSchool() async {
    final digits = (_context?.contactPhone ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.length < 10) {
      _toast('Procure a secretaria da escola para ajudar com a rematrícula.');
      return;
    }
    final phone = digits.length <= 11 ? '55$digits' : digits;
    final student = _options?.studentFullName ?? _nameController.text.trim();
    final text = Uri.encodeComponent(
        'Olá! Preciso de ajuda com a rematrícula $_year${student.isEmpty ? '' : ' de $student'}.');
    final ok = await launchUrl(Uri.parse('https://wa.me/$phone?text=$text'),
        mode: LaunchMode.externalApplication);
    if (!ok && mounted) _toast('Não foi possível abrir o WhatsApp.');
  }

  void _openApp() => context.go('/');

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final p = _p;
    final theme = ThemeData(
      useMaterial3: true,
      brightness: p.isDark ? Brightness.dark : Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: _brand,
        brightness: p.isDark ? Brightness.dark : Brightness.light,
      ).copyWith(primary: _brand, surface: p.sheet),
      scaffoldBackgroundColor: p.sheet,
      textTheme: GoogleFonts.interTextTheme(),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: _brand,
        selectionColor: _brand.withValues(alpha: 0.25),
        selectionHandleColor: _brand,
      ),
    );
    return Theme(
      data: theme,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: p.sheet,
          body: AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            switchInCurve: Curves.easeOut,
            child: KeyedSubtree(
              key: ValueKey('${_stage.name}-${_block?.name}'),
              child: _buildStage(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStage() {
    switch (_stage) {
      case _Stage.loading:
        return const ColoredBox(
          color: _navy,
          child: Center(
            child: CircularProgressIndicator(color: Colors.white),
          ),
        );
      case _Stage.loadError:
        return _frame(
          hero: _hero(big: true, showBack: false, showSchool: false),
          body: _blockedBody(
            icon: Icons.wifi_off_rounded,
            soft: _p.indigoSoft,
            strong: _p.indigoText,
            tag: 'LINK INDISPONÍVEL',
            title: 'Não conseguimos abrir a rematrícula',
            text: _loadError ?? 'Tente novamente em instantes.',
          ),
          footer: [
            _CtaButton(
                label: 'Tentar de novo',
                icon: Icons.refresh_rounded,
                onPressed: _loadContext)
          ],
        );
      case _Stage.name:
        return _nameStage();
      case _Stage.guardian:
        return _guardianStage();
      case _Stage.classes:
        return _classesStage();
      case _Stage.review:
        return _reviewStage();
      case _Stage.done:
        return _SuccessView(
          palette: _p,
          schoolName: _schoolName,
          logoUrl: _context?.logoUrl,
          receipt: _receipt!,
          studentFirstName: _options?.studentFirstName ?? '',
          onAnother: _restart,
          onOpenApp: _openApp,
          footerSignature: _signature(),
        );
      case _Stage.blocked:
        return _blockedStage();
    }
  }

  // Page frame: navy hero, white sheet overlapping it, fixed footer.
  Widget _frame({
    required Widget hero,
    required Widget body,
    required List<Widget> footer,
  }) {
    final p = _p;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    hero,
                    Transform.translate(
                      offset: const Offset(0, -24),
                      child: Container(
                        decoration: BoxDecoration(
                          color: p.sheet,
                          borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(24)),
                        ),
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                        child: body,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: p.sheet,
                border: Border(top: BorderSide(color: p.footerBorder)),
              ),
              padding: EdgeInsets.fromLTRB(
                  20, 14, 20, 12 + MediaQuery.paddingOf(context).bottom),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ...footer.expand((w) => [w, const SizedBox(height: 10)]),
                  _signature(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _signature() {
    final p = _p;
    return Semantics(
      label: 'Rematrícula online com AcademyHub',
      child: ExcludeSemantics(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('Rematrícula online com ',
                style: _inter(p.muted, 11, weight: FontWeight.w600)),
            Opacity(
              opacity: 0.75,
              child: SvgPicture.asset(
                'lib/assets/logo_chapeu_academy.svg',
                width: 19,
                height: 16,
                colorFilter: p.isDark
                    ? const ColorFilter.mode(Color(0xFFCBD5E1), BlendMode.srcIn)
                    : null,
              ),
            ),
            const SizedBox(width: 5),
            Text('AcademyHub',
                style: _inter(p.textSecondary, 11, weight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }

  Widget _hero(
      {bool big = false, bool showBack = true, bool showSchool = true}) {
    final ctx = _context;
    final topPadding = MediaQuery.paddingOf(context).top;
    return ClipRect(
      child: Stack(
        children: [
          const Positioned.fill(child: ColoredBox(color: _navy)),
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _ArcsPainter(
                  size: big ? 230 : 190,
                  right: big ? -80 : -70,
                  top: big ? -90 : -100,
                  opacity: big ? 0.9 : 0.55,
                ),
              ),
            ),
          ),
          Padding(
            padding:
                EdgeInsets.fromLTRB(16, 12 + topPadding, 16, big ? 44 : 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (showBack)
                      _HeroIconButton(
                        icon: Icons.arrow_back_rounded,
                        tooltip: 'Voltar',
                        onPressed: _back,
                        background: Colors.white.withValues(alpha: 0.12),
                      )
                    else
                      const SizedBox(width: 44, height: 44),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: _navy,
                        borderRadius: BorderRadius.circular(99),
                        border:
                            Border.all(color: _yellow.withValues(alpha: 0.35)),
                      ),
                      child: Text('REMATRÍCULA $_year',
                          style: _inter(_yellow, 12, weight: FontWeight.w800)
                              .copyWith(letterSpacing: 0.96)),
                    ),
                    const Spacer(),
                    _HeroIconButton(
                      icon: _isDark
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                      tooltip:
                          _isDark ? 'Ativar modo claro' : 'Ativar modo escuro',
                      onPressed: _toggleTheme,
                      background: _navy.withValues(alpha: 0.85),
                    ),
                  ],
                ),
                if (showSchool) ...[
                  SizedBox(height: big ? 14 : 12),
                  big ? _bigBrand(ctx) : _compactBrand(),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bigBrand(PublicReEnrollmentContext? ctx) {
    final end = ctx?.endDate;
    return Column(
      children: [
        _SchoolLogo(url: ctx?.logoUrl, name: _schoolName, size: 104, ring: 6),
        const SizedBox(height: 10),
        Text(_schoolName,
            textAlign: TextAlign.center, style: _title(Colors.white, 20)),
        if (end != null) ...[
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.calendar_month_outlined,
                  size: 15, color: _heroMuted),
              const SizedBox(width: 6),
              Text(
                  'Rematrícula aberta até ${DateFormat('dd/MM/yyyy').format(end)}',
                  style: _inter(_heroMuted, 13)),
            ],
          ),
        ],
      ],
    );
  }

  Widget _compactBrand() {
    return Row(
      children: [
        _SchoolLogo(
            url: _context?.logoUrl, name: _schoolName, size: 56, ring: 4),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_schoolName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: _title(Colors.white, 17)),
              const SizedBox(height: 2),
              Text('Rematrícula para o ano letivo de $_year',
                  style: _inter(_heroMuted, 12)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _heading(String title, String? subtitle, {double size = 24}) {
    final p = _p;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
            header: true, child: Text(title, style: _title(p.text, size))),
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Text(subtitle, style: _inter(p.textSecondary, 14, height: 1.5)),
        ],
      ],
    );
  }

  Widget _gap(double h) => SizedBox(height: h);

  // ---------------------------------------------------------------- A1

  Widget _nameStage() {
    final p = _p;
    return _frame(
      hero: _hero(big: true, showBack: false),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Stepper(current: 0),
          _gap(16),
          _heading('Vamos garantir a vaga da criança em $_year',
              'Para quem já estuda aqui. Leva menos de 1 minuto, sem senha.'),
          _gap(16),
          _InputField(
            palette: p,
            label: 'Nome completo da criança',
            icon: Icons.face_outlined,
            controller: _nameController,
            focusNode: _nameFocus,
            hint: 'Ex.: Ana Clara Souza Silva',
            helper: 'Como está no cadastro da escola, sem abreviar.',
            error: _inlineError,
            valid: _nameReady,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.go,
            autofillHints: const [AutofillHints.name],
            onSubmitted: (_) => _identify(),
          ),
          _gap(16),
          _InfoBox(
            palette: p,
            icon: Icons.verified_user_outlined,
            background: p.indigoSoft,
            foreground: p.indigoText,
            iconBackground: p.isDark ? const Color(0xFF111827) : Colors.white,
            text:
                'No próximo passo você escolhe um responsável cadastrado e confirma com o CPF dele.',
          ),
        ],
      ),
      footer: [
        _CtaButton(
          label: 'Continuar',
          icon: Icons.arrow_forward_rounded,
          loading: _busy,
          onPressed: _nameReady ? _identify : null,
        ),
        _LinkLine(
          palette: p,
          prefix: 'Aluno novo? ',
          action: 'Fazer matrícula',
          onTap: () => context.go('/matricula-web/${widget.schoolId}'),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------- A2

  Widget _guardianStage() {
    final p = _p;
    final identity = _identity;
    final guardian = _guardian;
    final guardians = identity?.guardians ?? const [];
    final childName = _nameController.text.trim();
    String? cpfError = _inlineError;
    if (cpfError == null &&
        guardian != null &&
        _cpfComplete &&
        !_cpfMatchesEnd) {
      cpfError =
          'Esse CPF não termina em ${guardian.cpfEnd}. Confira se escolheu o responsável certo.';
    }
    return _frame(
      hero: _hero(),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Stepper(current: 1),
          _gap(14),
          Semantics(
              header: true,
              child: Text('Quem vai confirmar?', style: _title(p.text, 24))),
          _gap(4),
          Row(
            children: [
              Flexible(
                child: Text.rich(
                  TextSpan(children: [
                    const TextSpan(text: 'Responsáveis de '),
                    TextSpan(
                        text: childName,
                        style: TextStyle(
                            color: p.text, fontWeight: FontWeight.w700)),
                  ]),
                  style: _inter(p.textSecondary, 14, height: 1.5),
                ),
              ),
              IconButton(
                tooltip: 'Alterar nome da criança',
                onPressed: _back,
                icon: Icon(Icons.edit_outlined, size: 18, color: p.greenStrong),
              ),
            ],
          ),
          _gap(6),
          Semantics(
            label: 'Responsáveis cadastrados',
            child: Column(
              children: [
                for (var i = 0; i < guardians.length; i++) ...[
                  _GuardianCard(
                    palette: p,
                    guardian: guardians[i],
                    tone: i,
                    selected: guardian?.key == guardians[i].key,
                    onTap: () {
                      setState(() {
                        if (_guardian?.key != guardians[i].key) {
                          _cpfController.clear();
                        }
                        _guardian = guardians[i];
                        _inlineError = null;
                      });
                      _cpfFocus.requestFocus();
                    },
                  ),
                  if (i < guardians.length - 1) _gap(8),
                ],
              ],
            ),
          ),
          _gap(14),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            child: guardian == null
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text('Toque no responsável que vai confirmar.',
                        style: _inter(p.muted, 13)),
                  )
                : _InputField(
                    palette: p,
                    label:
                        'Digite o CPF de ${guardian.firstName} para confirmar',
                    icon: Icons.badge_outlined,
                    controller: _cpfController,
                    focusNode: _cpfFocus,
                    hint: '000.000.000-00',
                    helper:
                        'O CPF precisa terminar em ${guardian.cpfEnd}. Usamos só para conferir o vínculo.',
                    error: cpfError,
                    valid: _cpfMatchesEnd,
                    mono: true,
                    keyboardType: TextInputType.number,
                    inputFormatters: [_cpfMask],
                    textInputAction: TextInputAction.go,
                    onSubmitted: (_) => _verify(),
                  ),
          ),
        ],
      ),
      footer: [
        _CtaButton(
          label: 'Ver turmas de $_year',
          icon: Icons.search_rounded,
          loading: _busy,
          onPressed: _cpfMatchesEnd ? _verify : null,
        ),
        _LinkLine(
          palette: p,
          prefix: 'Responsável não aparece? ',
          action: 'Falar com a secretaria',
          onTap: _contactSchool,
        ),
      ],
    );
  }

  // ---------------------------------------------------------------- A3

  Widget _classesStage() {
    final p = _p;
    final options = _options!;
    final grade = options.targetGrade ?? 'próxima série';
    final firstName = options.studentFirstName.isEmpty
        ? 'a criança'
        : options.studentFirstName;
    return _frame(
      hero: _hero(),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Stepper(current: 2),
          _gap(14),
          _FoundCard(
            palette: p,
            initials: _initials(options.studentFullName),
            title: 'Encontramos $firstName!',
            subtitle: options.currentClassName == null
                ? '$grade em $_year'
                : '${options.currentClassName} em $_fromYear → ${grade.toLowerCase()} em $_year',
          ),
          _gap(14),
          _heading(
              'Escolha a turma de $_year',
              [
                'Turmas do ${grade.toLowerCase()}',
                if ((options.targetLevel ?? '').isNotEmpty) options.targetLevel
              ].join(' · '),
              size: 22),
          _gap(14),
          for (final item in options.classes) ...[
            _ClassCard(
              palette: p,
              item: item,
              fromYear: _fromYear,
              selected: item.id == _selectedClassId,
              onTap: item.isFull
                  ? null
                  : () => setState(() => _selectedClassId = item.id),
            ),
            _gap(10),
          ],
        ],
      ),
      footer: [
        _CtaButton(
          label: 'Continuar',
          icon: Icons.arrow_forward_rounded,
          onPressed: _selectedClassId == null
              ? null
              : () => setState(() => _stage = _Stage.review),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------- A4

  Widget _reviewStage() {
    final p = _p;
    final options = _options!;
    final chosen = options.classes.firstWhere((c) => c.id == _selectedClassId);
    return _frame(
      hero: _hero(),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Stepper(current: 3),
          _gap(14),
          _heading('Tudo certo?', 'Confira antes de enviar para a secretaria.',
              size: 25),
          _gap(14),
          Container(
            decoration: BoxDecoration(
              color: p.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: p.border, width: 1.5),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  color: p.isDark
                      ? const Color(0xFF2B2410)
                      : const Color(0xFFFFF8E1),
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor:
                            p.isDark ? const Color(0xFF111827) : Colors.white,
                        child: Text(_initials(options.studentFullName),
                            style: _inter(p.amberText, 15,
                                weight: FontWeight.w800)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(options.studentFullName,
                                style: _inter(p.text, 15,
                                    weight: FontWeight.w800)),
                            if (options.guardianMaskedCpf != null)
                              Text(
                                  'Confirmado pelo CPF ${options.guardianMaskedCpf}',
                                  style: _inter(p.amberText, 12)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                  child: Column(
                    children: [
                      _TicketRow(
                          palette: p,
                          icon: Icons.calendar_month_outlined,
                          label: 'Ano letivo',
                          value: '$_year'),
                      _TicketRow(
                          palette: p,
                          icon: Icons.school_outlined,
                          label: 'Turma',
                          value: chosen.name),
                      _TicketRow(
                          palette: p,
                          icon: _shiftIcon(chosen.shift),
                          label: 'Turno',
                          value: chosen.shift.isEmpty ? '—' : chosen.shift),
                      _TicketRow(
                        palette: p,
                        icon: Icons.payments_outlined,
                        label: 'Mensalidade',
                        value: chosen.monthlyFee == null
                            ? 'A confirmar'
                            : _money(chosen.monthlyFee!),
                        last: true,
                      ),
                    ],
                  ),
                ),
                Material(
                  color: p.surfaceAlt,
                  child: InkWell(
                    onTap: () => setState(() => _stage = _Stage.classes),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 46),
                      decoration: BoxDecoration(
                        border: Border(
                            top: BorderSide(color: p.border, width: 1.5)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.edit_outlined,
                              size: 16, color: p.greenStrong),
                          const SizedBox(width: 6),
                          Text('Trocar turma',
                              style: _inter(p.greenStrong, 14,
                                  weight: FontWeight.w800)),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          _gap(14),
          Material(
            color: p.surfaceAlt,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => setState(() => _consent = !_consent),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: Checkbox(
                        value: _consent,
                        activeColor: _cta,
                        onChanged: (value) =>
                            setState(() => _consent = value ?? false),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Estou ciente de que a vaga é confirmada depois que a secretaria aprovar a rematrícula.',
                        style: _inter(p.chipText, 13, height: 1.45),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      footer: [
        _CtaButton(
          label: 'Enviar rematrícula',
          icon: Icons.check_rounded,
          loading: _busy,
          onPressed: _consent ? _submit : null,
        ),
      ],
    );
  }

  // ---------------------------------------------------------------- states

  Widget _blockedStage() {
    final p = _p;
    final options = _options;
    final firstName = options?.studentFirstName.isNotEmpty == true
        ? options!.studentFirstName
        : 'a criança';
    switch (_block) {
      case _Block.cpfMismatch:
        final left = _attemptsLeft ?? 0;
        return _frame(
          hero: _hero(),
          body: _blockedBody(
            icon: Icons.warning_amber_rounded,
            soft: p.amberSoft,
            strong: p.amberText,
            tag: 'CPF NÃO CONFERE',
            title: 'Não conseguimos confirmar',
            text:
                'Confira se o CPF digitado é mesmo de ${_guardian?.firstName ?? 'o responsável escolhido'} e tente de novo.',
            boxIcon: Icons.lock_outline_rounded,
            boxSoft: p.indigoSoft,
            boxStrong: p.indigoText,
            boxText: left > 0
                ? 'Você ainda tem $left ${left == 1 ? 'tentativa' : 'tentativas'}. Depois disso, aguarde 15 minutos.'
                : 'Por segurança, aguarde 15 minutos para tentar de novo.',
          ),
          footer: [
            _CtaButton(
                label: 'Tentar de novo',
                icon: Icons.arrow_forward_rounded,
                onPressed: _back),
            _GhostButton(
                palette: p,
                label: 'Falar com a secretaria',
                icon: Icons.chat_bubble_outline_rounded,
                onPressed: _contactSchool),
          ],
        );
      case _Block.financial:
        final count = options?.overdueCount ?? 0;
        return _frame(
          hero: _hero(),
          body: _blockedBody(
            icon: Icons.account_balance_wallet_outlined,
            soft: p.redSoft,
            strong: p.redText,
            tag: 'PENDÊNCIA FINANCEIRA',
            title: 'Há mensalidades em aberto',
            text: count > 0
                ? 'Para rematricular, é preciso regularizar ${count == 1 ? 'a parcela vencida' : 'as $count parcelas vencidas'} de $_fromYear.'
                : 'Para rematricular, é preciso regularizar as parcelas vencidas de $_fromYear.',
            boxIcon: Icons.phone_iphone_rounded,
            boxSoft: p.redSoft,
            boxStrong: p.redText,
            boxText:
                'Valores e pagamento por Pix ficam no app, em Mensalidades.',
          ),
          footer: [
            _CtaButton(
                label: 'Ver mensalidades no app',
                icon: Icons.arrow_forward_rounded,
                onPressed: _openApp),
            _GhostButton(
                palette: p,
                label: 'Falar com o financeiro',
                icon: Icons.chat_bubble_outline_rounded,
                onPressed: _contactSchool),
          ],
        );
      case _Block.already:
        final request = options?.request;
        final approved =
            request?.status == 'APPROVED' || options?.eligibility == 'APPROVED';
        final details = [
          if (request?.protocol != null) 'Protocolo ${request!.protocol}',
          if (request?.createdAt != null)
            'enviada em ${DateFormat('dd/MM/yyyy').format(request!.createdAt!)}',
          approved ? 'Aprovada' : 'Em análise',
        ].join(' · ');
        return _frame(
          hero: _hero(),
          body: _blockedBody(
            icon: approved
                ? Icons.verified_outlined
                : Icons.hourglass_empty_rounded,
            soft: p.greenSoft,
            strong: p.greenStrong,
            tag: approved ? 'JÁ APROVADA' : 'JÁ SOLICITADA',
            title:
                'A rematrícula de $firstName já foi ${approved ? 'aprovada' : 'enviada'}',
            text: approved
                ? 'Está tudo certo para $_year. Os próximos passos aparecem no app.'
                : '${(request?.targetClassName ?? '').isEmpty ? '' : '${request!.targetClassName}. '}A secretaria está analisando e avisa pelo app.',
            boxIcon: Icons.description_outlined,
            boxSoft: p.greenSoft,
            boxStrong: p.greenText,
            boxText: details,
          ),
          footer: [
            _CtaButton(
                label: 'Acompanhar pelo app',
                icon: Icons.phone_iphone_rounded,
                onPressed: _openApp),
            _GhostButton(
                palette: p,
                label: 'Rematricular outro filho',
                icon: Icons.add_rounded,
                onPressed: _restart),
          ],
        );
      case _Block.closed:
        final initial = _identity == null;
        return _frame(
          hero: _hero(big: initial, showBack: !initial),
          body: _blockedBody(
            icon: Icons.event_busy_outlined,
            soft: p.indigoSoft,
            strong: p.indigoText,
            tag: 'PERÍODO FECHADO',
            title: 'A rematrícula online não está aberta',
            text: 'O período de rematrícula ainda não começou ou já terminou.',
            boxIcon: Icons.chat_bubble_outline_rounded,
            boxSoft: p.chip,
            boxStrong: p.chipText,
            boxText: 'A secretaria pode ajudar a reservar a vaga.',
          ),
          footer: [
            _CtaButton(
                label: 'Falar com a secretaria',
                icon: Icons.chat_bubble_outline_rounded,
                onPressed: _contactSchool),
          ],
        );
      case _Block.unavailable:
      case null:
        final eligibility = options?.eligibility ?? '';
        final grade = (options?.targetGrade ?? 'próxima série').toLowerCase();
        late final String title;
        late final String text;
        if (eligibility == 'TERMINAL_PROGRESSION') {
          title = '${_capitalize(firstName)} concluiu a última série da escola';
          text =
              'Para continuar os estudos aqui, a secretaria precisa verificar as opções com você.';
        } else if (eligibility == 'NO_ACTIVE_ENROLLMENT') {
          title = 'Não encontramos a matrícula de $_fromYear';
          text =
              'A rematrícula online é para quem tem matrícula ativa neste ano letivo.';
        } else if (eligibility == 'REJECTED') {
          title = 'A rematrícula precisa da secretaria';
          text =
              'A última solicitação não foi aprovada. Fale com a secretaria para entender o motivo.';
        } else if (eligibility == 'NO_ACADEMIC_PROGRESSION') {
          title = 'A rematrícula precisa da secretaria';
          text = 'A série de $_year ainda não foi configurada pela escola.';
        } else {
          title = 'As turmas de $_year ainda não estão prontas';
          text =
              'A escola ainda está organizando as turmas e os valores do $grade. Tente de novo em alguns dias.';
        }
        return _frame(
          hero: _hero(),
          body: _blockedBody(
            icon: Icons.event_note_outlined,
            soft: p.indigoSoft,
            strong: p.indigoText,
            tag: 'REMATRÍCULA ONLINE INDISPONÍVEL',
            title: title,
            text: text,
            boxIcon: Icons.chat_bubble_outline_rounded,
            boxSoft: p.chip,
            boxStrong: p.chipText,
            boxText: 'A secretaria pode ajudar a reservar a vaga.',
          ),
          footer: [
            _CtaButton(
                label: 'Falar com a secretaria',
                icon: Icons.chat_bubble_outline_rounded,
                onPressed: _contactSchool),
            _GhostButton(
                palette: p,
                label: 'Voltar ao início',
                icon: Icons.arrow_back_rounded,
                onPressed: _restart),
          ],
        );
    }
  }

  Widget _blockedBody({
    required IconData icon,
    required Color soft,
    required Color strong,
    required String tag,
    required String title,
    required String text,
    IconData? boxIcon,
    Color? boxSoft,
    Color? boxStrong,
    String? boxText,
  }) {
    final p = _p;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _gap(8),
        Center(
          child: Transform.rotate(
            angle: -4 * math.pi / 180,
            child: Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                  color: soft, borderRadius: BorderRadius.circular(24)),
              child: Icon(icon, size: 36, color: strong),
            ),
          ),
        ),
        _gap(16),
        Text(tag,
            textAlign: TextAlign.center,
            style: _inter(strong, 11, weight: FontWeight.w800)
                .copyWith(letterSpacing: 0.9)),
        _gap(10),
        Semantics(
          header: true,
          child: Text(title,
              textAlign: TextAlign.center, style: _title(p.text, 23)),
        ),
        _gap(10),
        Text(text,
            textAlign: TextAlign.center,
            style: _inter(p.textSecondary, 14, height: 1.55)),
        if (boxText != null) ...[
          _gap(18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
                color: boxSoft, borderRadius: BorderRadius.circular(14)),
            child: Row(
              children: [
                Icon(boxIcon, size: 20, color: boxStrong),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(boxText,
                      style: _inter(boxStrong!, 13,
                          weight: FontWeight.w600, height: 1.45)),
                ),
              ],
            ),
          ),
        ],
        _gap(12),
      ],
    );
  }
}

// ------------------------------------------------------------------ helpers

String _initials(String name) {
  final parts =
      name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  return (parts.first[0] + (parts.length > 1 ? parts[1][0] : '')).toUpperCase();
}

String _capitalize(String value) =>
    value.isEmpty ? value : value[0].toUpperCase() + value.substring(1);

String _money(double value) =>
    NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$').format(value);

String _shiftKey(String shift) {
  final s = shift.toLowerCase();
  if (s.contains('integral')) return 'i';
  if (s.contains('vesp') || s.contains('tarde')) return 'v';
  if (s.contains('not')) return 'n';
  return 'm';
}

IconData _shiftIcon(String shift) {
  switch (_shiftKey(shift)) {
    case 'v':
      return Icons.wb_twilight_rounded;
    case 'i':
      return Icons.schedule_rounded;
    case 'n':
      return Icons.nightlight_outlined;
    default:
      return Icons.wb_sunny_outlined;
  }
}

class _ArcsPainter extends CustomPainter {
  final double size;
  final double right;
  final double top;
  final double opacity;

  const _ArcsPainter({
    required this.size,
    required this.right,
    required this.top,
    required this.opacity,
  });

  @override
  void paint(Canvas canvas, Size area) {
    for (var i = 0; i < _arcColors.length; i++) {
      final s = size - i * 28;
      final off = i * 14;
      final left = area.width - (right + off) - s;
      final t = top + off;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 12
        ..color = _arcColors[i].withValues(alpha: opacity);
      canvas.drawCircle(Offset(left + s / 2, t + s / 2), s / 2 - 6, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ArcsPainter old) =>
      old.size != size || old.opacity != opacity;
}

class _HeroIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Color background;

  const _HeroIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    required this.background,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onPressed,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icon,
                color: Colors.white, size: 21, semanticLabel: tooltip),
          ),
        ),
      ),
    );
  }
}

class _SchoolLogo extends StatelessWidget {
  final String? url;
  final String name;
  final double size;
  final double ring;

  const _SchoolLogo({
    required this.url,
    required this.name,
    required this.size,
    required this.ring,
  });

  @override
  Widget build(BuildContext context) {
    final fallback = Center(
      child: Text(
        _initials(name),
        style: GoogleFonts.baloo2(
            fontSize: size * 0.34, fontWeight: FontWeight.w800, color: _navy),
      ),
    );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
              color: Colors.white.withValues(alpha: 0.18), spreadRadius: ring),
          if (size > 80)
            BoxShadow(
                color: const Color(0xFF0A0F32).withValues(alpha: 0.35),
                blurRadius: 24,
                offset: const Offset(0, 10)),
        ],
      ),
      padding: EdgeInsets.all(size * 0.09),
      child: ClipOval(
        child: url == null
            ? fallback
            : Image.network(
                url!,
                fit: BoxFit.contain,
                semanticLabel: 'Logo da $name',
                errorBuilder: (_, __, ___) => fallback,
              ),
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  final int current;
  const _Stepper({required this.current});

  static const _steps = [
    (Icons.face_outlined, 'Criança'),
    (Icons.badge_outlined, 'Responsável'),
    (Icons.school_outlined, 'Turma'),
    (Icons.flag_outlined, 'Confirmar'),
  ];

  @override
  Widget build(BuildContext context) {
    final p = _Palette(Theme.of(context).brightness == Brightness.dark);
    return Semantics(
      label: 'Etapa ${current + 1} de 4: ${_steps[current].$2}',
      child: ExcludeSemantics(
        child: LayoutBuilder(builder: (context, constraints) {
          final w = constraints.maxWidth;
          return Stack(
            children: [
              Positioned(
                left: w * 0.125,
                right: w * 0.125,
                top: 17,
                child: Container(
                  height: 3,
                  decoration: BoxDecoration(
                      color: p.border, borderRadius: BorderRadius.circular(9)),
                ),
              ),
              Positioned(
                left: w * 0.125,
                top: 17,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: w * 0.75 * current / 3),
                  duration: const Duration(milliseconds: 450),
                  curve: Curves.easeOutCubic,
                  builder: (_, value, __) => Container(
                    width: value,
                    height: 3,
                    decoration: BoxDecoration(
                        color: _brand, borderRadius: BorderRadius.circular(9)),
                  ),
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < _steps.length; i++)
                    Expanded(
                      child: Column(
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: i < current
                                  ? _brand
                                  : i == current
                                      ? p.stepCurrent
                                      : p.card,
                              border: Border.all(
                                width: 2,
                                color: i < current
                                    ? _brand
                                    : i == current
                                        ? p.stepCurrent
                                        : p.borderStrong,
                              ),
                              boxShadow: i == current
                                  ? [
                                      BoxShadow(
                                          color: p.stepRing, spreadRadius: 4)
                                    ]
                                  : null,
                            ),
                            child: Icon(
                              i < current ? Icons.check_rounded : _steps[i].$1,
                              size: 18,
                              color: i <= current ? Colors.white : p.muted,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _steps[i].$2,
                            style: _inter(
                              i < current
                                  ? p.greenStrong
                                  : i == current
                                      ? (p.isDark ? p.indigoText : _navy)
                                      : p.muted,
                              11,
                              weight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          );
        }),
      ),
    );
  }
}

class _InputField extends StatelessWidget {
  final _Palette palette;
  final String label;
  final IconData icon;
  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;
  final String helper;
  final String? error;
  final bool valid;
  final bool mono;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final TextCapitalization textCapitalization;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onSubmitted;

  const _InputField({
    required this.palette,
    required this.label,
    required this.icon,
    required this.controller,
    required this.focusNode,
    required this.hint,
    required this.helper,
    this.error,
    this.valid = false,
    this.mono = false,
    this.keyboardType,
    this.inputFormatters,
    this.textCapitalization = TextCapitalization.none,
    this.textInputAction,
    this.autofillHints,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return ListenableBuilder(
      listenable: focusNode,
      builder: (context, _) {
        final active = focusNode.hasFocus;
        final hasError = error != null;
        final borderColor = hasError
            ? p.redText
            : active || valid
                ? _brand
                : p.borderStrong;
        final tinted = active || valid;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(label, style: _inter(p.text, 14, weight: FontWeight.w800)),
            const SizedBox(height: 8),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: 62,
              padding: const EdgeInsets.fromLTRB(8, 0, 12, 0),
              decoration: BoxDecoration(
                color: p.card,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                    color: borderColor, width: active || hasError ? 2 : 1.5),
                boxShadow: active
                    ? [
                        BoxShadow(
                          color: (hasError ? p.redText : _brand)
                              .withValues(alpha: 0.14),
                          spreadRadius: 4,
                        )
                      ]
                    : null,
              ),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: hasError
                          ? p.redSoft
                          : tinted
                              ? p.greenSoft
                              : p.chip,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(icon,
                        size: 22,
                        color: hasError
                            ? p.redText
                            : tinted
                                ? p.greenStrong
                                : p.textSecondary),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: controller,
                      focusNode: focusNode,
                      keyboardType: keyboardType,
                      inputFormatters: inputFormatters,
                      textCapitalization: textCapitalization,
                      textInputAction: textInputAction,
                      autofillHints: autofillHints,
                      onSubmitted: onSubmitted,
                      autocorrect: false,
                      enableSuggestions: !mono,
                      style: GoogleFonts.inter(
                        fontSize: mono ? 18 : 17,
                        fontWeight: FontWeight.w600,
                        letterSpacing: mono ? 1.0 : 0,
                        color: p.text,
                      ),
                      decoration: InputDecoration(
                        isCollapsed: true,
                        border: InputBorder.none,
                        hintText: hint,
                        hintStyle: GoogleFonts.inter(
                          fontSize: mono ? 18 : 16,
                          fontWeight: FontWeight.w500,
                          color: p.muted.withValues(alpha: 0.7),
                        ),
                      ),
                    ),
                  ),
                  AnimatedScale(
                    scale: valid && !hasError ? 1 : 0,
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutBack,
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: const BoxDecoration(
                          color: _brand, shape: BoxShape.circle),
                      child: const Icon(Icons.check_rounded,
                          size: 16, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                      hasError
                          ? Icons.error_outline_rounded
                          : Icons.info_outline_rounded,
                      size: 14,
                      color: hasError ? p.redText : p.muted),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    error ?? helper,
                    style: _inter(hasError ? p.redText : p.muted, 12,
                        weight: hasError ? FontWeight.w600 : FontWeight.w400,
                        height: 1.45),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _InfoBox extends StatelessWidget {
  final _Palette palette;
  final IconData icon;
  final Color background;
  final Color foreground;
  final Color iconBackground;
  final String text;

  const _InfoBox({
    required this.palette,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.iconBackground,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
          color: background, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
                color: iconBackground, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, size: 20, color: foreground),
          ),
          const SizedBox(width: 12),
          Expanded(
              child: Text(text, style: _inter(foreground, 13, height: 1.45))),
        ],
      ),
    );
  }
}

class _CtaButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool loading;

  const _CtaButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = _Palette(Theme.of(context).brightness == Brightness.dark);
    final enabled = onPressed != null && !loading;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      height: 56,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: enabled
            ? [
                BoxShadow(
                    color: _cta.withValues(alpha: 0.28),
                    blurRadius: 18,
                    offset: const Offset(0, 8))
              ]
            : null,
      ),
      child: FilledButton(
        onPressed: enabled ? onPressed : null,
        style: FilledButton.styleFrom(
          backgroundColor: _cta,
          disabledBackgroundColor: loading ? _cta : p.disabledCta,
          foregroundColor: Colors.white,
          disabledForegroundColor: Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle:
              GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        child: loading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                    strokeWidth: 2.6, color: Colors.white),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
                  const SizedBox(width: 10),
                  Icon(icon, size: 20),
                ],
              ),
      ),
    );
  }
}

class _GhostButton extends StatelessWidget {
  final _Palette palette;
  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  const _GhostButton({
    required this.palette,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return SizedBox(
      height: 50,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 18, color: p.chipText),
        label: Text(label),
        style: OutlinedButton.styleFrom(
          foregroundColor: p.text,
          backgroundColor: p.card,
          side: BorderSide(color: p.borderStrong, width: 1.5),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle:
              GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class _LinkLine extends StatelessWidget {
  final _Palette palette;
  final String prefix;
  final String action;
  final VoidCallback onTap;

  const _LinkLine({
    required this.palette,
    required this.prefix,
    required this.action,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(prefix, style: _inter(palette.textSecondary, 13)),
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            child: Text(action,
                style: _inter(palette.greenStrong, 13, weight: FontWeight.w800)
                    .copyWith(
                        decoration: TextDecoration.underline,
                        decorationColor: palette.greenStrong)),
          ),
        ),
      ],
    );
  }
}

class _GuardianCard extends StatelessWidget {
  final _Palette palette;
  final PublicReEnrollmentGuardian guardian;
  final int tone;
  final bool selected;
  final VoidCallback onTap;

  const _GuardianCard({
    required this.palette,
    required this.guardian,
    required this.tone,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final tones = [
      (p.pinkSoft, p.pinkText),
      (p.indigoSoft, p.indigoText),
      (p.amberSoft, p.amberText),
      (p.greenSoft, p.greenText),
    ];
    final (bg, fg) = tones[tone % tones.length];
    final relationship =
        guardian.relationship == 'Avó/Avô' ? 'Avó/Avô' : guardian.relationship;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      label: '${guardian.name}, $relationship, CPF final ${guardian.cpfEnd}',
      child: ExcludeSemantics(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            color: selected ? p.selected : p.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: selected ? _brand : p.border, width: selected ? 2 : 1.5),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 64),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 21,
                        backgroundColor: bg,
                        child: Text(guardian.initials,
                            style: _inter(fg, 14, weight: FontWeight.w800)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(guardian.name,
                                style: _inter(p.text, 15,
                                    weight: FontWeight.w800)),
                            const SizedBox(height: 2),
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 6,
                              children: [
                                Text(relationship,
                                    style: _inter(p.textSecondary, 12)),
                                Text('·', style: _inter(p.textSecondary, 12)),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.badge_outlined,
                                        size: 13, color: p.chipText),
                                    const SizedBox(width: 4),
                                    Text('CPF final ${guardian.cpfEnd}',
                                        style: _inter(p.chipText, 12,
                                            weight: FontWeight.w700)),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      _RadioDot(selected: selected, palette: p),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RadioDot extends StatelessWidget {
  final bool selected;
  final _Palette palette;
  const _RadioDot({required this.selected, required this.palette});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: selected ? _brand : palette.muted, width: 2),
      ),
      alignment: Alignment.center,
      child: AnimatedScale(
        scale: selected ? 1 : 0,
        duration: const Duration(milliseconds: 200),
        child: Container(
          width: 10,
          height: 10,
          decoration:
              const BoxDecoration(color: _brand, shape: BoxShape.circle),
        ),
      ),
    );
  }
}

class _FoundCard extends StatelessWidget {
  final _Palette palette;
  final String initials;
  final String title;
  final String subtitle;

  const _FoundCard({
    required this.palette,
    required this.initials,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final reduce = MediaQuery.of(context).disableAnimations;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduce ? 1 : 0, end: 1),
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOutBack,
      builder: (_, t, child) => Opacity(
        opacity: t.clamp(0, 1),
        child: Transform.scale(scale: 0.92 + 0.08 * t, child: child),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
            color: p.greenSoft, borderRadius: BorderRadius.circular(16)),
        child: Row(
          children: [
            SizedBox(
              width: 50,
              height: 50,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: p.amberSoft,
                    child: Text(initials,
                        style:
                            _inter(p.amberText, 14, weight: FontWeight.w800)),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: _brand,
                        shape: BoxShape.circle,
                        border: Border.all(color: p.greenSoft, width: 2),
                      ),
                      child: const Icon(Icons.check_rounded,
                          size: 12, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: _inter(p.greenText, 14, weight: FontWeight.w800)),
                  const SizedBox(height: 1),
                  Text(subtitle, style: _inter(p.greenText, 12)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClassCard extends StatelessWidget {
  final _Palette palette;
  final PublicReEnrollmentClass item;
  final int fromYear;
  final bool selected;
  final VoidCallback? onTap;

  const _ClassCard({
    required this.palette,
    required this.item,
    required this.fromYear,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final key = _shiftKey(item.shift);
    final (chipBg, chipFg) = switch (key) {
      'v' => (p.orangeSoft, p.orangeText),
      'i' || 'n' => (p.indigoSoft, p.indigoText),
      _ => (p.amberSoft, p.amberText),
    };
    final (status, pillBg, pillFg) = switch (item.availability) {
      PublicClassAvailability.full => ('Turma cheia', p.redSoft, p.redText),
      PublicClassAvailability.few => (
          'Últimas vagas',
          p.orangeSoft,
          p.orangeText
        ),
      PublicClassAvailability.open => (
          'Vagas abertas',
          p.greenSoft,
          p.greenText
        ),
    };
    final capacity = item.capacity;
    final available = item.available;
    int filled = 0;
    if (capacity != null && available != null && capacity > 0) {
      if (item.isFull) {
        filled = 0;
      } else if (item.availability == PublicClassAvailability.few) {
        filled = 1;
      } else {
        final ratio = available / capacity;
        filled = ratio > 0.5
            ? 4
            : ratio > 0.25
                ? 3
                : 2;
      }
    }
    final seats = available == null
        ? null
        : item.isFull
            ? 'sem vagas'
            : '$available ${available == 1 ? 'vaga' : 'vagas'}';
    final details = [
      if (item.shift.isNotEmpty) item.shift,
      if (seats != null) seats
    ].join(' · ');
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      enabled: !item.isFull,
      button: true,
      label:
          '${item.name}, $details, $status${item.monthlyFee == null ? '' : ', ${_money(item.monthlyFee!)} por mês'}',
      child: ExcludeSemantics(
        child: Opacity(
          opacity: item.isFull ? 0.62 : 1,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            decoration: BoxDecoration(
              color: item.isFull ? p.surfaceAlt : p.card,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                  color: selected ? _brand : p.border,
                  width: selected ? 2 : 1.5),
              boxShadow: selected
                  ? [
                      BoxShadow(
                          color: _brand.withValues(alpha: 0.16),
                          blurRadius: 22,
                          offset: const Offset(0, 10))
                    ]
                  : null,
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                            color: chipBg,
                            borderRadius: BorderRadius.circular(14)),
                        child: Icon(_shiftIcon(item.shift),
                            size: 24, color: chipFg),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(item.name,
                                      style: _inter(p.text, 16,
                                          weight: FontWeight.w800)),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                      color: pillBg,
                                      borderRadius: BorderRadius.circular(99)),
                                  child: Text(status,
                                      style: _inter(pillFg, 11,
                                          weight: FontWeight.w800)),
                                ),
                              ],
                            ),
                            if (details.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(details,
                                  style: _inter(p.textSecondary, 12,
                                      weight: FontWeight.w600)),
                            ],
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    item.monthlyFee == null
                                        ? 'Mensalidade a confirmar'
                                        : '${_money(item.monthlyFee!)}/mês',
                                    style: _inter(p.text, 13,
                                        weight: FontWeight.w800),
                                  ),
                                ),
                                if (capacity != null)
                                  Row(
                                    children: [
                                      for (var n = 0; n < 4; n++)
                                        Container(
                                          margin:
                                              const EdgeInsets.only(left: 3),
                                          width: 14,
                                          height: 6,
                                          decoration: BoxDecoration(
                                            borderRadius:
                                                BorderRadius.circular(9),
                                            color: n < filled
                                                ? (filled == 1
                                                    ? const Color(0xFFF7941D)
                                                    : _brand)
                                                : p.border,
                                          ),
                                        ),
                                    ],
                                  ),
                              ],
                            ),
                            if (item.sameShift) ...[
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Icon(Icons.auto_awesome_outlined,
                                      size: 13, color: p.indigoText),
                                  const SizedBox(width: 4),
                                  Text('Mesmo turno de $fromYear',
                                      style: _inter(p.indigoText, 11,
                                          weight: FontWeight.w800)),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      _RadioDot(selected: selected, palette: p),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TicketRow extends StatelessWidget {
  final _Palette palette;
  final IconData icon;
  final String label;
  final String value;
  final bool last;

  const _TicketRow({
    required this.palette,
    required this.icon,
    required this.label,
    required this.value,
    this.last = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: p.border)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
                color: p.chip, borderRadius: BorderRadius.circular(11)),
            child: Icon(icon, size: 17, color: p.chipText),
          ),
          const SizedBox(width: 12),
          Text(label, style: _inter(p.muted, 13)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(value,
                textAlign: TextAlign.right,
                style: _inter(p.text, 14, weight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ success

class _SuccessView extends StatefulWidget {
  final _Palette palette;
  final String schoolName;
  final String? logoUrl;
  final PublicReEnrollmentReceipt receipt;
  final String studentFirstName;
  final VoidCallback onAnother;
  final VoidCallback onOpenApp;
  final Widget footerSignature;

  const _SuccessView({
    required this.palette,
    required this.schoolName,
    required this.logoUrl,
    required this.receipt,
    required this.studentFirstName,
    required this.onAnother,
    required this.onOpenApp,
    required this.footerSignature,
  });

  @override
  State<_SuccessView> createState() => _SuccessViewState();
}

class _SuccessViewState extends State<_SuccessView>
    with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2200));
  late final AnimationController _loop = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 3200));
  late final AnimationController _confetti =
      AnimationController(vsync: this, duration: const Duration(seconds: 3));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.of(context).disableAnimations) {
      _intro.value = 1;
    } else {
      HapticFeedback.mediumImpact();
      _intro.forward().whenComplete(() {
        if (mounted) _loop.repeat();
      });
      _confetti.repeat();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _loop.dispose();
    _confetti.dispose();
    super.dispose();
  }

  Animation<double> _interval(double begin, double end,
          [Curve curve = Curves.easeOut]) =>
      CurvedAnimation(
          parent: _intro, curve: Interval(begin, end, curve: curve));

  Widget _up(Animation<double> a, Widget child) => AnimatedBuilder(
        animation: a,
        builder: (_, c) => Opacity(
          opacity: a.value.clamp(0, 1),
          child: Transform.translate(
              offset: Offset(0, 14 * (1 - a.value)), child: c),
        ),
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final receipt = widget.receipt;
    final first = widget.studentFirstName.isNotEmpty
        ? widget.studentFirstName
        : receipt.studentName.split(' ').first;
    final top = MediaQuery.paddingOf(context).top;
    final heroHeight = 300.0 + top;
    final checkPop = _interval(0.09, 0.32, Curves.elasticOut);
    final titleUp = _interval(0.14, 0.36);
    final textUp = _interval(0.2, 0.42);
    final owlHop = _interval(0.16, 0.5, Curves.easeOutBack);
    final cardSlide = _interval(0.34, 0.6, Curves.easeOutCubic);
    final listUp = _interval(0.5, 0.75);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Hero
                        SizedBox(
                          height: heroHeight,
                          child: ClipRect(
                            child: Stack(
                              children: [
                                const Positioned.fill(
                                    child: ColoredBox(color: _navy)),
                                const Positioned.fill(
                                  child: CustomPaint(
                                    painter: _ArcsPainter(
                                        size: 240,
                                        right: -90,
                                        top: -100,
                                        opacity: 0.5),
                                  ),
                                ),
                                Positioned.fill(
                                  child: IgnorePointer(
                                    child: AnimatedBuilder(
                                      animation: _confetti,
                                      builder: (_, __) => CustomPaint(
                                        painter: _ConfettiPainter(
                                          progress: _confetti.value,
                                          visible: _confetti.isAnimating,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding:
                                      EdgeInsets.fromLTRB(20, 18 + top, 20, 0),
                                  child: Column(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.fromLTRB(
                                            5, 5, 12, 5),
                                        decoration: BoxDecoration(
                                          color: Colors.white
                                              .withValues(alpha: 0.12),
                                          borderRadius:
                                              BorderRadius.circular(99),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            _SchoolLogo(
                                                url: widget.logoUrl,
                                                name: widget.schoolName,
                                                size: 30,
                                                ring: 0),
                                            const SizedBox(width: 8),
                                            Flexible(
                                              child: Text(widget.schoolName,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: _inter(
                                                      Colors.white, 13,
                                                      weight: FontWeight.w700)),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 14),
                                      _up(
                                        titleUp,
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            ScaleTransition(
                                              scale: checkPop,
                                              child: Container(
                                                width: 40,
                                                height: 40,
                                                decoration: const BoxDecoration(
                                                    color: _brand,
                                                    shape: BoxShape.circle),
                                                child: const Icon(
                                                    Icons.check_rounded,
                                                    color: Colors.white,
                                                    size: 26),
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Flexible(
                                              child: Semantics(
                                                header: true,
                                                liveRegion: true,
                                                child: Text(
                                                    'Rematrícula enviada!',
                                                    style: _title(
                                                            Colors.white, 30)
                                                        .copyWith(height: 1)),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      _up(
                                        textUp,
                                        ConstrainedBox(
                                          constraints: const BoxConstraints(
                                              maxWidth: 300),
                                          child: Text.rich(
                                            TextSpan(children: [
                                              TextSpan(
                                                  text:
                                                      '${_capitalize(first)} está a um passo do '),
                                              TextSpan(
                                                text: receipt.targetClassName,
                                                style: const TextStyle(
                                                    color: _yellow,
                                                    fontWeight:
                                                        FontWeight.w800),
                                              ),
                                              TextSpan(
                                                  text:
                                                      ' em ${receipt.academicYear}.'),
                                            ]),
                                            textAlign: TextAlign.center,
                                            style: _inter(
                                                const Color(0xFFE0E4FF), 15,
                                                height: 1.45),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        // Sheet
                        Transform.translate(
                          offset: const Offset(0, -28),
                          child: Container(
                            decoration: BoxDecoration(
                              color: p.sheet,
                              borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(24)),
                            ),
                            padding: const EdgeInsets.fromLTRB(20, 214, 20, 4),
                            child: _up(
                              listUp,
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('O que acontece agora',
                                      style: _inter(p.text, 15,
                                          weight: FontWeight.w800)),
                                  const SizedBox(height: 12),
                                  _NextStep(
                                      palette: p,
                                      icon: Icons.hourglass_empty_rounded,
                                      text:
                                          'A secretaria confere a turma e aprova a vaga.',
                                      active: true),
                                  _NextStep(
                                      palette: p,
                                      icon: Icons.notifications_none_rounded,
                                      text:
                                          'Você recebe o aviso no app e no e-mail.'),
                                  _NextStep(
                                      palette: p,
                                      icon: Icons.description_outlined,
                                      text:
                                          'Contrato e 1ª mensalidade de ${receipt.academicYear} aparecem no app.'),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    // Receipt card (behind the owl's wing)
                    Positioned(
                      left: 150,
                      right: 16,
                      top: heroHeight - 4,
                      child: AnimatedBuilder(
                        animation: cardSlide,
                        builder: (_, child) => Opacity(
                          opacity: cardSlide.value.clamp(0, 1),
                          child: Transform.translate(
                              offset: Offset(40 * (1 - cardSlide.value), 0),
                              child: child),
                        ),
                        child: _ReceiptCard(
                            palette: p,
                            receipt: receipt,
                            firstName: _capitalize(first)),
                      ),
                    ),
                    // Mascot holding the receipt
                    Positioned(
                      left: 4,
                      top: heroHeight - 104,
                      child: AnimatedBuilder(
                        animation: Listenable.merge([owlHop, _loop]),
                        builder: (_, child) {
                          final hop = owlHop.value;
                          final sway = math.sin(_loop.value * 2 * math.pi) *
                              3 *
                              math.pi /
                              180;
                          return Opacity(
                            opacity: hop.clamp(0, 1),
                            child: Transform.translate(
                              offset: Offset(0, 90 * (1 - hop)),
                              child: Transform.rotate(
                                alignment: Alignment.bottomCenter,
                                angle: sway,
                                child: Transform.scale(
                                    scale: 0.85 + 0.15 * hop.clamp(0, 1.2),
                                    alignment: Alignment.bottomCenter,
                                    child: child),
                              ),
                            ),
                          );
                        },
                        child: Image.asset(
                          'lib/assets/coruja_holding.png',
                          width: 180,
                          height: 282,
                          semanticLabel:
                              'Mascote coruja do AcademyHub segurando o comprovante',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: p.sheet,
                border: Border(top: BorderSide(color: p.footerBorder)),
              ),
              padding: EdgeInsets.fromLTRB(
                  20, 14, 20, 12 + MediaQuery.paddingOf(context).bottom),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _CtaButton(
                      label: 'Rematricular outro filho',
                      icon: Icons.add_rounded,
                      onPressed: widget.onAnother),
                  const SizedBox(height: 10),
                  _GhostButton(
                      palette: p,
                      label: 'Acompanhar pelo app',
                      icon: Icons.phone_iphone_rounded,
                      onPressed: widget.onOpenApp),
                  const SizedBox(height: 10),
                  widget.footerSignature,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReceiptCard extends StatelessWidget {
  final _Palette palette;
  final PublicReEnrollmentReceipt receipt;
  final String firstName;

  const _ReceiptCard(
      {required this.palette, required this.receipt, required this.firstName});

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final classLine = [
      receipt.targetClassName,
      if (receipt.targetShift.isNotEmpty) receipt.targetShift,
      '${receipt.academicYear}',
    ].join(' · ');
    return Semantics(
      label:
          'Comprovante. Protocolo ${receipt.protocol}. $firstName, $classLine. Em análise.',
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.fromLTRB(34, 14, 14, 14),
          decoration: BoxDecoration(
            color: p.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: p.border, width: 1.5),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0F172A)
                    .withValues(alpha: p.isDark ? 0.4 : 0.14),
                blurRadius: 34,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('COMPROVANTE',
                  style: _inter(p.greenStrong, 11, weight: FontWeight.w800)
                      .copyWith(letterSpacing: 0.9)),
              const SizedBox(height: 8),
              Text('Protocolo', style: _inter(p.muted, 12)),
              const SizedBox(height: 1),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: SelectableText(receipt.protocol,
                    style: _inter(p.text, 18, weight: FontWeight.w800)
                        .copyWith(letterSpacing: 0.5)),
              ),
              const SizedBox(height: 8),
              Text(firstName,
                  style: _inter(p.chipText, 13,
                      weight: FontWeight.w800, height: 1.4)),
              Text(classLine, style: _inter(p.chipText, 13, height: 1.4)),
              const SizedBox(height: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                    color: p.amberSoft,
                    borderRadius: BorderRadius.circular(99)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.hourglass_empty_rounded,
                        size: 14, color: p.amberText),
                    const SizedBox(width: 6),
                    Text('Em análise',
                        style:
                            _inter(p.amberText, 12, weight: FontWeight.w800)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NextStep extends StatelessWidget {
  final _Palette palette;
  final IconData icon;
  final String text;
  final bool active;

  const _NextStep(
      {required this.palette,
      required this.icon,
      required this.text,
      this.active = false});

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: active ? p.greenSoft : p.chip,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon,
                size: 18, color: active ? p.greenStrong : p.chipText),
          ),
          const SizedBox(width: 12),
          Expanded(
              child: Text(text, style: _inter(p.chipText, 14, height: 1.35))),
        ],
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  final double progress;
  final bool visible;

  const _ConfettiPainter({required this.progress, required this.visible});

  static const _colors = [
    Color(0xFF00A651),
    Color(0xFFFFD400),
    Color(0xFFF7941D),
    Color(0xFF4F6BFF),
    Color(0xFFED1C24),
    Colors.white,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (!visible) return;
    for (var i = 0; i < 24; i++) {
      final duration = 2.4 + (i % 5) * 0.3;
      final delay = (i * 0.17) % 1.8;
      // Time in seconds on a 3s loop, mapped to this piece's own cycle.
      final seconds = progress * 3 + delay;
      final t = (seconds % duration) / duration;
      final w = i % 3 == 0 ? 8.0 : 6.0;
      final h = i % 2 == 1 ? w : w * 2;
      final x = size.width * ((i * 41) % 100) / 100;
      final y = -40 + (size.height + 60) * t;
      final opacity = t < 0.1 ? t / 0.1 : 1 - t;
      final paint = Paint()
        ..color =
            _colors[i % _colors.length].withValues(alpha: opacity.clamp(0, 1));
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(t * 3 * math.pi);
      final rect = Rect.fromCenter(center: Offset.zero, width: w, height: h);
      if (i % 4 == 0) {
        canvas.drawOval(rect, paint);
      } else {
        canvas.drawRRect(
            RRect.fromRectAndRadius(rect, const Radius.circular(2)), paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter old) => true;
}

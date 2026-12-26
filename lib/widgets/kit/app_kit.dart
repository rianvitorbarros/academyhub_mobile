import 'dart:math';

import 'package:academyhub_mobile/util/api_error.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_phosphor_icons/flutter_phosphor_icons.dart';
import 'package:google_fonts/google_fonts.dart';

export 'package:flutter_phosphor_icons/flutter_phosphor_icons.dart';

/// Cores das telas de Participantes e da ficha do aluno, no claro e no escuro.
///
/// Verde é ação principal e item ativo, âmbar é atenção e vermelho é erro,
/// atraso ou ação destrutiva.
class AppColors {
  final bool dark;
  const AppColors._(this.dark);

  factory AppColors.of(BuildContext context) =>
      AppColors._(Theme.of(context).brightness == Brightness.dark);

  Color _pick(int light, int dark) => Color(this.dark ? dark : light);

  Color get background => _pick(0xFFF5F7FA, 0xFF121212);
  Color get card => _pick(0xFFFFFFFF, 0xFF1E1E1E);
  Color get border => _pick(0xFFDCE2E8, 0xFF3A3F44);
  Color get divider => _pick(0xFFE6EBF0, 0xFF2C3034);
  Color get text => _pick(0xFF16202A, 0xFFF2F5F7);
  Color get textMid => _pick(0xFF3F4A54, 0xFFC9D1D8);
  Color get textSoft => _pick(0xFF5B6670, 0xFFA3AEB8);

  /// Fundo do botão principal; o texto sobre ele é sempre branco.
  Color get primary => const Color(0xFF007A41);

  /// Verde de texto, ícone e indicador.
  Color get green => _pick(0xFF007A41, 0xFF4CC98A);
  Color get greenSoft => _pick(0xFFDDF1E6, 0xFF173A29);
  Color get onGreenSoft => _pick(0xFF005C31, 0xFF8FE0B6);
  Color get greenTile => _pick(0xFFEDF6F0, 0xFF1B2C23);

  Color get amber => _pick(0xFF7A4200, 0xFFFFC78A);
  Color get amberSoft => _pick(0xFFFFE9CC, 0xFF40290E);
  Color get red => _pick(0xFFB3261E, 0xFFFF8A80);
  Color get redSoft => _pick(0xFFFBE4E2, 0xFF451B18);
  Color get redFill => const Color(0xFFB3261E);
  Color get switchOff => _pick(0xFFB4BDC6, 0xFF4A5158);
  Color get neutralSoft => _pick(0xFFE9EDF1, 0xFF2C3136);
  Color get skeleton => _pick(0xFFE3E8ED, 0xFF2A2E32);

  /// Fundo e letra das iniciais, para quem não tem foto.
  (Color, Color) avatar(String seed) {
    const light = [
      (0xFFDDF1E6, 0xFF005C31),
      (0xFFFFE9CC, 0xFF7A4200),
      (0xFFDCEBFB, 0xFF0F4C8A),
      (0xFFECE4F7, 0xFF533285),
    ];
    const night = [
      (0xFF173A29, 0xFF8FE0B6),
      (0xFF40290E, 0xFFFFC78A),
      (0xFF17304A, 0xFF9CC9F5),
      (0xFF33264A, 0xFFCDB4F2),
    ];
    final index = seed.codeUnits.fold<int>(0, (sum, unit) => sum + unit) % 4;
    final (background, foreground) = (dark ? night : light)[index];
    return (Color(background), Color(foreground));
  }
}

/// Títulos em Saira Condensed.
TextStyle appTitle(double size, Color color) => GoogleFonts.sairaCondensed(
    fontSize: size,
    fontWeight: FontWeight.w700,
    color: color,
    height: 1.15,
    letterSpacing: 0);

/// Demais textos em Inter. Nunca abaixo de 12.
TextStyle appText(double size, Color color,
        {FontWeight weight = FontWeight.w400, double height = 1.35}) =>
    GoogleFonts.inter(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        letterSpacing: 0);

/// Aparelho pedindo menos animação.
/// Fonte do aparelho bem aumentada: o conteúdo troca colunas por linhas.
bool largeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) > 12;

bool reduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

// ------------------------------------------------------------------ botões

enum AppButtonKind { primary, outlined, danger, dangerOutlined, text }

class AppButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final AppButtonKind kind;
  final bool loading;
  final bool compact;
  final bool expand;

  const AppButton(
    this.label, {
    super.key,
    this.icon,
    required this.onPressed,
    this.kind = AppButtonKind.primary,
    this.loading = false,
    this.compact = false,
    this.expand = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final (background, foreground, border) = switch (kind) {
      AppButtonKind.primary => (c.primary, Colors.white, null),
      AppButtonKind.danger => (c.redFill, Colors.white, null),
      AppButtonKind.outlined => (c.card, c.text, c.border),
      AppButtonKind.dangerOutlined => (c.card, c.red, c.red),
      AppButtonKind.text => (Colors.transparent, c.green, null),
    };
    final enabled = onPressed != null && !loading;
    final style = appText(compact ? 14 : 15.5, foreground,
        weight: FontWeight.w600, height: 1.2);
    final button = Semantics(
      container: true,
      button: true,
      enabled: enabled,
      child: Opacity(
        opacity: enabled || loading ? 1 : .45,
        child: Material(
          color: background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(compact ? 12 : 14),
            side: border == null ? BorderSide.none : BorderSide(color: border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled ? onPressed : null,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: compact ? 44 : 50),
              child: Padding(
                padding: EdgeInsets.symmetric(
                    horizontal: kind == AppButtonKind.text
                        ? 2
                        : compact
                            ? 12
                            : 16,
                    vertical: 8),
                child: Row(
                  mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (loading)
                      SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.2, color: foreground),
                      )
                    else if (icon != null)
                      Icon(icon, size: 20, color: foreground),
                    if (loading || icon != null) const SizedBox(width: 8),
                    Flexible(
                      child: Text(label,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: style),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// Botão só de ícone com 44 px de toque e nome para o leitor de tela.
class AppIconButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final Color? color;
  final double size;

  const AppIconButton(this.icon,
      {super.key,
      required this.label,
      required this.onPressed,
      this.color,
      this.size = 22});

  @override
  Widget build(BuildContext context) => IconButton(
        onPressed: onPressed,
        tooltip: label,
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        padding: EdgeInsets.zero,
        icon: Icon(icon,
            size: size, color: color ?? AppColors.of(context).textMid),
      );
}

/// Escolha em forma de cápsula.
class AppChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final int? count;

  const AppChip(this.label,
      {super.key, required this.selected, required this.onTap, this.count});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final foreground = selected ? c.onGreenSoft : c.text;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? c.greenSoft : c.card,
        shape: StadiumBorder(
            side: BorderSide(color: selected ? c.green : c.border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 6),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(
                  child: Text(count == null ? label : '$label $count',
                      style: appText(14, foreground,
                          weight: FontWeight.w600, height: 1.2)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Cápsulas que quebram de linha.
class AppChoice<T> extends StatelessWidget {
  final List<(T, String)> options;
  final T? value;
  final ValueChanged<T> onChanged;

  const AppChoice(
      {super.key,
      required this.options,
      required this.value,
      required this.onChanged});

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (option, label) in options)
            AppChip(label,
                selected: option == value, onTap: () => onChanged(option)),
        ],
      );
}

/// Filtros numa linha que rola para o lado.
/// Deixa o filho ir até as bordas da tela dentro de uma lista com margem de
/// 16, para a rolagem horizontal não parecer cortada.
class Bleed extends StatelessWidget {
  final Widget child;
  const Bleed({super.key, required this.child});

  @override
  Widget build(BuildContext context) => _BleedBox(extra: 16, child: child);
}

class _BleedBox extends SingleChildRenderObjectWidget {
  final double extra;
  const _BleedBox({required this.extra, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderBleed(extra);

  @override
  void updateRenderObject(BuildContext context, _RenderBleed object) =>
      object.extra = extra;
}

class _RenderBleed extends RenderProxyBox {
  _RenderBleed(this._extra);

  double _extra;
  set extra(double value) {
    if (value == _extra) return;
    _extra = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    child!.layout(BoxConstraints.tightFor(width: width + _extra * 2),
        parentUsesSize: true);
    size = constraints.constrain(Size(width, child!.size.height));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      context.paintChild(child!, offset - Offset(_extra, 0));

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      child!.hitTest(result, position: position + Offset(_extra, 0));

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) =>
      transform.translateByDouble(-_extra, 0, 0, 1);
}

class AppChipBar<T> extends StatefulWidget {
  final List<(T, String, int?)> options;
  final T value;
  final ValueChanged<T> onChanged;

  const AppChipBar(
      {super.key,
      required this.options,
      required this.value,
      required this.onChanged});

  @override
  State<AppChipBar<T>> createState() => _AppChipBarState<T>();
}

class _AppChipBarState<T> extends State<AppChipBar<T>> {
  final _selected = GlobalKey();

  @override
  void initState() {
    super.initState();
    _reveal(Duration.zero);
  }

  @override
  void didUpdateWidget(AppChipBar<T> old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _reveal(const Duration(milliseconds: 200));
  }

  /// A escolhida fica inteira na tela, mesmo quando veio de um atalho.
  void _reveal(Duration duration) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final chip = _selected.currentContext;
        if (chip == null) return;
        final bar = Scrollable.of(chip).position;
        bar.ensureVisible(chip.findRenderObject()!,
            alignment: .5,
            duration: reduceMotion(chip) ? Duration.zero : duration,
            curve: Curves.easeOutCubic);
      });

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [
          for (final (index, (option, label, count))
              in widget.options.indexed) ...[
            if (index > 0) const SizedBox(width: 8),
            KeyedSubtree(
              key: option == widget.value ? _selected : null,
              child: AppChip(label,
                  count: count,
                  selected: option == widget.value,
                  onTap: () => widget.onChanged(option)),
            ),
          ],
        ]),
      );
}

enum AppTone { green, amber, red, neutral }

/// Etiqueta curta de situação.
class AppPill extends StatelessWidget {
  final String label;
  final AppTone tone;
  final bool solid;

  const AppPill(this.label,
      {super.key, this.tone = AppTone.neutral, this.solid = false});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final (background, foreground) = solid
        ? (c.primary, Colors.white)
        : switch (tone) {
            AppTone.green => (c.greenSoft, c.onGreenSoft),
            AppTone.amber => (c.amberSoft, c.amber),
            AppTone.red => (c.redSoft, c.red),
            AppTone.neutral => (c.neutralSoft, c.textMid),
          };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
          color: background, borderRadius: BorderRadius.circular(20)),
      child: Text(label,
          style: appText(12, foreground, weight: FontWeight.w600, height: 1.3)),
    );
  }
}

// ----------------------------------------------------------------- blocos

class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final VoidCallback? onTap;

  const AppCard(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(16),
      this.borderColor,
      this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Material(
      color: c.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: borderColor ?? c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
            width: double.infinity,
            child: Padding(padding: padding, child: child)),
      ),
    );
  }
}

/// Linhas separadas por um fio, dentro de um cartão.
class AppRows extends StatelessWidget {
  final List<Widget> children;
  const AppRows(this.children, {super.key});

  @override
  Widget build(BuildContext context) => AppCard(
        padding: EdgeInsets.zero,
        child: Column(children: [
          for (final (index, child) in children.indexed) ...[
            if (index > 0)
              Divider(
                  height: 1,
                  thickness: 1,
                  color: AppColors.of(context).divider),
            child,
          ],
        ]),
      );
}

/// Linha tocável com título e, se houver, uma explicação.
class AppRow extends StatelessWidget {
  final IconData? icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool destructive;
  final bool arrow;
  final double horizontal;

  const AppRow({
    super.key,
    this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.destructive = false,
    this.arrow = false,
    this.horizontal = 16,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final color = destructive ? c.red : c.text;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: horizontal, vertical: 9),
          child: Row(children: [
            if (icon != null) ...[
              Icon(icon, size: 22, color: destructive ? c.red : c.textMid),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title,
                      style: appText(15.5, color, weight: FontWeight.w500)),
                  if ((subtitle ?? '').isNotEmpty)
                    Text(subtitle!, style: appText(13, c.textSoft)),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            if (arrow) ...[
              const SizedBox(width: 8),
              Icon(PhosphorIcons.caret_right, size: 18, color: c.textSoft),
            ],
          ]),
        ),
      ),
    );
  }
}

/// Opção única dentro de uma lista. [onTap] nulo: indisponível.
class AppRadioRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback? onTap;
  final Widget? trailing;

  const AppRadioRow(
      {super.key,
      required this.title,
      this.subtitle,
      required this.selected,
      required this.onTap,
      this.trailing});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      enabled: onTap != null,
      child: Opacity(
        opacity: onTap == null && trailing == null ? .5 : 1,
        child: ColoredBox(
          color: selected ? c.greenTile : Colors.transparent,
          child: Row(children: [
            const SizedBox(width: 14),
            Icon(
                selected
                    ? PhosphorIcons.radio_button_fill
                    : PhosphorIcons.circle,
                size: 22,
                color: selected ? c.green : c.textSoft),
            Expanded(
              child: AppRow(
                  title: title,
                  subtitle: subtitle,
                  trailing: trailing,
                  horizontal: 12,
                  onTap: onTap),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Linha com caixa de seleção. A caixa marca; o resto da linha abre [onOpen]
/// ou, sem ele, também marca. [onTap] nulo: não dá para marcar.
class AppCheckRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Color? subtitleColor;
  final String value;
  final String? valueDetail;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onOpen;

  /// Guarda o lugar da caixa quando esta linha não pode ser marcada.
  final bool indent;

  const AppCheckRow(
      {super.key,
      required this.title,
      this.subtitle,
      this.subtitleColor,
      required this.value,
      this.valueDetail,
      required this.selected,
      required this.onTap,
      this.onOpen,
      this.indent = false});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Semantics(
      container: true,
      button: true,
      child: ColoredBox(
        color: selected ? c.greenTile : Colors.transparent,
        child: InkWell(
          onTap: onOpen ?? onTap,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
                onTap != null
                    ? 4
                    : indent
                        ? 48
                        : 16,
                8,
                16,
                8),
            child: Row(children: [
              if (onTap != null)
                Semantics(
                  checked: selected,
                  label: 'Selecionar $title',
                  child: InkResponse(
                    onTap: onTap,
                    radius: 24,
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Icon(
                          selected
                              ? PhosphorIcons.check_square_fill
                              : PhosphorIcons.square,
                          size: 24,
                          color: selected ? c.green : c.textSoft),
                    ),
                  ),
                ),
              Expanded(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style:
                              appText(15.5, c.text, weight: FontWeight.w600)),
                      if ((subtitle ?? '').isNotEmpty)
                        Text(subtitle!,
                            style: appText(13.5, subtitleColor ?? c.textSoft)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(value,
                    style: appText(15.5, c.text, weight: FontWeight.w700)),
                if ((valueDetail ?? '').isNotEmpty)
                  Text(valueDetail!, style: appText(13, c.textSoft)),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

class AppSectionTitle extends StatelessWidget {
  final String title;
  final String? action;
  final IconData? actionIcon;
  final VoidCallback? onAction;

  const AppSectionTitle(this.title,
      {super.key, this.action, this.actionIcon, this.onAction});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 4),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(title,
                    style: appTitle(20, AppColors.of(context).text)),
              ),
            ),
            if (action != null && onAction != null)
              AppButton(action!,
                  icon: actionIcon,
                  kind: AppButtonKind.text,
                  compact: true,
                  onPressed: onAction),
          ]),
        ),
      );
}

/// Rótulo e valor, um por linha. Vazio aparece como "Não informado".
class AppFact extends StatelessWidget {
  final String label;
  final String? value;
  final Widget? trailing;
  const AppFact(this.label, this.value, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final text = value?.trim() ?? '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          flex: 2,
          child: Text(label, style: appText(14, c.textSoft)),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 3,
          child: Text(text.isEmpty ? 'Não informado' : text,
              style: appText(14, text.isEmpty ? c.textSoft : c.text,
                  weight: text.isEmpty ? FontWeight.w400 : FontWeight.w500)),
        ),
        if (trailing != null) trailing!,
      ]),
    );
  }
}

/// Aviso dentro da tela.
class AppNotice extends StatelessWidget {
  final String title;
  final String? text;
  final AppTone tone;
  final IconData? icon;
  final Widget? action;

  const AppNotice(this.title,
      {super.key,
      this.text,
      this.tone = AppTone.amber,
      this.icon,
      this.action});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final (background, foreground) = switch (tone) {
      AppTone.red => (c.redSoft, c.red),
      AppTone.green => (c.greenSoft, c.onGreenSoft),
      AppTone.neutral => (c.neutralSoft, c.textMid),
      AppTone.amber => (c.amberSoft, c.amber),
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: background, borderRadius: BorderRadius.circular(14)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(
            icon ??
                (tone == AppTone.neutral
                    ? PhosphorIcons.info
                    : PhosphorIcons.warning_circle),
            size: 20,
            color: foreground),
        const SizedBox(width: 10),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: appText(14, foreground, weight: FontWeight.w600)),
            if ((text ?? '').isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(text!, style: appText(13.5, c.dark ? c.text : c.textMid)),
            ],
            if (action != null) ...[const SizedBox(height: 10), action!],
          ]),
        ),
      ]),
    );
  }
}

/// Vazio, sem resultado ou erro, com o que fazer.
class AppStateView extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  const AppStateView(
      {super.key,
      required this.icon,
      required this.title,
      required this.text,
      this.action,
      this.onAction});

  AppStateView.error(Object error, {super.key, required VoidCallback onRetry})
      : icon = PhosphorIcons.wifi_slash,
        title = 'Não foi possível carregar',
        text = friendlyError(error),
        action = 'Tentar de novo',
        onAction = onRetry;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 40, color: c.textSoft),
          const SizedBox(height: 12),
          Text(title, textAlign: TextAlign.center, style: appTitle(20, c.text)),
          const SizedBox(height: 6),
          Text(text,
              textAlign: TextAlign.center, style: appText(14.5, c.textSoft)),
          if (action != null && onAction != null) ...[
            const SizedBox(height: 18),
            AppButton(action!,
                kind: AppButtonKind.outlined, onPressed: onAction),
          ],
        ]),
      ),
    );
  }
}

/// Bloco cinza no lugar do conteúdo que ainda não chegou.
class AppSkeleton extends StatelessWidget {
  final double? width;
  final double height;
  final double radius;

  const AppSkeleton(
      {super.key, this.width, required this.height, this.radius = 8});

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
            color: AppColors.of(context).skeleton,
            borderRadius: BorderRadius.circular(radius)),
      );
}

/// Esqueleto de cartões, parado para não piscar.
class AppSkeletonList extends StatelessWidget {
  final int count;
  final double height;
  const AppSkeletonList({super.key, this.count = 4, this.height = 76});

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Carregando',
        child: Column(children: [
          for (var i = 0; i < count; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            AppCard(
              child: SizedBox(
                height: max(0, height - 32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (width, bar) in [
                      (.45, 14.0),
                      (.7, 11.0),
                      if (height > 100) (.55, 11.0),
                    ])
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: width,
                            child: AppSkeleton(height: bar)),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ]),
      );
}

// ----------------------------------------------------------- painéis e telas

/// Painel que sobe de baixo.
/// Trava a tela enquanto uma ação curta espera o servidor. Chame a função
/// devolvida para liberar.
VoidCallback showAppProgress(BuildContext context) {
  final overlay = Overlay.of(context, rootOverlay: true);
  final entry = OverlayEntry(
    builder: (context) => Stack(children: [
      const ModalBarrier(dismissible: false, color: Color(0x33000000)),
      Center(
        child: CircularProgressIndicator(color: AppColors.of(context).green),
      ),
    ]),
  );
  overlay.insert(entry);
  return () {
    if (entry.mounted) entry.remove();
  };
}

Future<T?> showAppSheet<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  required Widget Function(BuildContext context) builder,
  Widget Function(BuildContext context)? footer,
  EdgeInsetsGeometry padding = const EdgeInsets.fromLTRB(20, 4, 20, 20),
}) {
  final c = AppColors.of(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    backgroundColor: c.card,
    barrierColor: Colors.black.withValues(alpha: .55),
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    clipBehavior: Clip.antiAlias,
    sheetAnimationStyle: AnimationStyle(
      duration: reduceMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 240),
      reverseDuration: reduceMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 200),
    ),
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .92),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 8, 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(title,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: appTitle(24, c.text)),
                          ),
                          if ((subtitle ?? '').isNotEmpty)
                            Text(subtitle!, style: appText(13.5, c.textSoft)),
                        ],
                      ),
                    ),
                  ),
                  AppIconButton(PhosphorIcons.x,
                      label: 'Fechar',
                      color: c.text,
                      onPressed: () => Navigator.of(context).pop()),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                  padding: padding, child: Builder(builder: builder)),
            ),
            if (footer != null)
              AppBottomBar(child: Builder(builder: footer))
            else
              SizedBox(height: MediaQuery.paddingOf(context).bottom),
          ],
        ),
      ),
    ),
  );
}

/// Faixa fixa no rodapé, com o botão principal.
class AppBottomBar extends StatelessWidget {
  final Widget child;
  const AppBottomBar({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
          color: c.card, border: Border(top: BorderSide(color: c.border))),
      child: SafeArea(
        top: false,
        child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12), child: child),
      ),
    );
  }
}

/// Opção de um painel de escolha.
class AppOption<T> {
  final T value;
  final String label;
  final String? description;
  const AppOption(this.value, this.label, [this.description]);
}

/// Escolha de um item numa lista. Com muitos itens, mostra uma busca.
Future<T?> pickOption<T>(
  BuildContext context, {
  required String title,
  required List<AppOption<T>> options,
  T? selected,
  String? empty,
}) =>
    showAppSheet<T>(
      context,
      title: title,
      padding: const EdgeInsets.fromLTRB(0, 4, 0, 12),
      builder: (context) =>
          _OptionList<T>(options: options, selected: selected, empty: empty),
    );

class _OptionList<T> extends StatefulWidget {
  final List<AppOption<T>> options;
  final T? selected;
  final String? empty;
  const _OptionList({required this.options, this.selected, this.empty});

  @override
  State<_OptionList<T>> createState() => _OptionListState<T>();
}

class _OptionListState<T> extends State<_OptionList<T>> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final query = _query.trim().toLowerCase();
    final options = widget.options
        .where((option) => '${option.label} ${option.description ?? ''}'
            .toLowerCase()
            .contains(query))
        .toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.options.length > 10)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: TextField(
            onChanged: (value) => setState(() => _query = value),
            style: appText(15.5, c.text),
            decoration: appInput(context, hint: 'Buscar'),
          ),
        ),
      if (options.isEmpty)
        Padding(
          padding: const EdgeInsets.all(20),
          child: Text(
              widget.options.isEmpty
                  ? widget.empty ?? 'Nenhuma opção disponível.'
                  : 'Nada encontrado.',
              style: appText(14.5, c.textSoft)),
        ),
      for (final option in options)
        AppRow(
          horizontal: 20,
          title: option.label,
          subtitle: option.description,
          trailing: option.value == widget.selected
              ? Icon(PhosphorIcons.check, size: 20, color: c.green)
              : null,
          onTap: () => Navigator.of(context).pop(option.value),
        ),
    ]);
  }
}

/// Confirmação que diz o que vai acontecer. Único caso de popup no meio.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirm,
  String cancel = 'Voltar',
  bool destructive = false,
}) async {
  final c = AppColors.of(context);
  final answer = await showDialog<bool>(
    context: context,
    useRootNavigator: true,
    builder: (context) => Dialog(
      backgroundColor: c.card,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: appTitle(22, c.text)),
              const SizedBox(height: 8),
              Text(message, style: appText(15, c.textMid)),
              const SizedBox(height: 20),
              AppButton(confirm,
                  kind: destructive
                      ? AppButtonKind.danger
                      : AppButtonKind.primary,
                  onPressed: () => Navigator.of(context).pop(true)),
              const SizedBox(height: 8),
              AppButton(cancel,
                  kind: AppButtonKind.outlined,
                  onPressed: () => Navigator.of(context).pop(false)),
            ],
          ),
        ),
      ),
    ),
  );
  return answer ?? false;
}

void showAppMessage(BuildContext context, String message,
    {bool error = false}) {
  if (!context.mounted) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      duration: Duration(seconds: error ? 7 : 4),
      backgroundColor:
          error ? const Color(0xFF8C1D18) : const Color(0xFF16202A),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      content: Row(children: [
        Icon(error ? PhosphorIcons.warning_circle : PhosphorIcons.check_circle,
            color: Colors.white, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(message, style: appText(14.5, Colors.white))),
      ]),
    ));
}

void showAppError(BuildContext context, Object error) =>
    showAppMessage(context, friendlyError(error), error: true);

/// Tela cheia para ficha e formulários.
Future<T?> openAppPage<T>(BuildContext context, Widget page) =>
    Navigator.of(context, rootNavigator: true).push<T>(appPageRoute<T>(page));

/// Entrada curta: aparição suave com deslocamento de 16 px.
Route<T> appPageRoute<T>(Widget page) => PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 220),
      reverseTransitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (_, __, ___) => page,
      transitionsBuilder: (context, animation, _, child) {
        if (reduceMotion(context)) return child;
        final eased =
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: eased,
          child: AnimatedBuilder(
            animation: eased,
            child: child,
            builder: (_, child) => Transform.translate(
                offset: Offset(16 * (1 - eased.value), 0), child: child),
          ),
        );
      },
    );

class AppPage extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget body;
  final Widget? bottom;
  final List<Widget> actions;
  final bool scroll;

  const AppPage(
      {super.key,
      required this.title,
      this.subtitle,
      required this.body,
      this.bottom,
      this.actions = const [],
      this.scroll = true});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: c.background,
      // Aqui os avisos aparecem acima do botão principal, sem cobrir, e a
      // barra sobe junto com o teclado.
      bottomNavigationBar: bottom == null
          ? null
          : Padding(
              padding: EdgeInsets.only(
                  bottom: MediaQuery.viewInsetsOf(context).bottom),
              child: AppBottomBar(child: bottom!),
            ),
      body: Column(children: [
        ColoredBox(
          color: c.card,
          child: SafeArea(
            bottom: false,
            child: Container(
              constraints: const BoxConstraints(minHeight: 60),
              padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
              decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: c.border))),
              child: Row(children: [
                AppIconButton(PhosphorIcons.caret_left,
                    label: 'Voltar',
                    color: c.text,
                    onPressed: () => Navigator.of(context).maybePop()),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(title,
                              maxLines: largeText(context) ? 3 : 2,
                              overflow: TextOverflow.ellipsis,
                              style: appTitle(22, c.text)),
                        ),
                        if ((subtitle ?? '').isNotEmpty)
                          Text(subtitle!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: appText(13, c.textSoft)),
                      ]),
                ),
                ...actions,
              ]),
            ),
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            removeBottom: bottom != null,
            child: scroll
                ? ListView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.fromLTRB(
                        16,
                        16,
                        16,
                        24 +
                            (bottom == null
                                ? MediaQuery.paddingOf(context).bottom
                                : 0)),
                    children: [body])
                : body,
          ),
        ),
      ]),
    );
  }
}

// ----------------------------------------------------------------- campos

/// Confere o formulário e leva até o primeiro campo com problema.
bool validateForm(GlobalKey<FormState> form) {
  final invalid = form.currentState!.validateGranularly().toList();
  if (invalid.isEmpty) return true;
  double top(FormFieldState<Object?> field) {
    final box = field.context.findRenderObject();
    return box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero).dy
        : double.infinity;
  }

  invalid.sort((a, b) => top(a).compareTo(top(b)));
  Scrollable.ensureVisible(invalid.first.context,
      alignment: .2,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic);
  return false;
}

InputDecoration appInput(BuildContext context,
    {String? hint, String? prefix, Widget? suffix, bool enabled = true}) {
  final c = AppColors.of(context);
  OutlineInputBorder line(Color color, [double width = 1]) =>
      OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: color, width: width));
  return InputDecoration(
    hintText: hint,
    prefixText: prefix,
    prefixStyle: appText(15.5, c.textSoft),
    suffixIcon: suffix,
    filled: true,
    fillColor: enabled ? c.card : c.neutralSoft,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    hintStyle: appText(15.5, c.textSoft),
    errorStyle: appText(12.5, c.red),
    errorMaxLines: 3,
    border: line(c.border),
    enabledBorder: line(c.border),
    disabledBorder: line(c.border),
    focusedBorder: line(c.green, 1.6),
    errorBorder: line(c.red),
    focusedErrorBorder: line(c.red, 1.6),
  );
}

/// Rótulo acima do campo.
class AppLabeled extends StatelessWidget {
  final String label;
  final Widget child;
  final String? help;
  final String? error;
  const AppLabeled(this.label,
      {super.key, required this.child, this.help, this.error});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: appText(14, c.text, weight: FontWeight.w600)),
        const SizedBox(height: 6),
        child,
        if ((error ?? help ?? '').isNotEmpty) ...[
          const SizedBox(height: 5),
          Text(error ?? help!,
              style: appText(12.5, error == null ? c.textSoft : c.red)),
        ],
      ]),
    );
  }
}

class AppField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String? hint;
  final String? help;
  final String? prefix;
  final bool required;
  final int lines;
  final TextInputType? keyboard;
  final List<TextInputFormatter>? formatters;
  final String? Function(String value)? validator;
  final TextCapitalization capitalization;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  final Widget? suffix;

  const AppField(
    this.label, {
    super.key,
    required this.controller,
    this.hint,
    this.help,
    this.prefix,
    this.required = false,
    this.lines = 1,
    this.keyboard,
    this.formatters,
    this.validator,
    this.capitalization = TextCapitalization.none,
    this.onChanged,
    this.enabled = true,
    this.suffix,
  });

  @override
  Widget build(BuildContext context) => AppLabeled(
        required ? '$label *' : label,
        help: help,
        child: Semantics(
          label: label,
          child: TextFormField(
            controller: controller,
            enabled: enabled,
            minLines: lines,
            maxLines: lines == 1 ? 1 : lines + 3,
            keyboardType: lines > 1 ? TextInputType.multiline : keyboard,
            inputFormatters: formatters,
            textCapitalization: capitalization,
            onChanged: onChanged,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            style: appText(15.5, AppColors.of(context).text),
            decoration: appInput(context,
                hint: hint, prefix: prefix, enabled: enabled, suffix: suffix),
            validator: (value) {
              final text = (value ?? '').trim();
              if (required && text.isEmpty) return 'Preencha este campo.';
              return text.isEmpty ? null : validator?.call(text);
            },
          ),
        ),
      );
}

/// Campo que abre um painel de escolha.
class AppSelect<T> extends StatelessWidget {
  final String label;
  final String? hint;
  final String? help;
  final T? value;
  final List<AppOption<T>> options;
  final ValueChanged<T> onChanged;
  final String? empty;
  final String? error;

  const AppSelect(
    this.label, {
    super.key,
    this.hint,
    this.help,
    required this.value,
    required this.options,
    required this.onChanged,
    this.empty,
    this.error,
  });

  @override
  Widget build(BuildContext context) {
    final current =
        options.where((option) => option.value == value).firstOrNull;
    return AppTapField(
      label,
      help: help,
      error: error,
      text: current?.label,
      hint: hint ?? 'Escolher',
      icon: PhosphorIcons.caret_down,
      onTap: () async {
        FocusScope.of(context).unfocus();
        final picked = await pickOption<T>(context,
            title: label.replaceAll(' *', ''),
            options: options,
            selected: value,
            empty: empty);
        if (picked != null) onChanged(picked);
      },
    );
  }
}

/// Campo só de toque (data, escolha, arquivo).
class AppTapField extends StatelessWidget {
  final String label;
  final String? text;
  final String hint;
  final String? help;
  final String? error;
  final IconData icon;
  final VoidCallback? onTap;

  const AppTapField(this.label,
      {super.key,
      required this.text,
      required this.hint,
      this.help,
      this.error,
      required this.icon,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return AppLabeled(
      label,
      help: help,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(
          button: true,
          label: '$label: ${text ?? hint}',
          excludeSemantics: true,
          child: Material(
            color: c.card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: error == null ? c.border : c.red),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 46),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(children: [
                    Expanded(
                      child: Text(text ?? hint,
                          style: appText(
                              15.5, text == null ? c.textSoft : c.text)),
                    ),
                    const SizedBox(width: 8),
                    Icon(icon, size: 18, color: c.textSoft),
                  ]),
                ),
              ),
            ),
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 5),
          Text(error!, style: appText(12.5, c.red)),
        ],
      ]),
    );
  }
}

/// Liga e desliga com o texto inteiro tocável.
class AppSwitch extends StatelessWidget {
  final String label;
  final String? help;
  final bool value;
  final ValueChanged<bool>? onChanged;

  const AppSwitch(this.label,
      {super.key, this.help, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return MergeSemantics(
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: appText(15, c.text, weight: FontWeight.w500)),
                    if ((help ?? '').isNotEmpty)
                      Text(help!, style: appText(13, c.textSoft)),
                  ]),
            ),
            const SizedBox(width: 12),
            Switch(
                value: value,
                onChanged: onChanged,
                thumbColor: const WidgetStatePropertyAll(Colors.white),
                trackColor: WidgetStateProperty.resolveWith((states) =>
                    states.contains(WidgetState.selected)
                        ? c.primary
                        : c.switchOff),
                trackOutlineColor:
                    const WidgetStatePropertyAll(Colors.transparent),
                thumbIcon: const WidgetStatePropertyAll(null)),
          ]),
        ),
      ),
    );
  }
}

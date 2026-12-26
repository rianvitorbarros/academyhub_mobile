import 'dart:typed_data';

import 'package:academyhub_mobile/services/app_files.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

Future<void> shareFile(
    BuildContext context, Uint8List bytes, String name, String mime) async {
  try {
    await AppFiles.share(bytes, name, mime);
  } catch (_) {
    if (context.mounted) {
      showAppMessage(
          context, 'Não foi possível compartilhar. Baixe o arquivo e envie.',
          error: true);
    }
  }
}

Future<void> saveFile(
    BuildContext context, Uint8List bytes, String name) async {
  try {
    final message = await AppFiles.save(bytes, name);
    if (message != null && context.mounted) showAppMessage(context, message);
  } catch (_) {
    if (context.mounted) {
      showAppMessage(context,
          'Não foi possível salvar o arquivo. Confira o espaço livre do aparelho.',
          error: true);
    }
  }
}

/// PDF em tela cheia, com baixar e compartilhar.
///
/// [action] é o próximo passo da tela, como assinar. Ela recebe o contexto
/// desta página; devolver bytes troca o PDF mostrado.
class PdfPage extends StatefulWidget {
  final Uint8List bytes;
  final String fileName;
  final String title;
  final String? subtitle;
  final Widget? notice;
  final String? actionLabel;
  final IconData? actionIcon;
  final Future<void> Function(BuildContext context)? action;
  final bool canExport;

  const PdfPage({
    super.key,
    required this.bytes,
    required this.fileName,
    required this.title,
    this.subtitle,
    this.notice,
    this.actionLabel,
    this.actionIcon,
    this.action,
    this.canExport = true,
  });

  @override
  State<PdfPage> createState() => _PdfPageState();
}

class _PdfPageState extends State<PdfPage> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() task) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await task();
    } catch (error) {
      if (mounted) showAppError(context, error);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return PopScope(
      canPop: !_busy,
      child: AppPage(
        title: widget.title,
        subtitle: widget.subtitle,
        scroll: false,
        actions: widget.canExport && widget.action != null
            ? [
                AppIconButton(PhosphorIcons.download_simple,
                    label: 'Baixar PDF',
                    onPressed: _busy
                        ? null
                        : () => _run(() =>
                            saveFile(context, widget.bytes, widget.fileName))),
                AppIconButton(PhosphorIcons.share_network,
                    label: 'Compartilhar PDF',
                    onPressed: _busy
                        ? null
                        : () => _run(() => shareFile(context, widget.bytes,
                            widget.fileName, AppFiles.pdf))),
              ]
            : const [],
        body: Column(children: [
          if (widget.notice != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: widget.notice!,
            ),
          Expanded(
            child: PdfPreview(
              build: (_) => widget.bytes,
              useActions: false,
              canChangeOrientation: false,
              canChangePageFormat: false,
              canDebug: false,
              padding: const EdgeInsets.all(12),
              previewPageMargin: const EdgeInsets.only(bottom: 12),
              scrollViewDecoration: BoxDecoration(color: c.background),
              loadingWidget: CircularProgressIndicator(color: c.green),
              onError: (context, _) => const AppStateView(
                  icon: PhosphorIcons.file_text,
                  title: 'A prévia não abriu neste aparelho',
                  text: 'O arquivo está pronto. Baixe ou compartilhe para '
                      'abrir em outro app.'),
            ),
          ),
        ]),
        bottom: widget.action != null
            ? AppButton(widget.actionLabel!,
                icon: widget.actionIcon,
                expand: true,
                loading: _busy,
                onPressed: () => _run(() => widget.action!(context)))
            : widget.canExport
                ? Row(children: [
                    Expanded(
                      child: AppButton('Baixar',
                          icon: PhosphorIcons.download_simple,
                          kind: AppButtonKind.outlined,
                          expand: true,
                          onPressed: _busy
                              ? null
                              : () => _run(() => saveFile(
                                  context, widget.bytes, widget.fileName))),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppButton('Compartilhar',
                          icon: PhosphorIcons.share_network,
                          expand: true,
                          loading: _busy,
                          onPressed: () => _run(() => shareFile(context,
                              widget.bytes, widget.fileName, AppFiles.pdf))),
                    ),
                  ])
                : null,
      ),
    );
  }
}

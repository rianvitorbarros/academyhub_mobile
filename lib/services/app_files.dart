import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';

/// Baixar e compartilhar arquivos, no Android e no navegador.
class AppFiles {
  static const pdf = 'application/pdf';
  static const xml = 'application/xml';
  static const zip = 'application/zip';

  static String _safeName(String name) =>
      name.trim().replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), '_');

  /// No Android a pessoa escolhe a pasta; no navegador o download começa na
  /// hora. Devolve a mensagem de sucesso, ou null quando a pessoa desiste.
  static Future<String?> save(Uint8List bytes, String name) async {
    final path = await FilePicker.platform
        .saveFile(fileName: _safeName(name), bytes: bytes);
    if (kIsWeb) return 'Download iniciado.';
    return path == null ? null : 'Arquivo salvo no aparelho.';
  }

  /// Abre o painel de compartilhar do aparelho. No navegador sem esse painel,
  /// o arquivo é baixado.
  static Future<void> share(Uint8List bytes, String name, String mime) async {
    final safe = _safeName(name);
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(bytes, name: safe, mimeType: mime)],
      fileNameOverrides: [safe],
    ));
  }
}

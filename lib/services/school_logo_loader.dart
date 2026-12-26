import 'dart:typed_data';

import 'package:academyhub_mobile/config/api_config.dart';
import 'package:academyhub_mobile/model/school_model.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;

/// Logo da escola para os documentos, na ordem: a que veio no cadastro, a do
/// endereço cadastrado e a enviada pela tela da escola. Sem nenhuma delas o
/// documento sai sem logo, nunca com a logo de outra escola.
class SchoolLogoLoader {
  final http.Client? _client;

  SchoolLogoLoader({http.Client? client}) : _client = client;

  Future<Uint8List?> load(SchoolModel school) async {
    final embedded = _validImage(school.logoBytes);
    if (embedded != null) return embedded;

    final registered = (school.logoUrl ?? '').trim();
    for (final url in [
      if (registered.isNotEmpty) registered,
      if (school.id.isNotEmpty) '${ApiConfig.apiUrl}/schools/${school.id}/logo',
    ]) {
      final downloaded = await _download(url);
      if (downloaded != null) return downloaded;
    }
    return null;
  }

  Future<Uint8List?> _download(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme) return null;
    try {
      final response = await (_client?.get(uri) ?? http.get(uri))
          .timeout(const Duration(seconds: 12));
      return response.statusCode == 200
          ? _validImage(response.bodyBytes)
          : null;
    } catch (error) {
      debugPrint('Logo da escola indisponível: $error');
      return null;
    }
  }

  /// Uma página de erro devolvida no lugar da imagem derrubaria o PDF inteiro.
  Uint8List? _validImage(Uint8List? bytes) {
    if (bytes == null || bytes.isEmpty) return null;
    try {
      return img.decodeImage(bytes) == null ? null : bytes;
    } catch (_) {
      return null;
    }
  }
}

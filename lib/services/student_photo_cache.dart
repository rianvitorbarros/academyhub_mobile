import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:academyhub_mobile/services/student_service.dart';

/// Fotos dos alunos já baixadas nesta sessão do app.
///
/// Cada foto é pedida uma vez só, mesmo que várias linhas a peçam juntas, e no
/// máximo [parallel] por vez. Aluno sem foto também fica guardado, para a lista
/// não perguntar de novo a cada letra digitada.
class StudentPhotoCache {
  StudentPhotoCache({
    Future<Uint8List?> Function(String studentId, String token)? fetch,
    this.capacity = 400,
    this.parallel = 6,
  }) : _fetch = fetch ?? StudentService().getStudentPhoto;

  static final instance = StudentPhotoCache();

  final Future<Uint8List?> Function(String studentId, String token) _fetch;
  final int capacity;
  final int parallel;

  final _photos = LinkedHashMap<String, Uint8List?>();
  final _pending = <String, Future<Uint8List?>>{};
  final _waiting = Queue<Completer<void>>();
  int _running = 0;
  int _generation = 0;

  bool has(String studentId) => _photos.containsKey(studentId);

  /// Foto guardada; nula também quando ainda não foi pedida (ver [has]).
  Uint8List? peek(String studentId) => _photos[studentId];

  Future<Uint8List?> load(String studentId, String token) {
    if (_photos.containsKey(studentId)) {
      final photo = _photos.remove(studentId);
      _photos[studentId] = photo;
      return Future.value(photo);
    }
    return _pending[studentId] ??= _download(studentId, token);
  }

  Future<Uint8List?> _download(String studentId, String token) async {
    final generation = _generation;
    if (_running >= parallel) {
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    }
    _running++;
    try {
      final photo = await _fetch(studentId, token);
      if (generation == _generation) put(studentId, photo);
      return photo;
    } catch (_) {
      // Sem foto por falha de rede: mostra as iniciais e tenta outra vez depois.
      return null;
    } finally {
      _running--;
      if (_waiting.isNotEmpty) _waiting.removeFirst().complete();
      if (generation == _generation) _pending.remove(studentId);
    }
  }

  void put(String studentId, Uint8List? photo) {
    _photos.remove(studentId);
    _photos[studentId] = photo == null || photo.isEmpty ? null : photo;
    while (_photos.length > capacity) {
      _photos.remove(_photos.keys.first);
    }
  }

  /// Ao sair da conta: a próxima pessoa não pode ver fotos de outra escola.
  void clear() {
    _generation++;
    _photos.clear();
    _pending.clear();
  }
}

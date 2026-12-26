import 'dart:async';
import 'dart:typed_data';

import 'package:academyhub_mobile/services/student_photo_cache.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final photo = Uint8List.fromList([1, 2, 3]);

  test('cada foto é baixada uma vez só, inclusive a de quem não tem', () async {
    final asked = <String>[];
    final cache = StudentPhotoCache(fetch: (id, _) async {
      asked.add(id);
      return id == 'sem' ? null : photo;
    });
    await Future.wait([for (var i = 0; i < 5; i++) cache.load('ana', 't')]);
    for (var letter = 0; letter < 10; letter++) {
      expect(await cache.load('ana', 't'), photo);
      expect(await cache.load('sem', 't'), isNull);
    }
    expect(asked, ['ana', 'sem']);
  });

  test('não passa do limite de downloads ao mesmo tempo', () async {
    var running = 0;
    var peak = 0;
    final cache = StudentPhotoCache(
        parallel: 3,
        fetch: (id, _) async {
          running++;
          if (running > peak) peak = running;
          await Future<void>.delayed(const Duration(milliseconds: 2));
          running--;
          return photo;
        });
    await Future.wait([for (var i = 0; i < 20; i++) cache.load('$i', 't')]);
    expect(peak, 3);
  });

  test('sair da conta descarta também o que ainda estava baixando', () async {
    final answer = Completer<Uint8List?>();
    final cache = StudentPhotoCache(fetch: (_, __) => answer.future);
    final loading = cache.load('ana', 't');
    cache.clear();
    answer.complete(photo);
    await loading;
    expect(cache.has('ana'), isFalse);
  });
}

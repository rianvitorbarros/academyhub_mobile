import 'dart:typed_data';

import 'package:academyhub_mobile/providers/auth_provider.dart';
import 'package:academyhub_mobile/services/student_photo_cache.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Primeira letra do primeiro e do último nome.
String nameInitials(String name) {
  final parts =
      name.trim().split(RegExp(r'\s+')).where((part) => part.isNotEmpty);
  if (parts.isEmpty) return '?';
  final first = parts.first.characters.first;
  return (parts.length == 1 ? first : '$first${parts.last.characters.first}')
      .toUpperCase();
}

/// Foto do aluno, ou as iniciais. A foto é pedida uma vez e fica guardada.
class StudentAvatar extends StatefulWidget {
  final String studentId;
  final String name;
  final double size;

  const StudentAvatar(
      {super.key, required this.studentId, required this.name, this.size = 46});

  @override
  State<StudentAvatar> createState() => _StudentAvatarState();
}

class _StudentAvatarState extends State<StudentAvatar> {
  Uint8List? _photo;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(StudentAvatar old) {
    super.didUpdateWidget(old);
    _load();
  }

  Future<void> _load() async {
    final cache = StudentPhotoCache.instance;
    final id = widget.studentId;
    _photo = cache.peek(id);
    if (cache.has(id)) return;
    final token = context.read<AuthProvider>().token;
    if (token == null) return;
    final photo = await cache.load(id, token);
    if (mounted && id == widget.studentId && photo != null) {
      setState(() => _photo = photo);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (background, foreground) =
        AppColors.of(context).avatar(widget.studentId);
    final photo = _photo;
    final pixels =
        (widget.size * MediaQuery.devicePixelRatioOf(context)).round();
    final initials = Center(
      child: Text(nameInitials(widget.name),
          textScaler: TextScaler.noScaling,
          style: appText(widget.size * .34, foreground,
              weight: FontWeight.w700, height: 1)),
    );
    return ExcludeSemantics(
      child: ClipOval(
        child: Container(
          width: widget.size,
          height: widget.size,
          color: background,
          child: photo == null
              ? initials
              : Image.memory(photo,
                  fit: BoxFit.cover,
                  cacheWidth: pixels,
                  gaplessPlayback: true,
                  errorBuilder: (_, __, ___) => initials),
        ),
      ),
    );
  }
}

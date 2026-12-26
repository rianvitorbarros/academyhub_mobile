import 'package:academyhub_mobile/util/student_directory_rules.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:academyhub_mobile/widgets/kit/student_avatar.dart';
import 'package:flutter/material.dart';

/// Linha da lista: número, foto, nome, turma e idade, responsável e ⋮.
class StudentListRow extends StatelessWidget {
  final StudentEntry entry;
  final int number;
  final DateTime today;
  final VoidCallback onOpen;
  final VoidCallback onActions;

  const StudentListRow({
    super.key,
    required this.entry,
    required this.number,
    required this.today,
    required this.onOpen,
    required this.onActions,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final student = entry.student;
    final name = student.fullName.trim();
    return Material(
      color: c.card,
      shape: Border(bottom: BorderSide(color: c.divider)),
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 4, 12),
            child: Row(children: [
              Container(
                constraints: const BoxConstraints(minWidth: 30),
                alignment: Alignment.centerRight,
                child: Text('$number',
                    semanticsLabel: 'Número $number',
                    style: appText(13, c.textSoft, weight: FontWeight.w600)),
              ),
              const SizedBox(width: 10),
              StudentAvatar(studentId: student.id, name: name),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Flexible(
                            child: Text(name.isEmpty ? 'Sem nome' : name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: appText(16, c.text,
                                    weight: FontWeight.w600, height: 1.25)),
                          ),
                          if (isNewStudent(entry.firstEnrollment, today)) ...[
                            const SizedBox(width: 8),
                            const AppPill('Novo', solid: true),
                          ],
                        ]),
                    const SizedBox(height: 2),
                    Text(entry.subtitle(today),
                        maxLines: largeText(context) ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: appText(13.5, c.textMid)),
                    Text(listGuardianLabel(student),
                        maxLines: largeText(context) ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: appText(13.5, c.textSoft)),
                  ],
                ),
              ),
              SizedBox.square(
                dimension: 48,
                child: AppIconButton(PhosphorIcons.dots_three_vertical_bold,
                    label: 'Ações de $name', onPressed: onActions),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Lugar da linha enquanto a lista carrega.
class StudentListRowSkeleton extends StatelessWidget {
  const StudentListRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 52, 14),
      decoration: BoxDecoration(
          color: c.card, border: Border(bottom: BorderSide(color: c.divider))),
      child: const Row(children: [
        AppSkeleton(width: 18, height: 12),
        SizedBox(width: 10),
        AppSkeleton(width: 46, height: 46, radius: 23),
        SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AppSkeleton(width: 190, height: 15),
            SizedBox(height: 8),
            AppSkeleton(width: 120, height: 12),
            SizedBox(height: 7),
            AppSkeleton(width: 150, height: 12),
          ]),
        ),
      ]),
    );
  }
}

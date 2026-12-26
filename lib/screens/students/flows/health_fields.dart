import 'package:academyhub_mobile/model/model_alunos.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';

/// Saúde do aluno em edição, igual no cadastro e na ficha.
class HealthEditor {
  final List<HealthQuestion> questions;
  final TextEditingController fever, food;

  HealthEditor([HealthInfo? info])
      : questions = _questions(info?.toJson() ?? const {}),
        fever = TextEditingController(text: info?.feverMedication ?? ''),
        food = TextEditingController(text: info?.foodObservations ?? '');

  static List<HealthQuestion> _questions(Map<String, dynamic> health) => [
        HealthQuestion('hasMedicationAllergy', 'medicationAllergyDetails',
            'Alergia a remédio', 'Quais remédios e qual reação', health),
        HealthQuestion(
            'hasAllergy',
            'allergyDetails',
            'Alergia a alimento ou outra',
            'A que é alérgico e o que fazer',
            health),
        HealthQuestion(
            'hasHealthProblem',
            'healthProblemDetails',
            'Problema de saúde',
            'Qual e que cuidado a escola precisa ter',
            health),
        HealthQuestion('takesMedication', 'medicationDetails',
            'Toma remédio todo dia', 'Remédio, dose e horário', health),
        HealthQuestion('hasDisability', 'disabilityDetails', 'Deficiência',
            'Qual e de que apoio precisa', health),
        HealthQuestion(
            'hasVisionProblem',
            'visionProblemDetails',
            'Problema de visão',
            'Usa óculos? Precisa sentar na frente?',
            health),
      ];

  Map<String, dynamic> get values => {
        for (final item in questions) ...{
          item.flag: item.on,
          item.text: item.on ? item.details.text.trim() : '',
        },
        'feverMedication': fever.text.trim(),
        'foodObservations': food.text.trim(),
      };

  void dispose() {
    fever.dispose();
    food.dispose();
    for (final item in questions) {
      item.details.dispose();
    }
  }
}

class HealthQuestion {
  final String flag;
  final String text;
  final String label;
  final String hint;
  final TextEditingController details;
  bool on;

  HealthQuestion(
      this.flag, this.text, this.label, this.hint, Map<String, dynamic> health)
      : details = TextEditingController(text: health[text]?.toString() ?? ''),
        on = health[flag] == true;
}

class HealthFields extends StatefulWidget {
  final HealthEditor editor;
  const HealthFields(this.editor, {super.key});

  @override
  State<HealthFields> createState() => _HealthFieldsState();
}

class _HealthFieldsState extends State<HealthFields> {
  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final item in widget.editor.questions) ...[
          AppSwitch(item.label,
              value: item.on,
              onChanged: (value) => setState(() => item.on = value)),
          if (item.on)
            AppField('Detalhes',
                controller: item.details,
                hint: item.hint,
                lines: 2,
                capitalization: TextCapitalization.sentences),
        ],
        const SizedBox(height: 12),
        AppField('Remédio em caso de febre',
            controller: widget.editor.fever,
            hint: 'Remédio e dose autorizados',
            capitalization: TextCapitalization.sentences),
        AppField('Observações sobre alimentação',
            controller: widget.editor.food,
            lines: 2,
            capitalization: TextCapitalization.sentences),
      ]);
}

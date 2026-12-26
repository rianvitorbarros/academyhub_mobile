import 'package:academyhub_mobile/model/model_alunos.dart';

/// Uma informação de saúde da ficha, da mais grave para a menos.
class HealthItem {
  final String title;
  final String details;

  /// Pede atenção da escola; as demais são só informação.
  final bool alert;
  final bool severe;
  const HealthItem(this.title, this.details,
      {this.alert = true, this.severe = false});
}

List<HealthItem> healthItems(HealthInfo health) {
  final raw = health.raw;
  String text(String key) => raw[key]?.toString().trim() ?? '';
  String list(String key) => raw[key] is List
      ? (raw[key] as List)
          .map((item) => item.toString().trim())
          .where((item) => item.isNotEmpty)
          .join(', ')
      : '';
  String join(List<String> parts) {
    final filled = parts.where((part) => part.isNotEmpty).toSet().join('. ');
    return filled.isEmpty ? 'Detalhes não informados.' : filled;
  }

  final contact = raw['emergencyContact'];
  final emergency = contact is Map
      ? [contact['name'], contact['relationship'], contact['phoneNumber']]
          .map((part) => part?.toString().trim() ?? '')
          .where((part) => part.isNotEmpty)
          .join(' · ')
      : '';
  return [
    if (health.hasMedicationAllergy)
      HealthItem('Alergia a remédio', join([health.medicationAllergyDetails]),
          severe: true),
    if (health.hasAllergy || raw['hasAllergies'] == true)
      HealthItem('Alergia', join([health.allergyDetails, list('allergies')]),
          severe: true),
    if (health.hasHealthProblem || raw['hasHealthCondition'] == true)
      HealthItem(
          'Problema de saúde',
          join([
            health.healthProblemDetails,
            text('healthConditionDetails'),
          ])),
    if (health.hasDisability)
      HealthItem(
          'Deficiência',
          join([
            health.disabilityDetails,
            list('disabilities'),
            text('accessibilityNeeds'),
          ])),
    if (raw['hasNeurodevelopmentalCondition'] == true)
      HealthItem(
          'Neurodesenvolvimento',
          join([
            list('neurodevelopmentalConditions'),
            text('neurodevelopmentalDetails'),
          ])),
    if (health.takesMedication || raw['usesContinuousMedication'] == true)
      HealthItem(
          'Remédio de uso contínuo',
          join([
            health.medicationDetails,
            text('continuousMedicationName'),
            text('continuousMedicationGuidance'),
          ])),
    if (raw['hasFoodRestriction'] == true)
      HealthItem('Restrição alimentar',
          join([list('foodRestrictions'), text('foodRestrictionDetails')])),
    if (health.hasVisionProblem || raw['wearsGlasses'] == true)
      HealthItem(
          'Visão',
          join([
            health.visionProblemDetails,
            text('glassesUseDetails'),
            if (raw['needsFrontSeat'] == true) 'Precisa sentar na frente',
          ]),
          alert: false),
    if (health.feverMedication.trim().isNotEmpty)
      HealthItem('Em caso de febre', health.feverMedication.trim(),
          alert: false),
    if (health.foodObservations.trim().isNotEmpty)
      HealthItem('Alimentação', health.foodObservations.trim(), alert: false),
    if (emergency.isNotEmpty)
      HealthItem('Contato de emergência', emergency, alert: false),
    if (text('generalNotes').isNotEmpty)
      HealthItem('Observações', text('generalNotes'), alert: false),
  ];
}

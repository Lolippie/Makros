/// Tour mesuré (BODY-08), en centimètres.
enum BodyMeasurementType { waist, hips, chest, neck, arm, forearm, thigh, calf }

/// Une mensuration prise à une date : une ligne par tour, on peut n'en
/// mesurer qu'un (décision du 20 décembre 2026).
class BodyMeasurement {
  BodyMeasurement({
    required this.id,
    required this.userId,
    required this.type,
    required this.centimeters,
    required this.measuredAt,
    this.notes,
  }) {
    if (!(centimeters.isFinite && centimeters > 0 && centimeters <= 300)) {
      throw ArgumentError.value(centimeters, 'centimeters');
    }
  }

  final String id;
  final String userId;
  final BodyMeasurementType type;
  final double centimeters;
  final DateTime measuredAt;
  final String? notes;
}

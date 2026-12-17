sealed class ReportMeasurement {
  const ReportMeasurement();
  static ReportMeasurement parse(Object? raw, double max) {
    if (raw == null || (raw is String && raw.trim().isEmpty)) return const MissingMeasurement();
    final value = raw is num ? raw.toDouble() : raw is String ? double.tryParse(raw) : null;
    if (value == null || !value.isFinite || value <= 0 || value > max) return const InvalidMeasurement();
    return RecordedMeasurement._(value);
  }
}
final class RecordedMeasurement extends ReportMeasurement {
  const RecordedMeasurement._(this.value);
  final double value;
}
final class MissingMeasurement extends ReportMeasurement {
  const MissingMeasurement();
}
final class InvalidMeasurement extends ReportMeasurement {
  const InvalidMeasurement();
}
DateTime? parseReportDate(String? text) {
  if (text == null) return null;
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2})(?::(\d{2})(?:\.\d+)?)?(?:Z|[+-]\d{2}:\d{2})?$').firstMatch(text.trim());
  if (match == null) return null;
  final p = List.generate(6, (i) => int.parse(match.group(i + 1) ?? '0'));
  final d = DateTime.utc(p[0],p[1],p[2],p[3],p[4],p[5]);
  if (d.year != p[0] || d.month != p[1] || d.day != p[2] || d.hour != p[3] || d.minute != p[4] || d.second != p[5] || d.year < 1900 || d.year > 2200) return null;
  return DateTime.tryParse(text.trim());
}
/// Technical bounds, not clinical reference ranges.
class ReportDraft {
  ReportDraft(Map<String, Object?> raw, this.date)
    : weight = ReportMeasurement.parse(raw['weight'], 1000),
      fat = ReportMeasurement.parse(raw['bodyFatPercent'], 100),
      muscle = ReportMeasurement.parse(raw['muscleMass'], 1000),
      visceral = ReportMeasurement.parse(raw['visceralFat'], 1000);
  final DateTime? date;
  final ReportMeasurement weight, fat, muscle, visceral;
  bool get isValid {
    final w = weight;
    final m = muscle;
    return date != null && date!.year >= 1900 && date!.year <= 2200 && w is RecordedMeasurement && m is RecordedMeasurement && fat is RecordedMeasurement && visceral is RecordedMeasurement && m.value <= w.value;
  }
  Map<String, double> validatedValues() {
    if (!isValid) throw const FormatException('Invalid or incomplete report.');
    return {'weight': (weight as RecordedMeasurement).value, 'bodyFatPercent': (fat as RecordedMeasurement).value, 'muscleMass': (muscle as RecordedMeasurement).value, 'visceralFat': (visceral as RecordedMeasurement).value};
  }
}

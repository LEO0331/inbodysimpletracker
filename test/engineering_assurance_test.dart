import 'dart:convert';
import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:inbodysimpletracker/core/utils/operation_trace.dart';
import 'package:inbodysimpletracker/core/utils/inbody_parser.dart';
import 'package:inbodysimpletracker/core/utils/health_units.dart';
import 'package:inbodysimpletracker/core/utils/health_aggregation.dart';
import 'package:inbodysimpletracker/data/models/health_observation.dart';
import 'package:inbodysimpletracker/data/models/inbody_report.dart';
import 'package:inbodysimpletracker/data/models/report_measurement.dart';
import 'package:inbodysimpletracker/data/services/firestore_service.dart';
import 'package:inbodysimpletracker/data/services/health_daily_cache.dart';

void main() {
  test('operation tracing is fixed-vocabulary and deterministic', () {
    final events = <String>[];
    final trace = OperationTrace(OperationKind.reportSave, sink: events.add, elapsed: () => 12);
    trace.finish(OperationOutcome.uncertain);
    trace.finish(OperationOutcome.completed);
    expect(events, ['operation=reportSave outcome=uncertain elapsed_ms=12']);
  });
  test('synthetic OCR golden: missing values and dates remain absent', () {
    expect(InbodyParser.parseCandidate('Weight 70.5'), {
      'weight': 70.5, 'bodyFatPercent': null, 'muscleMass': null, 'visceralFat': null, 'reportDate': null,
    });
    expect(InbodyParser.parseCandidate('2026-01-02 10:30 Weight 70 Body Fat 20 Muscle Mass 30 Visceral Fat 5'), {
      'weight': 70.0, 'bodyFatPercent': 20.0, 'muscleMass': 30.0, 'visceralFat': 5.0, 'reportDate': '2026-01-02T10:30:00.000',
    });
    expect(InbodyParser.parseCandidate('2026-02-31 10:30')['reportDate'], isNull);
    expect(parseReportDate('2026-02-31 10:00'), isNull);
  });
  test('measurement refinement rejects zero, nonfinite, missing and inconsistent input', () {
    final date = DateTime.utc(2026);
    final raw = <String, Object?>{'weight': 70, 'bodyFatPercent': 20, 'muscleMass': 30, 'visceralFat': 5};
    expect(ReportDraft(raw, date).isValid, isTrue);
    expect(ReportDraft({...raw, 'weight': 0}, date).isValid, isFalse);
    expect(ReportDraft({...raw, 'muscleMass': 71}, date).isValid, isFalse);
    expect(ReportDraft({...raw, 'bodyFatPercent': 101}, date).isValid, isFalse);
    expect(ReportDraft({...raw, 'weight': double.nan}, date).isValid, isFalse);
    expect(ReportDraft({...raw, 'visceralFat': null}, date).isValid, isFalse);
    expect(ReportDraft(raw, null).isValid, isFalse);
    expect(ReportMeasurement.parse(null, 100), isA<MissingMeasurement>());
    expect(ReportMeasurement.parse('invalid', 100), isA<InvalidMeasurement>());
    expect(normalizeHealthUnit(HealthMetric.hrvSdnn, 's', '1e308'), isNull);
  });
  // Test the refinement directly: a zero weight in a full draft would also
  // be rejected by the muscle <= weight invariant, masking a zero-guard mutant.
  test('mutation contract: zero measurement rejected by refinement', () {
    for (final raw in [0, 0.0, -0.0, '0', '0.0']) {
      expect(ReportMeasurement.parse(raw, 100), isA<InvalidMeasurement>());
    }
    expect(ReportMeasurement.parse(0.01, 100), isA<RecordedMeasurement>());
  });
  test('mutation contract: muscle cannot exceed weight', () {
    final raw = <String, Object?>{'weight': 70, 'bodyFatPercent': 20, 'muscleMass': 71, 'visceralFat': 5};
    expect(ReportDraft(raw, DateTime.utc(2026)).isValid, isFalse);
    expect(ReportDraft({...raw, 'muscleMass': 70}, DateTime.utc(2026)).isValid, isTrue);
  });
  test('mutation contract: overflow in unit conversion rejected', () {
    expect(normalizeHealthUnit(HealthMetric.hrvSdnn, 's', '1e308'), isNull);
    expect(normalizeHealthUnit(HealthMetric.hrvSdnn, 's', '0.05')?.value, 50);
  });
  test('report identity is repeat-safe and owner-scoped', () {
    final raw = <String, dynamic>{'reportDate': '2026-01-01T10:00:00Z', 'weight': 70, 'bodyFatPercent': 20, 'muscleMass': 30, 'visceralFat': 5};
    final a = InbodyReport.tryValidated('', raw)!;
    final b = InbodyReport.tryValidated('', {...raw, 'reportDate': '2026-01-01T18:00:00+08:00'})!;
    expect(reportDocumentId('owner-a', a), reportDocumentId('owner-a', b));
    expect(reportDocumentId('owner-a', a), isNot(reportDocumentId('owner-b', a)));
    expect(InbodyReport.tryValidated('', {...raw, 'weight': 0}), isNull);
  });
  test('seeded parser and unit properties (seed 9374)', () {
    final random = Random(9374);
    for (var i = 0; i < 500; i++) {
      final weight = 1 + random.nextDouble() * 300;
      final v = normalizeHealthUnit(HealthMetric.weight, 'g', (weight * 1000).toString())!;
      expect(v.value, closeTo(weight, 1e-9), reason: 'seed 9374 case $i');
      final noise = String.fromCharCodes(List.generate(random.nextInt(300), (_) => 32 + random.nextInt(95)));
      final candidate = InbodyParser.parseCandidate(noise);
      expect(candidate.keys.toSet(), {'weight','bodyFatPercent','muscleMass','visceralFat','reportDate'});
      expect(ReportMeasurement.parse('NaN', 100), isA<InvalidMeasurement>());
    }
  });
  test('differential cache encoding and independent interval union oracle (seed 9374)', () async {
    final random = Random(9374);
    final day = DateTime.utc(2026, 1, 1);
    for (var i = 0; i < 30; i++) {
      final minutes = <int>{};
      final observations = <HealthObservation>[];
      for (var j = 0; j < 20; j++) {
        final start = random.nextInt(120);
        final end = start + 1 + random.nextInt(30);
        minutes.addAll(List.generate(end - start, (k) => start + k));
        observations.add(HealthObservation(id: '$j', logicalId: '$j', metric: HealthMetric.sleep, source: 'Synthetic', rawValue: 'asleep', originalUnit: '', canonicalUnit: 'min', start: day.add(Duration(minutes: start)), end: day.add(Duration(minutes: end)), offsetMinutes: 0, category: 'asleep'));
      }
      final direct = computeDailyHealthSummaries(observations).single;
      expect(direct.value, minutes.length.toDouble(), reason: 'seed 9374 case $i');
      final cached = await aggregateCachedHealthDay(observations, day, 0, limited: false, incomplete: false);
      final decoded = CachedHealthDay.decode(cached.encode(), day, HealthMetric.sleep, 'Synthetic');
      expect(decoded.summaries.single.value, direct.value);
      expect(decoded.summaries.single.stages, direct.stages);
      expect(jsonDecode(decoded.encode()), jsonDecode(cached.encode()));
      expect(computeDailyHealthSummaries(observations.reversed.toList()).single.value, direct.value);
    }
  });
}

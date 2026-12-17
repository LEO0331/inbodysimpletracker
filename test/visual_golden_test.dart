import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inbodysimpletracker/data/models/inbody_report.dart';
import 'package:inbodysimpletracker/presentation/dashboard/progress_chart.dart';
import 'package:inbodysimpletracker/presentation/dashboard/report_card.dart';
import 'package:inbodysimpletracker/presentation/health/health_entry_page.dart';

void main() {
  const key = Key('golden');
  final report = InbodyReport(id: 'synthetic', reportDate: DateTime(2026, 1, 1), weight: 70, bodyFatPercent: 20, muscleMass: 30, visceralFat: 5);
  Future<void> snapshot(WidgetTester tester, Widget child, String name) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en', 'US'),
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.blue),
      home: RepaintBoundary(key: key, child: child),
    ));
    await tester.pumpAndSettle();
    await expectLater(find.byKey(key), matchesGoldenFile('goldens/$name.png'));
  }
  testWidgets('synthetic report card visual baseline', (tester) => snapshot(tester, Scaffold(body: ReportCard(report: report, index: 1)), 'report_card'));
  testWidgets('empty chart visual baseline', (tester) => snapshot(tester, const Scaffold(body: InbodyChart(reports: [])), 'empty_chart'));
  testWidgets('locked vault visual baseline', (tester) => snapshot(tester, const HealthEntryPage(), 'locked_vault'));
}

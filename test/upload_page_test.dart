// ignore_for_file: subtype_of_sealed_class

import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:inbodysimpletracker/presentation/upload/upload_page.dart';
import 'package:inbodysimpletracker/logic/providers/auth_provider.dart';
import 'package:inbodysimpletracker/logic/providers/mqtt_provider.dart';
import 'package:inbodysimpletracker/core/services/file_service.dart';
import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;

class MockAuthProvider extends Mock implements AuthProvider {}

class MockMqttProvider extends Mock implements MqttProvider {}

class MockFileService extends Mock implements FileService {}

class MockFirebaseFirestore extends Mock implements FirebaseFirestore {}

class MockCollectionReference extends Mock
    implements CollectionReference<Map<String, dynamic>> {}

class MockDocumentReference extends Mock
    implements DocumentReference<Map<String, dynamic>> {}

class MockUser extends Mock implements User {}

void main() {
  late MockAuthProvider mockAuth;
  late MockMqttProvider mockMqtt;
  late MockFileService mockFileService;
  late MockFirebaseFirestore mockFirestore;
  late MockCollectionReference mockReportsCollection;
  late MockUser mockUser;

  setUpAll(() {
    registerFallbackValue(Uint8List(0));
  });

  setUp(() {
    mockAuth = MockAuthProvider();
    mockMqtt = MockMqttProvider();
    mockFileService = MockFileService();
    mockFirestore = MockFirebaseFirestore();
    mockReportsCollection = MockCollectionReference();
    mockUser = MockUser();

    when(() => mockAuth.user).thenReturn(mockUser);
    when(() => mockUser.uid).thenReturn('uid_123');

    final mockUsersCollection = _MockCollectionReference();
    final mockUserDoc = _MockDocumentReference();
    when(
      () => mockFirestore.collection('users'),
    ).thenReturn(mockUsersCollection);
    when(() => mockUsersCollection.doc('uid_123')).thenReturn(mockUserDoc);
    when(
      () => mockUserDoc.collection('reports'),
    ).thenReturn(mockReportsCollection);

    when(() => mockFileService.dispose()).thenAnswer((_) {});
  });

  Widget createWidgetToTest() {
    return MaterialApp(
      home: MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: mockAuth),
          ChangeNotifierProvider<MqttProvider>.value(value: mockMqtt),
        ],
        child: UploadPage(
          firestore: mockFirestore,
          fileService: mockFileService,
        ),
      ),
    );
  }

  group('UploadPage Comprehensive Tests', () {
    testWidgets('Should handle successful image OCR and review and save', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final mockOcrText = '2026-01-01 10:00 Weight 75.5kg Body Fat 18.2% Muscle Mass 38.0kg Visceral Fat 5';
      when(
        () => mockFileService.recognizeImage(any(), any()),
      ).thenAnswer((_) async => mockOcrText);
      final doc = _MockDocumentReference();
      when(() => mockReportsCollection.doc(any())).thenReturn(doc);
      when(() => doc.set(any())).thenAnswer((_) async {});

      await tester.pumpWidget(createWidgetToTest());

      final state = tester.state<UploadPageState>(find.byType(UploadPage));
      await state.processImageBytes(Uint8List(10), 'test.jpg');

      await tester.pumpAndSettle();
      verifyNever(() => doc.set(any()));
      await tester.tap(find.text('confirm'));
      await tester.pumpAndSettle();

      expect(
        find.text('The data has been successfully saved to the cloud.'),
        findsOneWidget,
      );
      verify(() => doc.set(any())).called(1);
    });

    testWidgets('Should review and save Chinese InBody 270 OCR metrics', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      const mockOcrText = '''
        檢測日期/時間 2026.05.18. 20:08
        體重 71.3 kg
        骨骼肌重 27.4 kg
        體脂肪率 30.1 %
        內臟脂肪級別 9
      ''';
      when(
        () => mockFileService.recognizeImage(any(), any()),
      ).thenAnswer((_) async => mockOcrText);
      final doc = _MockDocumentReference();
      when(() => mockReportsCollection.doc(any())).thenReturn(doc);
      when(() => doc.set(any())).thenAnswer((_) async {});

      await tester.pumpWidget(createWidgetToTest());

      final state = tester.state<UploadPageState>(find.byType(UploadPage));
      await state.processImageBytes(Uint8List(10), 'test.jpg');

      await tester.pumpAndSettle();

      verifyNever(() => doc.set(any()));
      await tester.tap(find.text('confirm'));
      await tester.pumpAndSettle();
      final savedReport =
          verify(() => doc.set(captureAny())).captured.single
              as Map<String, dynamic>;
      expect(savedReport['weight'], 71.3);
      expect(savedReport['bodyFatPercent'], 30.1);
      expect(savedReport['muscleMass'], 27.4);
      expect(savedReport['visceralFat'], 9.0);
      expect(
        (savedReport['reportDate'] as Timestamp).toDate(),
        DateTime(2026, 5, 18, 20, 8),
      );
      expect(
        find.text('The data has been successfully saved to the cloud.'),
        findsOneWidget,
      );
    });

    testWidgets('Should handle successful PDF extraction and review and save', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final mockPdfText = '2026-01-01 10:00 Weight 80.0kg Body Fat 20.0% Muscle Mass 40.0kg Visceral Fat 5';
      when(
        () => mockFileService.extractPdfText(any()),
      ).thenAnswer((_) async => mockPdfText);
      final doc = _MockDocumentReference();
      when(() => mockReportsCollection.doc(any())).thenReturn(doc);
      when(() => doc.set(any())).thenAnswer((_) async {});

      await tester.pumpWidget(createWidgetToTest());

      final state = tester.state<UploadPageState>(find.byType(UploadPage));
      await state.processPdf(Uint8List(10));

      await tester.pumpAndSettle();
      verifyNever(() => doc.set(any()));
      await tester.tap(find.text('confirm'));
      await tester.pumpAndSettle();

      expect(
        find.text('The data has been successfully saved to the cloud.'),
        findsOneWidget,
      );
      verify(() => doc.set(any())).called(1);
    });

    testWidgets('Should show manual entry if OCR text has no metrics', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      when(
        () => mockFileService.recognizeImage(any(), any()),
      ).thenAnswer((_) async => 'No metrics here');

      await tester.pumpWidget(createWidgetToTest());

      final state = tester.state<UploadPageState>(find.byType(UploadPage));
      await state.processImageBytes(Uint8List(10), 'test.jpg');

      await tester.pumpAndSettle();

      expect(find.text('Manual Input'), findsOneWidget);
      await tester.tap(find.text('confirm'));
      await tester.pumpAndSettle();
      expect(find.text('Check the date, all measurements and your signed-in account.'), findsOneWidget);
      verifyNever(() => mockReportsCollection.doc(any()));
      await tester.tap(find.text('cancel'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Manual Input'), findsNothing);
      await tester.ensureVisible(find.text('Manual Entry'));
      await tester.tap(find.text('Manual Entry'));
      await tester.pumpAndSettle();
      expect(find.text('Manual Input'), findsOneWidget);
      await tester.tap(find.text('cancel'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      verifyNever(() => mockReportsCollection.doc(any()));
    });
  });
}

// Helper mocks
class _MockCollectionReference extends Mock
    implements CollectionReference<Map<String, dynamic>> {}

class _MockDocumentReference extends Mock
    implements DocumentReference<Map<String, dynamic>> {}

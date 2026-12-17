import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import '../models/inbody_report.dart';
import '../../core/utils/operation_trace.dart';

String reportDocumentId(String uid, InbodyReport report) {
  if (!report.isValid) throw const FormatException('Invalid report.');
  return sha256.convert(utf8.encode(jsonEncode([uid, report.reportDate.toUtc().microsecondsSinceEpoch, report.weight, report.bodyFatPercent, report.muscleMass, report.visceralFat]))).toString();
}
class FirestoreService {
  final FirebaseFirestore _db;
  FirestoreService({FirebaseFirestore? db}) : _db = db ?? FirebaseFirestore.instance;
  Future<void> addReport(String uid, InbodyReport report) async {
    final id = reportDocumentId(uid, report);
    final trace = OperationTrace(OperationKind.reportSave);
    try {
      await _db.collection('users').doc(uid).collection('reports').doc(id).set(report.toMap());
      trace.finish(OperationOutcome.completed);
    } catch (_) {
      trace.finish(OperationOutcome.uncertain);
      rethrow;
    }
  }
  Stream<List<InbodyReport>> getReports(String uid) => _db.collection('users').doc(uid).collection('reports').orderBy('reportDate', descending: true).snapshots().map((snapshot) => snapshot.docs.map((doc) => InbodyReport.tryValidated(doc.id, doc.data())).whereType<InbodyReport>().toList());
}

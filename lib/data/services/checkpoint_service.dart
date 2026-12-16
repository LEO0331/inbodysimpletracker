import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/training_checkpoint.dart';
import 'checkpoint_repository.dart';

/// Decode acknowledged metadata while retaining older records without dates.
List<TrainingCheckpoint> decodeCheckpointSnapshotRecords(
  Iterable<({String id, Map<String, dynamic> data, bool hasPendingWrites})>
  records,
) {
  final checkpoints = records
      .where((record) => !record.hasPendingWrites)
      .map((record) => TrainingCheckpoint.fromMap(record.id, record.data))
      .toList();
  checkpoints.sort((a, b) {
    final dateOrder = b.checkpointDate.compareTo(a.checkpointDate);
    return dateOrder != 0 ? dateOrder : a.id.compareTo(b.id);
  });
  return checkpoints;
}

class CheckpointService implements CheckpointRepository {
  final FirebaseFirestore? _providedDb;
  FirebaseFirestore get _db => _providedDb ?? FirebaseFirestore.instance;

  CheckpointService({FirebaseFirestore? db}) : _providedDb = db;

  CollectionReference<Map<String, dynamic>> _collection(String uid) =>
      _db.collection('users').doc(uid).collection('checkpoints');

  @override
  String createId(String uid) => _collection(uid).doc().id;

  @override
  Stream<List<TrainingCheckpoint>> getCheckpoints(String uid) =>
      _collection(uid)
          .snapshots(includeMetadataChanges: true)
          .map(
            (snapshot) => decodeCheckpointSnapshotRecords(
              snapshot.docs.map(
                (doc) => (
                  id: doc.id,
                  data: doc.data(),
                  hasPendingWrites: doc.metadata.hasPendingWrites,
                ),
              ),
            ),
          );

  @override
  Future<void> saveCheckpoint(String uid, TrainingCheckpoint checkpoint) =>
      _collection(uid).doc(checkpoint.id).set(checkpoint.toMap());

  /// A server-only read: cached absence is not evidence of a failed write.
  Future<bool> confirmedCheckpoint(String uid, String id) async {
    final doc = await _collection(uid).doc(id).get(const GetOptions(source: Source.server));
    return doc.exists && !doc.metadata.hasPendingWrites;
  }

  @override
  Future<void> deleteCheckpoint(String uid, String id) =>
      _collection(uid).doc(id).delete();
}

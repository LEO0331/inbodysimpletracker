import '../models/training_checkpoint.dart';

abstract interface class CheckpointRepository {
  String createId(String uid);
  Stream<List<TrainingCheckpoint>> getCheckpoints(String uid);
  Future<void> saveCheckpoint(String uid, TrainingCheckpoint checkpoint);
  Future<void> deleteCheckpoint(String uid, String id);
}

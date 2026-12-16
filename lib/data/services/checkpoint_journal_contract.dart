enum CheckpointStage { pendingCopy, copied, pendingMetadata }
abstract interface class CheckpointJournal {
  Future<void> record(String owner, String id, CheckpointStage stage);
  Future<void> clear(String owner, String id);
  Future<Map<String, CheckpointStage>> pending(String owner);
}

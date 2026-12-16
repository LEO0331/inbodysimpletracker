import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:inbodysimpletracker/data/services/checkpoint_journal_contract.dart';
import 'package:inbodysimpletracker/data/services/checkpoint_journal_io.dart';

void main() {
  test('journal survives reopen, isolates owners and rejects traversal', () async {
    final dir = await Directory.systemTemp.createTemp('synthetic-checkpoint-journal');
    addTearDown(() => dir.delete(recursive: true));
    final journal = DeviceCheckpointJournal(directory: () async => dir);
    await journal.record('synthetic-owner', 'abc', CheckpointStage.pendingCopy);
    await journal.record('synthetic-owner', 'abc', CheckpointStage.pendingMetadata);
    final reopened = DeviceCheckpointJournal(directory: () async => dir);
    expect(await reopened.pending('synthetic-owner'), {'abc': CheckpointStage.pendingMetadata});
    expect(await reopened.pending('other-owner'), isEmpty);
    await expectLater(reopened.record('synthetic-owner', '../escape', CheckpointStage.copied), throwsFormatException);
    await reopened.clear('synthetic-owner', 'abc');
    expect(await reopened.pending('synthetic-owner'), isEmpty);
  });
}

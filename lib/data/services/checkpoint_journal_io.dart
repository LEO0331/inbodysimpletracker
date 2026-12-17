import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'checkpoint_journal_contract.dart';

CheckpointJournal createCheckpointJournal() => DeviceCheckpointJournal();
class DeviceCheckpointJournal implements CheckpointJournal {
  DeviceCheckpointJournal({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationDocumentsDirectory;
  final Future<Directory> Function() _directory;
  Future<Directory> _owner(String owner) async {
    final root = await _directory();
    final videos = Directory('${root.path}/training_videos');
    final journal = Directory('${videos.path}/checkpoint_journal');
    final result = Directory('${journal.path}/${sha256.convert(utf8.encode(owner))}');
    for (final dir in [videos, journal, result]) {
      if (await FileSystemEntity.type(dir.path, followLinks: false) == FileSystemEntityType.link) throw StateError('Unsafe recovery directory.');
      await dir.create(recursive: true);
    }
    if (Platform.isIOS) await const MethodChannel('inbody/local_video').invokeMethod<void>('excludeFromBackup');
    return result;
  }
  Future<File> _file(String owner, String id) async {
    if (!RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch(id)) throw const FormatException('Invalid checkpoint ID.');
    final dir = await _owner(owner);
    final file = File('${dir.path}/$id.json');
    if (await FileSystemEntity.type(file.path, followLinks: false) == FileSystemEntityType.link) throw StateError('Unsafe recovery record.');
    return file;
  }
  @override
  Future<void> record(String owner, String id, CheckpointStage stage) async {
    final target = await _file(owner, id);
    final temp = File('${target.path}.tmp');
    if (await FileSystemEntity.type(temp.path, followLinks: false) == FileSystemEntityType.link) throw StateError('Unsafe recovery record.');
    await temp.writeAsString(jsonEncode({'version': 1, 'stage': stage.name}), flush: true);
    await temp.rename(target.path);
  }
  @override
  Future<void> clear(String owner, String id) async {
    final file = await _file(owner, id);
    if (await file.exists()) await file.delete();
  }
  @override
  Future<Map<String, CheckpointStage>> pending(String owner) async {
    final result = <String, CheckpointStage>{};
    await for (final entity in (await _owner(owner)).list(followLinks: false)) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      final id = entity.uri.pathSegments.last.replaceFirst(RegExp(r'\.json$'), '');
      if (!RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch(id)) throw const FormatException('Invalid recovery record.');
      final data = jsonDecode(await entity.readAsString());
      if (data is! Map || data['version'] != 1) throw const FormatException('Invalid recovery record.');
      result[id] = CheckpointStage.values.byName(data['stage'] as String);
    }
    return result;
  }
}

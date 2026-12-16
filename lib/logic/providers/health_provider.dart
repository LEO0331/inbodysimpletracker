import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../core/utils/health_aggregation.dart';
import '../../core/utils/operation_trace.dart';
import '../../data/models/health_observation.dart';
import '../../data/services/health_repository.dart';
import '../../data/services/health_import_service.dart';
import '../../data/services/health_backup_service.dart';
import '../../data/services/health_store.dart';
import '../../data/services/health_summary_cache.dart';
import '../../data/services/healthkit_client.dart';
import '../../data/services/healthkit_repository.dart';
import '../../data/services/healthkit_refresh_service.dart';

/// A device-local vault. Never depends on a cloud account or cloud services.
class HealthProvider extends ChangeNotifier {
  HealthProvider({
    HealthRepository? repository,
    bool? personalImportEnabled,
    HealthImportService Function(HealthRepository)? importServiceFactory,
    this.healthKitClient,
  }) : repository = repository ?? createHealthRepository(),
       personalImportEnabled =
           personalImportEnabled ??
           const bool.fromEnvironment(
             'HEALTH_VAULT_VERIFIED',
             defaultValue: false,
           ),
       _importServiceFactory = importServiceFactory ?? HealthImportService.new;
  final HealthRepository repository;
  final bool personalImportEnabled;
  final HealthImportService Function(HealthRepository) _importServiceFactory;
  final HealthKitClient? healthKitClient;
  HealthKitRefreshService? _healthKitRefresh;
  HealthKitRefreshProgress? healthKitProgress;
  bool get healthKitSupported =>
      !kIsWeb &&
      (healthKitClient != null || defaultTargetPlatform == TargetPlatform.iOS);
  String get healthKitProgressLabel {
    final value = healthKitProgress;
    if (value == null) return '';
    return '${value.metric.name} · ${value.pages} pages · ${value.samples} samples · ${value.deletions} deletions';
  }

  String? _pendingImportPath;
  String? _pendingRestorePath;
  bool get hasPendingImport => _pendingImportPath != null;
  bool get hasPendingRestore => _pendingRestorePath != null;
  bool unlocked = false;
  bool busy = false;
  bool truncated = false;
  bool incompleteSleepContext = false;
  List<DateTime> withheldDays = [];
  int cacheHitDays = 0;
  bool _disposed = false;
  bool _lockRequested = false;
  String? error;
  String? resultMessage;
  HealthImportProgress? progress;
  HealthImportService? _importer;
  List<HealthDailySummary> summaries = [];
  List<HealthImportBatch> imports = [];
  List<HealthNote> notes = [];
  List<String> sources = [];
  HealthMetric metric = HealthMetric.weight;
  String? source;
  int? offsetMinutes;
  DateTime week = DateTime.now();
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _run(
    Future<void> Function() action, {
    bool needsUnlock = true,
  }) async {
    if (_disposed || busy || (needsUnlock && !unlocked)) return;
    busy = true;
    final trace = OperationTrace(OperationKind.vaultOperation);
    var outcome = OperationOutcome.completed;
    error = null;
    resultMessage = null;
    _notify();
    try {
      await action();
    } on HealthKitException catch (failure) {
      outcome = OperationOutcome.rejected;
      if (unlocked && !_lockRequested && !_disposed) error = failure.message;
    } catch (_) {
      outcome = OperationOutcome.rejected;
      error =
          'The local operation could not be completed. Your source file has not been changed. Retry after reopening the vault.';
    } finally {
      trace.finish(outcome);
      progress = null;
      _importer = null;
      healthKitProgress = null;
      _healthKitRefresh = null;
      if (_lockRequested || _disposed) {
        await _close();
        _lockRequested = false;
      }
      busy = false;
      _notify();
    }
  }

  Future<void> open() => _run(() async {
    await repository.open();
    if (_lockRequested || _disposed) return;
    unlocked = true;
    await _refresh();
    if (unlocked && _pendingImportPath != null) {
      final path = _pendingImportPath!;
      _pendingImportPath = null;
      await _performImport(path);
    }
  }, needsUnlock: false);

  /// Files pickers can background Flutter. Keep only the selected path in memory
  /// and require explicit vault reopening before touching its contents.
  Future<void> selectedImportFile(String path) async {
    if (_disposed || !personalImportEnabled) return;
    if (!unlocked || busy) {
      _pendingImportPath = path;
      _notify();
      return;
    }
    await importFile(path);
  }

  void selectedRestoreFile(String path) {
    if (_disposed || !personalImportEnabled) return;
    _pendingRestorePath = path;
    _notify();
  }

  String? takeSelectedRestoreFile() {
    if (_disposed || !unlocked) return null;
    final path = _pendingRestorePath;
    _pendingRestorePath = null;
    _notify();
    return path;
  }

  Future<void> lock() async {
    unlocked = false;
    summaries = [];
    imports = [];
    notes = [];
    sources = [];
    truncated = false;
    incompleteSleepContext = false;
    withheldDays = [];
    cacheHitDays = 0;
    progress = null;
    healthKitProgress = null;
    error = null;
    resultMessage = null;
    _lockRequested = true;
    _importer?.cancel();
    cancelHealthKitRefresh();
    _notify();
    if (!busy) {
      busy = true;
      await _close();
      _lockRequested = false;
      busy = false;
      _notify();
    }
  }

  Future<void> _close() async {
    try {
      await repository.close();
    } catch (_) {
      if (!_disposed) {
        error =
            'The local vault could not finish closing. Restart the app before reopening it.';
      }
    }
  }

  Future<void> _refresh() async {
    if (!unlocked || _lockRequested || _disposed) return;
    final day = DateTime.utc(week.year, week.month, week.day);
    final availableSources = await repository.listSources(metric);
    if (!unlocked || _lockRequested || _disposed) return;
    if (source != null && !availableSources.contains(source)) source = null;
    final cache = repository;
    if (cache is HealthSummaryCache) {
      final result = await (cache as HealthSummaryCache).queryDailySummaries(
        from: day,
        to: day.add(const Duration(days: 7)),
        metric: metric,
        source: source,
        offsetMinutes: offsetMinutes,
      );
      final batches = await repository.listImports();
      final savedNotes = await repository.listNotes(
        day,
        day.add(const Duration(days: 7)),
      );
      if (!unlocked || _lockRequested || _disposed) return;
      summaries = result.summaries;
      truncated = result.limitedDays.isNotEmpty;
      incompleteSleepContext = result.incompleteDays.isNotEmpty;
      withheldDays = <DateTime>{
        ...result.limitedDays,
        ...result.incompleteDays,
      }.toList()..sort();
      cacheHitDays = result.cacheHitDays;
      imports = batches;
      notes = savedNotes;
      sources = availableSources;
      return;
    }
    final queryFrom = day.subtract(
      Duration(days: metric == HealthMetric.sleep ? 2 : 0, hours: 14),
    );
    final rows = await repository.queryObservations(
      from: queryFrom,
      to: day.add(const Duration(days: 7, hours: 14)),
      metric: metric,
      source: source,
      limit: 5001,
    );
    final batches = await repository.listImports();
    final savedNotes = await repository.listNotes(
      day,
      day.add(const Duration(days: 7)),
    );
    if (!unlocked || _lockRequested || _disposed) return;
    truncated = rows.length > 5000;
    incompleteSleepContext =
        metric == HealthMetric.sleep &&
        rows.any((row) => !row.start.isAfter(queryFrom));
    withheldDays = truncated || incompleteSleepContext
        ? List.generate(7, (index) => day.add(Duration(days: index)))
        : [];
    cacheHitDays = 0;
    summaries = truncated || incompleteSleepContext
        ? []
        : computeDailyHealthSummaries(rows, offsetMinutes: offsetMinutes)
              .where(
                (s) =>
                    !s.date.isBefore(day) &&
                    s.date.isBefore(day.add(const Duration(days: 7))),
              )
              .toList();
    imports = batches;
    notes = savedNotes;
    sources = availableSources;
  }

  Future<void> refresh() => _run(_refresh);
  Future<void> setFilter({
    HealthMetric? selectedMetric,
    String? selectedSource,
    bool clearSource = false,
    DateTime? selectedWeek,
    int? selectedOffset,
    bool originalOffset = false,
  }) => _run(() async {
    if (selectedMetric != null) {
      metric = selectedMetric;
      source = null;
    }
    if (clearSource) {
      source = null;
    } else if (selectedSource != null) {
      source = selectedSource;
    }
    if (selectedWeek != null) week = selectedWeek;
    if (originalOffset) {
      offsetMinutes = null;
    } else if (selectedOffset != null) {
      offsetMinutes = selectedOffset;
    }
    await _refresh();
  });
  Future<void> importFile(String path) => _run(() => _performImport(path));
  Future<void> _performImport(String path) async {
    if (!personalImportEnabled) {
      error = 'Private Health import is awaiting native device validation.';
      return;
    }
    _importer = _importServiceFactory(repository);
    final result = await _importer!.importFile(
      path,
      onProgress: (value) {
        if (unlocked) {
          progress = value;
          _notify();
        }
      },
    );
    if (!unlocked) return;
    resultMessage =
        'Import completed: ${result.processed} processed, ${result.imported} imported, ${result.skipped} skipped.';
    // The service owns staging, cancellation and deduplication.
    await _refresh();
  }

  void cancelImport() => _importer?.cancel();
  Future<void> refreshHealthKit(
    Iterable<HealthMetric> selectedMetrics, {
    bool requestAuthorization = false,
  }) {
    final metrics = selectedMetrics.toSet().toList();
    return _run(() async {
      if (!personalImportEnabled) {
        error = 'Apple Health refresh is awaiting native device validation.';
        return;
      }
      final store = repository;
      if (!healthKitSupported || store is! HealthKitRepository) {
        error = 'Apple Health refresh is available in the iPhone app.';
        return;
      }
      if (metrics.isEmpty) {
        error = 'Choose at least one health category.';
        return;
      }
      _healthKitRefresh = HealthKitRefreshService(
        store as HealthKitRepository,
        client: healthKitClient,
      );
      healthKitProgress = HealthKitRefreshProgress(
        metric: metrics.first,
        pages: 0,
        samples: 0,
        deletions: 0,
      );
      _notify();
      late final HealthKitRefreshResult result;
      var refreshFailed = false;
      try {
        result = await _healthKitRefresh!.refresh(
          metrics,
          requestAuthorization: requestAuthorization,
          onProgress: (value) {
            if (unlocked && !_lockRequested && !_disposed) {
              healthKitProgress = value;
              _notify();
            }
          },
        );
      } catch (_) {
        refreshFailed = true;
        rethrow;
      } finally {
        // Earlier pages remain committed after cancellation or a later error.
        // Reload their projections without replacing the original safe error.
        if (unlocked && !_lockRequested && !_disposed) {
          try {
            await _refresh();
          } catch (_) {
            if (!refreshFailed) rethrow;
          }
        }
      }
      if (unlocked && !_lockRequested && !_disposed) {
        resultMessage =
            'Refresh completed: ${result.samples} samples, ${result.deletions} deletions. Empty results do not confirm read permission.';
      }
    });
  }

  void cancelHealthKitRefresh() {
    final service = _healthKitRefresh;
    if (service != null) {
      unawaited(service.cancel().catchError((Object _) {}));
    }
  }

  Future<void> clearHealthKitData() => _run(() async {
    if (!personalImportEnabled) {
      error = 'Apple Health refresh is awaiting native device validation.';
      return;
    }
    final store = repository;
    if (store is! HealthKitRepository) return;
    await (store as HealthKitRepository).deleteHealthKitData();
    await _refresh();
    if (unlocked && !_lockRequested && !_disposed) {
      resultMessage =
          'Fetched HealthKit data removed locally. Apple Health was not changed.';
    }
  });
  Future<void> deleteImport(String id) => _run(() async {
    await repository.deleteImport(id);
    await _refresh();
  });
  Future<void> saveNote(DateTime date, String text) => _run(() async {
    if (!personalImportEnabled) {
      error = 'Private Health notes are awaiting native device validation.';
      return;
    }
    final value = text.trim();
    if (value.isEmpty || value.length > 4000) {
      error = 'Enter a note between 1 and 4,000 characters.';
      return;
    }
    await repository.saveNote(
      HealthNote(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        date: DateTime.utc(date.year, date.month, date.day),
        text: value,
      ),
    );
    await _refresh();
  });
  Future<void> deleteNote(String id) => _run(() async {
    await repository.deleteNote(id);
    await _refresh();
  });
  Future<void> exportBackup(String path, String passphrase) => _run(() async {
    if (passphrase.length < 12) {
      error = 'Use a backup passphrase of at least 12 characters.';
      return;
    }
    await HealthBackupService(repository).exportToFile(path, passphrase);
    if (unlocked) {
      resultMessage =
          'Encrypted local-vault backup created. Videos and cloud metadata are excluded.';
    }
  });
  Future<void> restoreBackup(String path, String passphrase) => _run(() async {
    if (!personalImportEnabled) {
      error = 'Private Health restore is awaiting native device validation.';
      return;
    }
    await HealthBackupService(repository).restoreFromFile(path, passphrase);
    await _refresh();
    if (unlocked) {
      resultMessage = 'Local vault restored.';
    }
  });
  @override
  void dispose() {
    _disposed = true;
    _pendingImportPath = null;
    _pendingRestorePath = null;
    lock();
    super.dispose();
  }
}

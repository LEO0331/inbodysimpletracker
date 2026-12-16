import 'dart:developer' as developer;

/// Finite operation vocabulary; no user identifiers, file paths, values or exception strings.
enum OperationKind { reportSave, checkpointSave, vaultOperation }
enum OperationOutcome { completed, rejected, uncertain }
class OperationTrace {
  OperationTrace(this.kind, {void Function(String)? sink, int Function()? elapsed})
    : _sink = sink ?? _log, _elapsed = elapsed {
    _clock.start();
  }
  final OperationKind kind;
  final void Function(String) _sink;
  final int Function()? _elapsed;
  final Stopwatch _clock = Stopwatch();
  bool _finished = false;
  static void _log(String value) => developer.log(value, name: 'engineering.operation');
  void finish(OperationOutcome outcome) {
    if (_finished) return;
    _finished = true;
    _clock.stop();
    _sink('operation=${kind.name} outcome=${outcome.name} elapsed_ms=${_elapsed?.call() ?? _clock.elapsedMilliseconds}');
  }
}

// AST-targeted migration. Dry-run by default; review semantic changes before --write.
import 'dart:io';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

class LegacyCalls extends RecursiveAstVisitor<void> {
  final offsets = <int>[];
  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.target?.toSource() == 'InbodyParser' && node.methodName.name == 'parse') offsets.add(node.methodName.offset);
    super.visitMethodInvocation(node);
  }
}
void main(List<String> args) {
  for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
    var source = f.readAsStringSync();
    final visitor = LegacyCalls();
    parseString(content: source, throwIfDiagnostics: false).unit.accept(visitor);
    if (visitor.offsets.isEmpty) continue;
    stdout.writeln('${f.path}: ${visitor.offsets.length} legacy calls');
    if (args.contains('--write')) {
      for (final offset in visitor.offsets.reversed) { source = source.replaceRange(offset, offset + 5, 'parseCandidate'); }
      f.writeAsStringSync(source);
    }
  }
}

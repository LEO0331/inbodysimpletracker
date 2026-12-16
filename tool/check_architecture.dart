import 'dart:io';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

class Calls extends RecursiveAstVisitor<void> {
  Calls(this.path, this.errors);
  final String path;
  final List<String> errors;
  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.target?.toSource() == 'InbodyParser' && node.methodName.name == 'parse') {
      errors.add('$path uses the legacy zero-fill parser');
    }
    if (node.target?.toSource() == 'InbodyReport' && node.methodName.name == 'fromMap') {
      errors.add('$path uses the legacy default-value decoder');
    }
    super.visitMethodInvocation(node);
  }
}

void main() {
  final files = Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));
  final graph = <String, Set<String>>{};
  final errors = <String>[];
  final privateRoots = <String>[];
  for (final file in files) {
    final path = file.path.replaceAll('\\', '/');
    final unit = parseString(content: file.readAsStringSync(), path: path, throwIfDiagnostics: false).unit;
    final edges = graph[path] = {};
    if (RegExp(r'/(health[^/]*\.dart|health/[^/]+\.dart)$').hasMatch(path) && !path.endsWith('health_cloud_context.dart')) privateRoots.add(path);
    for (final directive in unit.directives) {
      final uris = <String?>[];
      if (directive is ImportDirective) {
        uris.add(directive.uri.stringValue);
        uris.addAll(directive.configurations.map((c) => c.uri.stringValue));
      } else if (directive is ExportDirective) {
        uris.add(directive.uri.stringValue);
        uris.addAll(directive.configurations.map((c) => c.uri.stringValue));
      }
      for (final uri in uris.whereType<String>()) {
        const prefix = 'package:inbodysimpletracker/';
        final resolved = uri.startsWith(prefix) ? 'lib/${uri.substring(prefix.length)}'
          : uri.contains(':') ? uri : Uri.parse(path).resolve(uri).path;
        edges.add(resolved);
        if (resolved.startsWith('lib/') && !File(resolved).existsSync()) errors.add('$path has missing import $resolved');
        if (resolved.startsWith('test/')) errors.add('$path imports tests');
        if (path.startsWith('lib/data/') && (resolved.startsWith('lib/presentation/') || resolved.startsWith('lib/logic/'))) errors.add('$path crosses the data boundary');
      }
    }
    unit.accept(Calls(path, errors));
    if (path.endsWith('/upload_page.dart') && file.readAsStringSync().contains('.collection(')) errors.add('Upload bypasses the report repository');
  }
  bool network(String path) => RegExp(r'^(package:(firebase[^/]*|cloud_firestore|mqtt_client|http|dio)/|dart:html$)').hasMatch(path);
  for (final root in privateRoots) {
    final seen = <String>{};
    void visit(String path) {
      if (!seen.add(path)) return;
      if (network(path)) errors.add('$root reaches cloud/network adapter $path');
      for (final edge in graph[path] ?? <String>{}) { visit(edge); }
    }
    visit(root);
  }
  final edgeCount = graph.values.fold<int>(0, (n, edges) => n + edges.length);
  if (graph.length < 70 || edgeCount < 100 || privateRoots.length < 10) errors.add('Architecture inspection did not cover the application');
  if (errors.isNotEmpty) {
    stderr.writeln(errors.toSet().join('\n'));
    exitCode = 1;
  } else {
    stdout.writeln('Architecture: ${graph.length} modules, $edgeCount imports, ${privateRoots.length} private roots.');
  }
}

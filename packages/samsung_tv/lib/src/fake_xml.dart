/// Lo justo de XML para comprobar una firma: lee un documento y escribe cada parte en su forma canónica. Es para la tele de mentira.
class XmlNode {
  XmlNode._(this.name, this.attributes);

  /// Lee [text], y da su elemento principal.
  factory XmlNode.parse(String text) {
    final root = XmlNode._('', const {});
    final open = [root];
    final token = RegExp(r'<\?.*?\?>|<(/?)([\w:.-]+)((?:\s+[\w:.-]+="[^"]*")*)\s*(/?)>|([^<]+)', dotAll: true);
    var end = 0;
    for (final match in token.allMatches(text)) {
      if (match.start != end) break;
      end = match.end;
      final name = match.group(2);
      if (name == null) {
        if (match.group(5) case final text?) open.last.children.add(text);
        continue;
      }
      if (match.group(1) == '/') {
        if (open.removeLast().name != name) throw const FormatException('XML mal cerrado');
        continue;
      }
      final node = XmlNode._(name, {
        for (final pair in RegExp(r'([\w:.-]+)="([^"]*)"').allMatches(match.group(3)!)) pair.group(1)!: pair.group(2)!,
      });
      open.last.children.add(node);
      if (match.group(4)!.isEmpty) open.add(node);
    }
    if (end != text.length || open.length != 1) throw const FormatException('XML a medias');
    return root.children.whereType<XmlNode>().single;
  }

  final String name;
  final Map<String, String> attributes;

  /// Elementos y textos, en su orden.
  final children = <Object>[];

  Iterable<XmlNode> get elements => children.whereType<XmlNode>();

  /// Todos los que se llaman [name], estén a la profundidad que estén.
  Iterable<XmlNode> all(String name) sync* {
    for (final element in elements) {
      if (element.name == name) yield element;
      yield* element.all(name);
    }
  }

  /// El primero que se llama [name]. Falla si no hay ninguno.
  XmlNode first(String name) => all(name).firstOrNull ?? (throw FormatException('Falta $name'));

  /// Su texto, sin espacios ni saltos de línea.
  String get text => children.whereType<String>().join().replaceAll(RegExp(r'\s'), '');

  /// Su forma canónica, suelto del documento. [space] es el espacio de nombres que hereda.
  String canonical(String space) => _write({'xmlns': space, ...attributes});

  String _write(Map<String, String> attributes) {
    bool isSpace(String name) => name == 'xmlns' || name.startsWith('xmlns:');
    final names = attributes.keys.toList()..sort((a, b) => isSpace(a) == isSpace(b) ? a.compareTo(b) : (isSpace(a) ? -1 : 1));
    final content = children.map((child) => child is XmlNode ? child._write(child.attributes) : '$child').join();
    return '<$name${names.map((name) => ' $name="${attributes[name]}"').join()}>$content</$name>';
  }
}

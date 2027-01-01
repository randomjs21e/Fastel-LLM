import 'dart:math' as math;

/// Safe pure-Dart arithmetic evaluator (no eval, no Process, works offline on Android).
class MathEvalException implements Exception {
  MathEvalException(this.message);
  final String message;

  @override
  String toString() => message;
}

double evaluateMath(String expression) {
  final cleaned = expression
      .replaceAll('×', '*')
      .replaceAll('÷', '/')
      .replaceAll('−', '-')
      .replaceAll(',', '.')
      .trim();
  if (cleaned.isEmpty) throw MathEvalException('İfade boşdur');
  final parser = _ExprParser(cleaned);
  final value = parser.parseExpression();
  parser.skipSpaces();
  if (!parser.atEnd) {
    throw MathEvalException('Gözlənilməyən simvol: "${cleaned.substring(parser.pos)}"');
  }
  if (value.isNaN || value.isInfinite) {
    throw MathEvalException('Nəticə sonlu deyil (sıfıra bölmə və ya həddən artıq böyük ədəd)');
  }
  return value;
}

String formatMathResult(double value) {
  if (value == value.roundToDouble() && value.abs() < 1e15) {
    return value.toInt().toString();
  }
  final s = value.toStringAsPrecision(12);
  return double.parse(s).toString();
}

class _ExprParser {
  _ExprParser(this.src);
  final String src;
  int pos = 0;

  bool get atEnd => pos >= src.length;

  void skipSpaces() {
    while (pos < src.length && src[pos] == ' ') {
    pos++;
  }
  }

  bool _match(String token) {
    skipSpaces();
    if (src.startsWith(token, pos)) {
      pos += token.length;
      return true;
    }
    return false;
  }

  double parseExpression() {
    var left = _parseTerm();
    while (true) {
      if (_match('+')) {
        left += _parseTerm();
      } else if (_match('-')) {
        left -= _parseTerm();
      } else {
        return left;
      }
    }
  }

  double _parseTerm() {
    var left = _parsePower();
    while (true) {
      if (_match('*')) {
        left *= _parsePower();
      } else if (_match('/')) {
        final right = _parsePower();
        if (right == 0) throw MathEvalException('Sıfıra bölmək olmaz');
        left /= right;
      } else if (_match('%')) {
        final right = _parsePower();
        if (right == 0) throw MathEvalException('Sıfıra bölmək olmaz (mod)');
        left %= right;
      } else {
        return left;
      }
    }
  }

  double _parsePower() {
    final base = _parseUnary();
    if (_match('^')) {
      return math.pow(base, _parsePower()).toDouble();
    }
    return base;
  }

  double _parseUnary() {
    if (_match('-')) return -_parseUnary();
    if (_match('+')) return _parseUnary();
    return _parsePrimary();
  }

  double _parsePrimary() {
    skipSpaces();
    if (pos >= src.length) throw MathEvalException('İfade natamamdır');
    if (_match('(')) {
      final v = parseExpression();
      if (!_match(')')) throw MathEvalException('Bağlayan mötərəzə ")" çatışmır');
      return v;
    }
    final ch = src[pos];
    if ((ch.codeUnitAt(0) >= 48 && ch.codeUnitAt(0) <= 57) || ch == '.') {
      final start = pos;
      var dotSeen = false;
      while (pos < src.length) {
        final c = src[pos];
        if (c == '.') {
          if (dotSeen) break;
          dotSeen = true;
          pos++;
        } else if (c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57) {
          pos++;
        } else {
          break;
        }
      }
      return double.parse(src.substring(start, pos));
    }
    if (RegExp(r'[a-zA-Z]').hasMatch(ch)) {
      final start = pos;
      while (pos < src.length && RegExp(r'[a-zA-Z]').hasMatch(src[pos])) {
        pos++;
      }
      final ident = src.substring(start, pos).toLowerCase();
      if (ident == 'pi') return math.pi;
      if (ident == 'e') return math.e;
      final arg = _parsePrimary();
      switch (ident) {
        case 'sqrt':
          if (arg < 0) throw MathEvalException('Mənfi ədədin kvadrat kökü alınmaz');
          return math.sqrt(arg);
        case 'abs':
          return arg.abs();
        case 'round':
          return arg.roundToDouble();
        case 'floor':
          return arg.floorToDouble();
        case 'ceil':
          return arg.ceilToDouble();
        case 'sin':
          return math.sin(arg);
        case 'cos':
          return math.cos(arg);
        case 'tan':
          return math.tan(arg);
        case 'ln':
          if (arg <= 0) throw MathEvalException('ln yalnız müsbət ədəd üçündür');
          return math.log(arg);
        case 'log':
          if (arg <= 0) throw MathEvalException('log yalnız müsbət ədəd üçündür');
          return math.log(arg) / math.ln10;
        default:
          throw MathEvalException('Naməlum funksiya: $ident');
      }
    }
    throw MathEvalException('Gözlənilməyən simvol: "$ch"');
  }
}

/// Converts between common units. Returns null if unit pair is unknown/incompatible.
double? convertUnit(double value, String from, String to) {
  final f = _normUnit(from);
  final t = _normUnit(to);
  if (f.isEmpty || t.isEmpty) return null;

  // Temperature handled via Celsius base with special offsets.
  const temps = {'c', 'f', 'k'};
  if (temps.contains(f) && temps.contains(t)) {
    double celsius;
    switch (f) {
      case 'c':
        celsius = value;
      case 'f':
        celsius = (value - 32) * 5 / 9;
      default:
        celsius = value - 273.15;
    }
    switch (t) {
      case 'c':
        return celsius;
      case 'f':
        return celsius * 9 / 5 + 32;
      default:
        return celsius + 273.15;
    }
  }

  final groupL = _unitGroup(f);
  final groupR = _unitGroup(t);
  if (groupL == null || groupL != groupR) return null;
  final factorF = _factorInGroup(f, groupL);
  final factorT = _factorInGroup(t, groupL);
  if (factorF == null || factorT == null) return null;
  return value * factorF / factorT;
}

String _normUnit(String u) => u
    .trim()
    .toLowerCase()
    .replaceAll('°', '')
    .replaceAll(' ', '')
    .replaceAll('celsius', 'c')
    .replaceAll('fahrenheit', 'f')
    .replaceAll('kelvin', 'k')
    .replaceAll('km/saat', 'kmh')
    .replaceAll('km/s', 'kmh');

String? _unitGroup(String u) {
  if (u == 'm' || const {'mm', 'sm', 'cm', 'metr', 'km', 'inch', 'dum', 'ft', 'foot', 'yard', 'mile', 'mil'}.contains(u)) return 'len';
  if (const {'mg', 'g', 'qr', 'qram', 'kg', 'kilo', 't', 'ton', 'lb', 'funt', 'oz'}.contains(u)) return 'mass';
  if (const {'b', 'byte', 'bayt', 'kb', 'kib', 'mb', 'mib', 'gb', 'gib', 'tb'}.contains(u)) return 'data';
  if (const {'ms', 'kmh', 'kph', 'mph', 'knot'}.contains(u)) return 'speed';
  return null;
}

double? _factorInGroup(String u, String group) {
  const len = <String, double>{'mm': 0.001, 'sm': 0.01, 'cm': 0.01, 'm': 1.0, 'metr': 1.0, 'km': 1000.0, 'inch': 0.0254, 'dum': 0.0254, 'ft': 0.3048, 'foot': 0.3048, 'yard': 0.9144, 'mile': 1609.344, 'mil': 1609.344};
  const mass = <String, double>{'mg': 0.001, 'g': 1.0, 'qr': 1.0, 'qram': 1.0, 'kg': 1000.0, 'kilo': 1000.0, 't': 1000000.0, 'ton': 1000000.0, 'lb': 453.59237, 'funt': 453.59237, 'oz': 28.349523125};
  const data = <String, double>{'b': 1.0, 'byte': 1.0, 'bayt': 1.0, 'kb': 1024.0, 'kib': 1024.0, 'mb': 1048576.0, 'mib': 1048576.0, 'gb': 1073741824.0, 'gib': 1073741824.0, 'tb': 1099511627776.0};
  const speed = <String, double>{'ms': 1.0, 'kmh': 1 / 3.6, 'kph': 1 / 3.6, 'mph': 0.44704, 'knot': 0.514444};
  switch (group) {
    case 'len':
      return len[u];
    case 'mass':
      return mass[u];
    case 'data':
      return data[u];
    case 'speed':
      return speed[u];
  }
  return null;
}

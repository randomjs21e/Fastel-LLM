import 'package:flutter_test/flutter_test.dart';
import 'package:fastel_llm/core/util/format.dart';

void main() {
  test('formatBytes uses binary units', () {
    expect(formatBytes(0), '0 B');
    expect(formatBytes(1024), '1 KB');
    expect(formatBytes(1024 * 1024), '1.0 MB');
    expect(formatBytes(1536 * 1024 * 1024), '1.5 GB');
  });

  test('formatContext renders kilotokens', () {
    expect(formatContext(0), 'auto');
    expect(formatContext(2048), '2k');
    expect(formatContext(131072), '128k');
  });

  test('formatParams keeps one decimal below 10B', () {
    expect(formatParams(0), '—');
    expect(formatParams(4000000000), '4.0B');
    expect(formatParams(20000000000), '20B');
  });
}

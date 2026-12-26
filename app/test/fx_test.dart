import 'package:flutter_test/flutter_test.dart';
import 'package:adda/ui/backdrop.dart';

void main() {
  test('Auto quality is one step below what the phone could run', () {
    const gb = 1024 * 1024;
    expect(Fx.autoFor(8, (7.4 * gb).round()), 'mid'); // 8 GB phone
    expect(Fx.autoFor(8, (5.6 * gb).round()), 'low'); // 6 GB phone
    expect(Fx.autoFor(4, 8 * gb), 'low');
    expect(Fx.autoFor(8, null), 'low');
    expect(Fx.autoFor(6, null, ios: true), 'mid');
  });
}

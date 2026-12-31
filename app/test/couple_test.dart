import 'package:adda/ui/couple.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the partner is read from what cp_info really sends', () {
    expect(cpPartner({'has': true, 'partner': 'b9c1-uuid', 'level': 1, 'days': 3, 'levels': [0]}), 'b9c1-uuid');
    expect(cpPartner({'has': false, 'levels': [0]}), isNull);
    expect(cpPartner(null), isNull);
  });
}

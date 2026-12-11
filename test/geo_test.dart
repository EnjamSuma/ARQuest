import 'package:arquest/utils/geo.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('same point is zero meters', () {
    expect(haversineMeters(33.749, -84.388, 33.749, -84.388), 0);
  });
  test('one degree of latitude is about 111 km', () {
    expect(haversineMeters(0, 0, 1, 0), closeTo(111195, 200));
  });
}

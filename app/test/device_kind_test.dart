import 'package:flutter_test/flutter_test.dart';
import 'package:kairo/net/device_kind.dart';

void main() {
  test('clasifica portátil y sobremesa', () {
    expect(Hardware.classify([10], true), DeviceKind.laptop);
    expect(Hardware.classify([31], false), DeviceKind.laptop);
    expect(Hardware.classify([3], false), DeviceKind.desktop);
    expect(Hardware.classify([3], true), DeviceKind.laptop);
    expect(Hardware.classify([2], null), DeviceKind.unknown);
    expect(Hardware.classify([], false), DeviceKind.desktop);
  });
  test('detecta este equipo', () async {
    await Hardware.detect();
    print('${Hardware.kind} ${Hardware.detail}');
    expect(Hardware.kind, isNot(DeviceKind.unknown));
  });
}

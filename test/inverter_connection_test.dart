import 'package:flutter_test/flutter_test.dart';
import 'package:rct_monitor/inverter_connection.dart';

void main() {
  test('Huawei transport accepts only valid port and unit ID ranges', () {
    for (final (port, unitId, valid) in const [
      (1, 0, true),
      (65535, 247, true),
      (0, 1, false),
      (65536, 1, false),
      (502, -1, false),
      (502, 248, false),
    ]) {
      expect(
        InverterConnection.huawei(port: port, unitId: unitId).isValid,
        valid,
        reason: 'Port $port, unit $unitId',
      );
    }
  });

  test('RCT requires both of its fixed transport defaults', () {
    expect(const InverterConnection().isValid, isTrue);
    expect(const InverterConnection(port: 502).isValid, isFalse);
    expect(const InverterConnection(unitId: 2).isValid, isFalse);
  });
}

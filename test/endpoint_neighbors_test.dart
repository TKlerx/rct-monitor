import 'package:flutter_test/flutter_test.dart';
import 'package:rct_monitor/endpoint_neighbors.dart';

void main() {
  test('Windows ARP entries normalize MACs and reject ambiguous IPs', () {
    final neighbors = parseEndpointNeighbors([
      'Interface: 192.168.10.2 --- 0x1',
      '  192.168.10.3     02-11-22-33-44-55     dynamic',
      '  192.168.10.3     02-11-22-33-44-55     dynamic',
      '  192.168.10.4     02-AA-BB-CC-DD-EE     dynamic',
      '  192.168.10.4     02-AA-BB-CC-DD-FF     dynamic',
      '  192.168.10.255   ff-ff-ff-ff-ff-ff     static',
    ]);

    expect(endpointMacAt(neighbors, '192.168.10.3'), '02:11:22:33:44:55');
    expect(endpointMacAt(neighbors, '192.168.10.4'), isNull);
    expect(endpointMacAt(neighbors, '192.168.10.255'), isNull);
  });

  test('Linux ARP entries require a complete IPv4 neighbor mapping', () {
    final neighbors = parseEndpointNeighbors([
      'IP address HW type Flags HW address Mask Device',
      '192.168.10.3 0x1 0x2 02:AA:BB:CC:DD:EE * eth0',
      '192.168.10.4 0x1 0x0 02:11:22:33:44:55 * eth0',
      '192.168.10.5 0x1 0x2 00:00:00:00:00:00 * eth0',
    ], linux: true);

    expect(neighbors, {(address: '192.168.10.3', mac: '02:aa:bb:cc:dd:ee')});
  });
}

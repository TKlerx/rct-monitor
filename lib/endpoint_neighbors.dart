import 'dart:io';

typedef EndpointNeighbor = ({String address, String mac});
typedef EndpointNeighborReader = Future<Set<EndpointNeighbor>> Function();

final _macPattern = RegExp(r'^(?:[0-9a-f]{2}:){5}[0-9a-f]{2}$');

String? normalizeEndpointMac(Object? value) {
  if (value is! String) return null;
  final mac = value.toLowerCase().replaceAll('-', ':');
  if (!_macPattern.hasMatch(mac) || mac == '00:00:00:00:00:00') return null;
  final firstByte = int.parse(mac.substring(0, 2), radix: 16);
  return firstByte.isEven ? mac : null;
}

Future<Set<EndpointNeighbor>> readEndpointNeighbors() async {
  try {
    if (Platform.isLinux) {
      return parseEndpointNeighbors(
        await File('/proc/net/arp').readAsLines(),
        linux: true,
      );
    }
    if (Platform.isWindows) {
      final root = Platform.environment['SystemRoot'];
      if (root == null) return {};
      final result = await Process.run('$root\\System32\\arp.exe', [
        '-a',
      ]).timeout(const Duration(seconds: 2));
      if (result.exitCode == 0) {
        return parseEndpointNeighbors((result.stdout as String).split('\n'));
      }
    }
  } on Exception {
    // Missing commands and inaccessible tables leave normal recovery available.
  }
  return {};
}

Set<EndpointNeighbor> parseEndpointNeighbors(
  Iterable<String> lines, {
  bool linux = false,
}) {
  final neighbors = <EndpointNeighbor>{};
  for (final line in lines) {
    final fields = line.trim().split(RegExp(r'\s+'));
    if (linux) {
      if (fields.length < 6 || ((int.tryParse(fields[2]) ?? 0) & 2) == 0) {
        continue;
      }
    } else if (fields.length < 3) {
      continue;
    }
    final address = InternetAddress.tryParse(fields.first);
    final mac = normalizeEndpointMac(fields[linux ? 3 : 1]);
    if (address?.type == InternetAddressType.IPv4 && mac != null) {
      neighbors.add((address: address!.address, mac: mac));
    }
  }
  return neighbors;
}

String? endpointMacAt(Set<EndpointNeighbor> neighbors, String address) =>
    neighbors.where((entry) => entry.address == address).singleOrNull?.mac;

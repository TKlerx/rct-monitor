import 'dart:io';

import '../test/support/emma_gateway.dart';

Future<void> main(List<String> arguments) async {
  final address = InternetAddress(arguments.first);
  final interfaces = await NetworkInterface.list(
    type: InternetAddressType.IPv4,
  );
  if (!interfaces.any((interface) => interface.addresses.contains(address))) {
    throw ArgumentError(
      'The fixture must bind to an IPv4 address on this host',
    );
  }
  final server = await startTestEmmaGateway(bindAddress: address);
  if (arguments.length == 2) {
    await File(arguments.last).writeAsString('${server.port}');
  } else {
    stdout.writeln(server.port);
  }
}

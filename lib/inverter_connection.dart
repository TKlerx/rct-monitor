import 'endpoint_neighbors.dart';

enum InverterManufacturer { rct, huawei }

enum HuaweiConnectionMode { automatic, direct, emma }

/// Per-device transport settings. Existing RCT profiles keep their defaults.
class InverterConnection {
  const InverterConnection({
    this.manufacturer = InverterManufacturer.rct,
    this.port = 8899,
    this.unitId = 1,
    this.huaweiMode = HuaweiConnectionMode.automatic,
    this.endpointMac,
  });

  const InverterConnection.huawei({
    this.port = 502,
    this.unitId = 1,
    this.huaweiMode = HuaweiConnectionMode.automatic,
    this.endpointMac,
  }) : manufacturer = InverterManufacturer.huawei;

  final InverterManufacturer manufacturer;
  final int port;
  final int unitId;
  final HuaweiConnectionMode huaweiMode;
  final String? endpointMac;

  bool get isHuawei => manufacturer == InverterManufacturer.huawei;
  bool get isValid =>
      port >= 1 &&
      port <= 65535 &&
      unitId >= 0 &&
      unitId <= 247 &&
      (isHuawei || (port == 8899 && unitId == 1));
  String get label => !isHuawei
      ? 'RCT Power'
      : huaweiMode == HuaweiConnectionMode.emma
      ? 'Huawei EMMA'
      : 'Huawei SUN2000';

  Map<String, Object> toJson() => {
    'manufacturer': manufacturer.name,
    'port': port,
    'unitId': unitId,
    if (isHuawei) 'huaweiMode': huaweiMode.name,
    'endpointMac': ?endpointMac,
  };

  InverterConnection withEndpointMac(String? mac) => InverterConnection(
    manufacturer: manufacturer,
    port: port,
    unitId: unitId,
    huaweiMode: huaweiMode,
    endpointMac: mac,
  );

  factory InverterConnection.fromJson(Map data) {
    final name = data['manufacturer'] ?? 'rct';
    final manufacturer = InverterManufacturer.values
        .where((value) => value.name == name)
        .firstOrNull;
    if (manufacturer == null) {
      throw const FormatException('Unknown inverter manufacturer');
    }
    final port =
        data['port'] ?? (manufacturer == InverterManufacturer.rct ? 8899 : 502);
    final modeName = data['huaweiMode'] ?? 'automatic';
    final mode = HuaweiConnectionMode.values
        .where((value) => value.name == modeName)
        .firstOrNull;
    final unit = data['unitId'] ?? (mode == HuaweiConnectionMode.emma ? 0 : 1);
    if (port is! int || unit is! int || mode == null) {
      throw const FormatException('Invalid inverter connection');
    }
    final result = InverterConnection(
      manufacturer: manufacturer,
      port: port,
      unitId: unit,
      huaweiMode: mode,
      endpointMac: normalizeEndpointMac(data['endpointMac']),
    );
    if (!result.isValid) {
      throw const FormatException('Invalid inverter connection');
    }
    return result;
  }
}

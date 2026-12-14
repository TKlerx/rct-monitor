typedef HomeWifi = ({String name, String accessPoint});

HomeWifi? parseHomeWifi(Object? name, Object? accessPoint) {
  if (name is! String || accessPoint is! String) return null;
  final bssid = accessPoint.toLowerCase();
  if (name.trim().isEmpty ||
      name.toLowerCase() == '<unknown ssid>' ||
      !RegExp(r'^(?:[0-9a-f]{2}:){5}[0-9a-f]{2}$').hasMatch(bssid) ||
      bssid == '02:00:00:00:00:00' ||
      bssid == '00:00:00:00:00:00' ||
      bssid == 'ff:ff:ff:ff:ff:ff') {
    return null;
  }
  return (name: name, accessPoint: bssid);
}

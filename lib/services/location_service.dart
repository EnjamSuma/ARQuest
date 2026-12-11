import 'package:geolocator/geolocator.dart';

enum LocStatus { ok, denied, deniedForever, serviceOff }

class LocationService {
  Future<LocStatus> ensure() async {
    if (!await Geolocator.isLocationServiceEnabled()) return LocStatus.serviceOff;
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    if (p == LocationPermission.denied) return LocStatus.denied;
    if (p == LocationPermission.deniedForever) return LocStatus.deniedForever;
    return LocStatus.ok;
  }

  Future<Position> current() => Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.best));

  Stream<Position> stream() => Geolocator.getPositionStream(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.best, distanceFilter: 3));
}

String locMessage(LocStatus s) => switch (s) {
      LocStatus.ok => '',
      LocStatus.denied => 'Location permission denied. Enable it to play.',
      LocStatus.deniedForever => 'Location permission is blocked. Enable it in system settings.',
      LocStatus.serviceOff => 'Location services are turned off.',
    };

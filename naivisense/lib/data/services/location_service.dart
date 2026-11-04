import 'dart:async';
import 'package:geolocator/geolocator.dart';
import 'error_handler_service.dart';

class LocationService {
  LocationService._();

  static Future<Position?> getCurrentLocation({
    bool requiredForAction = false,
  }) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw const AppException(
          'Turn on location services, then retry check-in.',
          code: 'LOCATION_SERVICE_OFF',
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw AppException(
          permission == LocationPermission.deniedForever
              ? 'Allow location in your device or browser settings, then retry.'
              : 'Location permission is needed for an at-centre check-in.',
          code: permission == LocationPermission.deniedForever
              ? 'LOCATION_PERMISSION_BLOCKED'
              : 'LOCATION_PERMISSION_DENIED',
        );
      }

      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
    } on AppException {
      if (requiredForAction) rethrow;
      return null;
    } on TimeoutException {
      if (requiredForAction) {
        throw const AppException(
          'Location took too long. Move to a clearer area and retry.',
          code: 'LOCATION_TIMEOUT',
        );
      }
      return null;
    } catch (_) {
      if (requiredForAction) {
        throw const AppException(
          'Location is unavailable. Check your device settings and retry.',
          code: 'LOCATION_UNAVAILABLE',
        );
      }
      return null;
    }
  }
}

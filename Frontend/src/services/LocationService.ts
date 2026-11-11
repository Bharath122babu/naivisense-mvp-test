import * as Location from 'expo-location';

export interface GeoCoordinates {
  latitude: number;
  longitude: number;
  accuracy?: number | null;
}

export interface GeofenceResult {
  inGeofence: boolean;
  distanceMeters: number;
  thresholdMeters: number;
}

/**
 * Calculates the Haversine distance in meters between two geographic coordinates.
 */
export function calculateHaversineDistanceMeters(
  lat1: number,
  lon1: number,
  lat2: number,
  lon2: number
): number {
  const R = 6371e3; // Earth radius in metres
  const phi1 = (lat1 * Math.PI) / 180;
  const phi2 = (lat2 * Math.PI) / 180;
  const deltaPhi = ((lat2 - lat1) * Math.PI) / 180;
  const deltaLambda = ((lon2 - lon1) * Math.PI) / 180;

  const a =
    Math.sin(deltaPhi / 2) * Math.sin(deltaPhi / 2) +
    Math.cos(phi1) * Math.cos(phi2) * Math.sin(deltaLambda / 2) * Math.sin(deltaLambda / 2);
  const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));

  return Math.round(R * c);
}

class LocationService {
  /**
   * Request foreground location permission and retrieve current device coordinates.
   */
  async getCurrentPosition(): Promise<GeoCoordinates> {
    const { status } = await Location.requestForegroundPermissionsAsync();
    if (status !== 'granted') {
      throw new Error('Location permission is required to verify session check-in within the centre.');
    }

    const loc = await Location.getCurrentPositionAsync({
      accuracy: Location.Accuracy.High,
    });

    return {
      latitude: loc.coords.latitude,
      longitude: loc.coords.longitude,
      accuracy: loc.coords.accuracy,
    };
  }

  /**
   * Validates whether the user's current GPS position falls within the centre geofence.
   */
  verifyGeofence(
    userCoords: GeoCoordinates,
    centreCoords: { latitude: number; longitude: number },
    geofenceRadiusMeters: number = 500
  ): GeofenceResult {
    const distanceMeters = calculateHaversineDistanceMeters(
      userCoords.latitude,
      userCoords.longitude,
      centreCoords.latitude,
      centreCoords.longitude
    );

    return {
      inGeofence: distanceMeters <= geofenceRadiusMeters,
      distanceMeters,
      thresholdMeters: geofenceRadiusMeters,
    };
  }
}

export const locationService = new LocationService();

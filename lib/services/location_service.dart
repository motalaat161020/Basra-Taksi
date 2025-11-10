import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart'; // ✅ للـ kDebugMode
import 'package:get/get.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:latlong2/latlong.dart';
import 'package:http/http.dart' as http;

import '../main.dart';

/// ✅ دالة logging محسّنة
void _logDebug(String message) {
  if (kDebugMode) {
    logger.i(message);
  }
}

void _logWarning(String message) {
  if (kDebugMode) {
    logger.w(message);
  }
}

class LocationService extends GetxService {
  static LocationService get to => Get.find();

  static const LatLng defaultLocation = LatLng(30.5090422, 47.7875914);

  final Rx<LatLng?> currentLocation = Rx<LatLng?>(null);
  final RxString currentAddress = RxString('');

StreamSubscription<LatLng>? _locationSubscription;
  final RxBool isTrackingLocation = false.obs;

  final RxBool hasLocationPermission = false.obs;
  
  double? lastRouteDistanceKm;
  int? lastRouteDurationSeconds;
  DateTime? lastRouteCalculatedAt;

  /// ✅ Stream محسّن مع distinct() لتجنب التحديثات المتكررة
  Stream<LatLng> get locationStream {
    return Geolocator.getPositionStream(
      locationSettings: AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 3, // تحديث كل 3 متر
        intervalDuration: const Duration(seconds: 5),
        forceLocationManager: true,
      ),
    )
    .map((position) => LatLng(position.latitude, position.longitude))
    .distinct((prev, next) {
      // ✅ تجاهل التحديثات إذا كانت المسافة < 2 متر
      final distance = Geolocator.distanceBetween(
        prev.latitude,
        prev.longitude,
        next.latitude,
        next.longitude,
      );
      return distance < 2.0;
    });
  }

  Future<Map<String, dynamic>?> getAccurateRouteData({
    required LatLng pickup,
    required LatLng destination,
    List<LatLng>? additionalStops,
  }) async {
    try {
      final points = [
        '${pickup.longitude},${pickup.latitude}',
        if (additionalStops != null)
          ...additionalStops.map((w) => '${w.longitude},${w.latitude}'),
        '${destination.longitude},${destination.latitude}',
      ].join(';');

      final url = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/$points'
        '?overview=false&geometries=geojson&steps=false',
      );

      final response = await http.get(url).timeout(const Duration(seconds: 10));
      
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['routes'] != null && data['routes'].isNotEmpty) {
          final route = data['routes'][0];
          final double distanceMeters = (route['distance'] ?? 0).toDouble();
          final double durationSeconds = (route['duration'] ?? 0).toDouble();
          return {
            'distance_m': distanceMeters,
            'duration_s': durationSeconds,
          };
        }
      }
      return null;
    } catch (e) {
      _logWarning('خطأ في الحصول على المسار الدقيق من OSRM: $e');
      return null;
    }
  }

  Future<double> calculateTotalDistanceWithStops({
    required LatLng pickup,
    required LatLng destination,
    List<LatLng>? additionalStops,
  }) async {
    try {
      final routeData = await getAccurateRouteData(
        pickup: pickup,
        destination: destination,
        additionalStops: additionalStops,
      );

      if (routeData != null && routeData.containsKey('distance_m')) {
        final double distanceKm = (routeData['distance_m'] as double) / 1000.0;
        lastRouteDistanceKm = distanceKm;
        lastRouteDurationSeconds = (routeData['duration_s'] as num).toInt();
        lastRouteCalculatedAt = DateTime.now();
        return distanceKm;
      }
    } catch (e) {
      _logWarning('OSRM failed for multi-stop distance: $e');
    }

    // fallback
    if (additionalStops == null || additionalStops.isEmpty) {
      return calculateDistance(pickup, destination);
    }

    double totalDistance = 0.0;
    LatLng currentPoint = pickup;
    for (final stop in additionalStops) {
      totalDistance += calculateDistance(currentPoint, stop);
      currentPoint = stop;
    }

    totalDistance += calculateDistance(currentPoint, destination);
    return totalDistance;
  }

  Future<LocationService> init() async {
    await _requestLocationPermission();
    if (hasLocationPermission.value) {
      await getCurrentLocation();
    }
    return this;
  }

  Future<List<LatLng>> getRouteWithMultipleWaypoints(
    LatLng from,
    List<LatLng> waypoints,
    LatLng to,
  ) async {
    try {
      final allPoints = [
        '${from.longitude},${from.latitude}',
        ...waypoints.map((w) => '${w.longitude},${w.latitude}'),
        '${to.longitude},${to.latitude}',
      ].join(';');

      final url = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/$allPoints'
        '?overview=full&geometries=geojson&steps=false',
      );

      final response = await http.get(url).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['routes'] != null && data['routes'].isNotEmpty) {
          final route = data['routes'][0];
          final coordinates = route['geometry']['coordinates'] as List;

          return coordinates
              .map((coord) => LatLng(coord[1].toDouble(), coord[0].toDouble()))
              .toList();
        }
      }

      return [from, ...waypoints, to];
    } catch (e) {
      _logWarning('خطأ في الحصول على المسار مع عدة نقاط وسطى: $e');
      return [from, ...waypoints, to];
    }
  }

  Future<bool> _requestLocationPermission() async {
    try {
      LocationPermission permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.deniedForever) {
        Get.snackbar(
          'إذن الموقع مطلوب',
          'يرجى تفعيل إذن الموقع من الإعدادات',
          snackPosition: SnackPosition.BOTTOM,
        );
        return false;
      }

      hasLocationPermission.value =
          permission == LocationPermission.whileInUse ||
              permission == LocationPermission.always;

      return hasLocationPermission.value;
    } catch (e) {
      _logWarning('خطأ في طلب إذن الموقع: $e');
      return false;
    }
  }

  Future<LatLng?> getCurrentLocation() async {
    try {
      if (!hasLocationPermission.value) {
        await _requestLocationPermission();
      }

      if (!hasLocationPermission.value) {
        currentLocation.value = defaultLocation;
        return defaultLocation;
      }

      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 30),
      );

      LatLng location = LatLng(position.latitude, position.longitude);
      currentLocation.value = location;

      await _updateAddressFromLocation(location);

      return location;
    } catch (e) {
      final lastKnownPosition = await Geolocator.getLastKnownPosition();
      if (lastKnownPosition != null) {
        return LatLng(lastKnownPosition.latitude, lastKnownPosition.longitude);
      }

      _logWarning('خطأ في الحصول على الموقع: $e');

      currentLocation.value = defaultLocation;
      currentAddress.value = 'ساحة سعد، البصرة، العراق';

      return defaultLocation;
    }
  }

  /// ✅ startLocationTracking محسّن مع distinct()
  void startLocationTracking({
    Function(LatLng)? onLocationUpdate,
    int intervalSeconds = 5,
    int distanceMeters = 3,
  }) {
    if (isTrackingLocation.value) return;

    isTrackingLocation.value = true;

    _locationSubscription = locationStream.listen((LatLng location) {
      currentLocation.value = location;

      if (onLocationUpdate != null) {
        onLocationUpdate(location);
      }
    });
  }

  void stopLocationTracking() {
    _locationSubscription?.cancel();
    isTrackingLocation.value = false;
  }

  Future<List<LocationSearchResult>> searchLocation(String query) async {
    try {
      if (query.trim().isEmpty) return [];

      List<LocationSearchResult> results = [];

      results.addAll(await _searchWithNominatim(query));

      if (results.isEmpty) {
        results.addAll(await _searchWithGeocoding(query));
      }

      results.sort((a, b) {
        double distA = calculateDistance(defaultLocation, a.latLng);
        double distB = calculateDistance(defaultLocation, b.latLng);
        return distA.compareTo(distB);
      });

      if (results.length > 10) {
        results = results.sublist(0, 10);
      }

      return results;
    } catch (e) {
      _logWarning('خطأ في البحث: $e');
      return [];
    }
  }

  Future<List<LocationSearchResult>> _searchWithNominatim(String query) async {
    try {
      String searchQuery = query;

      if (!query.toLowerCase().contains('البصرة') &&
          !query.toLowerCase().contains('basra')) {
        searchQuery = '$query البصرة';
      }

      if (!query.toLowerCase().contains('العراق') &&
          !query.toLowerCase().contains('iraq')) {
        searchQuery = '$searchQuery العراق';
      }

      final url = Uri.parse('https://nominatim.openstreetmap.org/search?'
          'q=${Uri.encodeComponent(searchQuery)}&'
          'format=json&'
          'addressdetails=1&'
          'limit=10&'
          'countrycodes=iq&'
          'viewbox=47.5,30.0,48.5,31.0&'
          'bounded=0&'
          'accept-language=ar');

      final response = await http.get(
        url,
        headers: {
          'User-Agent': 'TaksiElbasra/1.0',
        },
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final List data = json.decode(response.body);

        List<LocationSearchResult> results = [];

        for (var item in data) {
          try {
            final lat = double.parse(item['lat'].toString());
            final lon = double.parse(item['lon'].toString());

            final address = item['address'] ?? {};
            String displayName = item['display_name'] ?? '';

            List<String> addressParts = [];

            if (address['road'] != null) addressParts.add(address['road']);
            if (address['suburb'] != null) addressParts.add(address['suburb']);
            if (address['city'] != null) addressParts.add(address['city']);
            if (address['state'] != null) addressParts.add(address['state']);

            String formattedAddress =
                addressParts.isNotEmpty ? addressParts.join('، ') : displayName;

            results.add(LocationSearchResult(
              latLng: LatLng(lat, lon),
              address: formattedAddress,
              name: address['name'] ?? address['road'] ?? query,
              locality: address['city'] ?? address['suburb'] ?? 'البصرة',
              country: 'العراق',
            ));
          } catch (e) {
            _logWarning('خطأ في معالجة نتيجة: $e');
          }
        }

        return results;
      }

      return [];
    } catch (e) {
      _logWarning('خطأ في البحث باستخدام Nominatim: $e');
      return [];
    }
  }

  Future<List<LocationSearchResult>> _searchWithGeocoding(String query) async {
    try {
      await setLocaleIdentifier('ar_IQ');

      String searchQuery = query;
      if (!query.toLowerCase().contains('البصرة')) {
        searchQuery = '$query، البصرة، العراق';
      }

      List<Location> locations = await locationFromAddress(
        searchQuery,
      ).timeout(const Duration(seconds: 10));

      List<LocationSearchResult> results = [];

      for (Location location in locations.take(5)) {
        try {
          await setLocaleIdentifier('ar_IQ');
          List<Placemark> placemarks = await placemarkFromCoordinates(
            location.latitude,
            location.longitude,
          );

          if (placemarks.isNotEmpty) {
            Placemark placemark = placemarks.first;
            String address = _formatAddress(placemark);

            results.add(LocationSearchResult(
              latLng: LatLng(location.latitude, location.longitude),
              address: address,
              name: placemark.name ?? query,
              locality: placemark.locality ?? 'البصرة',
              country: placemark.country ?? 'العراق',
            ));
          }
        } catch (e) {
          _logWarning('خطأ في تحويل الإحداثيات: $e');
        }
      }

      return results;
    } catch (e) {
      _logWarning('خطأ في البحث بـ Geocoding: $e');
      return [];
    }
  }

  Future<String> getAddressFromLocation(LatLng location) async {
    try {
      await setLocaleIdentifier('ar_IQ');

      List<Placemark> placemarks = await placemarkFromCoordinates(
        location.latitude,
        location.longitude,
      ).timeout(const Duration(seconds: 10));

      if (placemarks.isNotEmpty) {
        return _formatAddress(placemarks.first);
      }

      return 'موقع في البصرة، العراق';
    } on TimeoutException {
      _logWarning('انتهت مهلة الحصول على العنوان');
      return 'موقع في البصرة، العراق';
    } catch (e) {
      _logWarning('خطأ في الحصول على العنوان: $e');
      return 'موقع في البصرة، العراق';
    }
  }

  Future<void> _updateAddressFromLocation(LatLng location) async {
    String address = await getAddressFromLocation(location);
    currentAddress.value = address;
  }

  String _formatAddress(Placemark placemark) {
    List<String> addressParts = [];

    if (placemark.name != null && placemark.name!.isNotEmpty) {
      addressParts.add(placemark.name!);
    }

    if (placemark.street != null && placemark.street!.isNotEmpty) {
      addressParts.add(placemark.street!);
    }

    if (placemark.locality != null && placemark.locality!.isNotEmpty) {
      addressParts.add(placemark.locality!);
    }

    if (placemark.administrativeArea != null &&
        placemark.administrativeArea!.isNotEmpty) {
      addressParts.add(placemark.administrativeArea!);
    }

    return addressParts.isNotEmpty ? addressParts.join('، ') : 'البصرة، العراق';
  }

  double calculateDistance(LatLng from, LatLng to) {
    final distanceInMeters = Geolocator.distanceBetween(
      from.latitude,
      from.longitude,
      to.latitude,
      to.longitude,
    );
    return distanceInMeters / 1000.0;
  }

  int estimateDuration(double distanceKm, {bool withStops = false}) {
    double averageSpeedKmPerHour = 30.0;

    if (distanceKm < 1.0) {
      averageSpeedKmPerHour = 20.0;
    } else if (distanceKm < 5.0) {
      averageSpeedKmPerHour = 30.0;
    } else {
      averageSpeedKmPerHour = 35.0;
    }

    double timeInHours = distanceKm / averageSpeedKmPerHour;
    int timeInMinutes = (timeInHours * 60).round();

    if (withStops) {
      timeInMinutes += 1;
    }

    return timeInMinutes > 0 ? timeInMinutes : 1;
  }

  Future<List<LatLng>> getRoute(LatLng from, LatLng to) async {
    try {
      final url = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/'
        '${from.longitude},${from.latitude};${to.longitude},${to.latitude}'
        '?overview=full&geometries=geojson',
      );

      final response = await http.get(url).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);

        if (data['routes'] != null && data['routes'].isNotEmpty) {
          final route = data['routes'][0];
          final coordinates = route['geometry']['coordinates'] as List;

          return coordinates.map((coord) {
            return LatLng(coord[1].toDouble(), coord[0].toDouble());
          }).toList();
        }
      }

      return [from, to];
    } catch (e) {
      _logWarning('خطأ في الحصول على المسار: $e');
      return [from, to];
    }
  }

  double calculateFare(
    double distanceKm, {
    bool isPlusTrip = false,
    int additionalStops = 0,
    bool isRoundTrip = false,
    int waitingTime = 0,
  }) {
    double baseFare = distanceKm * 2000;

    if (isPlusTrip) {
      baseFare *= 1.3;
    }

    baseFare += (additionalStops * 1000);

    if (isRoundTrip) {
      baseFare *= 2;
    }

    baseFare += (waitingTime * 1000);

    if (baseFare < 2000) baseFare = 2000;

    return baseFare;
  }

  Future<bool> isLocationServiceEnabled() async {
    return await Geolocator.isLocationServiceEnabled();
  }

  Future<void> openLocationSettings() async {
    await Geolocator.openLocationSettings();
  }

  @override
  void onClose() {
    stopLocationTracking();
    super.onClose();
  }
}

class LocationSearchResult {
  final LatLng latLng;
  final String address;
  final String name;
  final String locality;
  final String country;

  LocationSearchResult({
    required this.latLng,
    required this.address,
    required this.name,
    required this.locality,
    required this.country,
  });

  @override
  String toString() => address;
}

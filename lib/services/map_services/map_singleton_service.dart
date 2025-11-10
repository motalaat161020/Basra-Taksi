import 'package:basra_taksi/main.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_tile_caching/flutter_map_tile_caching.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';

const String apiKey = 'ZhHIu4uERobVUW4hGLuG'; // مفتاحك من MapTiler

/// 🚀 Map Service - محسّن للسرعة والاعتمادية
class MapService extends GetxService {
  static MapService get to => Get.find();

  late final FMTCStore _cacheStore;
  bool _isInitialized = false;

  // 🌍 المناطق المسموحة
  static const LatLng _basraCenter = LatLng(30.5085, 47.7835);
  static const LatLng _damanhurCenter =
      LatLng(31.025684, 30.606015); // لقانة - البحيرة
  static const double _allowedRadius = 90.0; // كيلومتر

  /// ✅ التهيئة الأساسيةء
  @override
  Future<void> onInit() async {
    super.onInit();
    await _initCache();
  }

  /// 🛡️ التحقق من الموقع الجغرافي
  static bool isLocationAllowed(LatLng location) {
    final distanceToBasra = Geolocator.distanceBetween(
          _basraCenter.latitude,
          _basraCenter.longitude,
          location.latitude,
          location.longitude,
        ) /
        1000; // تحويل لكيلومتر

    final distanceToDamanhur = Geolocator.distanceBetween(
          _damanhurCenter.latitude,
          _damanhurCenter.longitude,
          location.latitude,
          location.longitude,
        ) /
        1000;

    // ✅ تصحيح: استخدام _allowedRadius للمنطقتين
    return distanceToBasra <= _allowedRadius ||
        distanceToDamanhur <= _allowedRadius;
  }

  /// 📍 التحقق من موقع المستخدم الحالي
  static Future<bool> checkCurrentLocation() async {
    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      final userLocation = LatLng(position.latitude, position.longitude);
      return isLocationAllowed(userLocation);
    } catch (e) {
      logger.w('❌ خطأ في الحصول على الموقع: $e');
      return false;
    }
  }

  Future<void> _initCache() async {
    if (_isInitialized) return;

    try {
      await FMTCObjectBoxBackend().initialise();

      _cacheStore = const FMTCStore('mapCache');
      await _cacheStore.manage.create();

      _isInitialized = true;
      logger.w('✅ FMTC Cache initialized successfully');
    } catch (e) {
      logger.w('❌ Cache initialization error: $e');
      _isInitialized = false;
    }
  }

  // Future<void> _initCache() async {
  //   if (_isInitialized) return;
  //   try {
  //     await FMTCObjectBoxBackend().initialise();

  //     _cacheStore = FMTCStore('mapCache');
  //     // if (!await _cacheStore.manage.()) {
  //       await _cacheStore.manage.create();
  //     // }

  //     _isInitialized = true;
  //     logger.w('✅ FMTC Cache initialized successfully');
  //   } catch (e) {
  //     logger.w('❌ Cache initialization error: $e');
  //     _isInitialized = false;
  //   }
  // }

  /// 🌍 تحديد مصدر الخريطة النشط (MapTiler أو OSM)
  final RxString _currentSource = 'maptiler'.obs;

  void _switchToOSM() {
    _currentSource.value = 'osm';
    logger.w('⚠️ تم التحويل إلى OSM مؤقتًا بسبب خطأ في MapTiler');
  }

  /// 🔁 بناء خريطة محسّنة مع تبديل تلقائي عند الفشل
  Widget buildOptimizedMap({
    required MapController controller,
    required LatLng initialCenter,
    required List<Marker> markers,
    List<Polyline> polylines = const [],
    List<CircleMarker> circles = const [],
    double initialZoom = 15.0,
    double minZoom = 10.0,
    double maxZoom = 18.0,
    Function(MapCamera camera, bool gesture)? onPositionChanged,
  }) {
    return Obx(() {
      final bool useMapTiler = _currentSource.value == 'maptiler';
      final String urlTemplate = useMapTiler
          ?
          //  'https://api.maptiler.com/maps/streets-v2/{z}/{x}/{y}.png?key=$apiKey'
          "https://tile.thunderforest.com/neighbourhood/{z}/{x}/{y}.png?apikey=27f5f1e6b61542aea7ec18faec9ee191"
          : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

      return FlutterMap(
        mapController: controller,
        options: MapOptions(
          initialCenter: initialCenter,
          initialZoom: initialZoom,
          minZoom: minZoom,
          maxZoom: maxZoom,
          interactionOptions: const InteractionOptions(
            flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
          ),
          onMapEvent: (event) {
            if (event is MapEventMoveEnd) {
              final camera = event.camera;
              onPositionChanged?.call(camera, true);
            }
          },
        ),
        children: [
          TileLayer(
            urlTemplate: urlTemplate,
            userAgentPackageName: 'com.transport.app',
            tileProvider: _isInitialized
                ? _cacheStore.getTileProvider()
                : NetworkTileProvider(),
            maxZoom: 18,
            maxNativeZoom: 18,
            retinaMode: false,
            keepBuffer: 1,
            panBuffer: 0,
            errorTileCallback: (tile, error, stackTrace) {
              logger.w('❌ Tile error: $error');
              if (useMapTiler) _switchToOSM();
            },
            tileDisplay: const TileDisplay.fadeIn(
              duration: Duration(milliseconds: 50),
            ),
          ),
          if (circles.isNotEmpty) CircleLayer(circles: circles),
          if (polylines.isNotEmpty) PolylineLayer(polylines: polylines),
          if (markers.isNotEmpty) MarkerLayer(markers: markers, rotate: false),
        ],
      );
    });
  }

  /// 🧹 تنظيف الكاش
  Future<void> clearCache() async {
    if (_isInitialized) {
      await _cacheStore.manage.delete();
      await _cacheStore.manage.create();
      logger.w('🧽 Cache cleared');
    }
  }

  /// 📦 تحميل منطقة محددة (مثل البصرة) للعمل أوفلاين
  Future<void> preloadArea(LatLng center) async {
    if (!_isInitialized) return;
    final region = RectangleRegion(
      LatLngBounds(
        LatLng(center.latitude - 0.05, center.longitude - 0.05),
        LatLng(center.latitude + 0.05, center.longitude + 0.05),
      ),
    );

    final stream = _cacheStore.download.startForeground(
      region: region as DownloadableRegion<BaseRegion>,
      // minZoom: 12,
      // maxZoom: 17,
      // behavior: CacheBehavior.downloadNewOnly,
    );

    await for (final progress in stream as Stream<DownloadProgress>) {
      logger.w(
          '📥 Preloading: ${progress.successfulTilesSize}/${progress.skippedTilesCount}');
    }
  }
}

/// 🎯 Helper سريع
class QuickMap {
  static Widget forHome(
    MapController controller,
    LatLng center,
    int zoom,
    List<Marker> markers, {
    List<CircleMarker> circles = const [],
    Function(MapCamera camera, bool gesture)? onPositionChanged,
  }) {
    return MapService.to.buildOptimizedMap(
      controller: controller,
      initialCenter: center,
      markers: markers,
      circles: circles,
      initialZoom: zoom.toDouble(),
      minZoom: 12.0,
      maxZoom: 18.0,
      onPositionChanged: onPositionChanged,
    );
  }

  static Widget forTracking(
    MapController controller,
    LatLng center,
    List<Marker> markers, {
    List<Polyline> polylines = const [],
    Function(MapCamera camera, bool gesture)? onPositionChanged,
  }) {
    return MapService.to.buildOptimizedMap(
      controller: controller,
      initialCenter: center,
      markers: markers,
      polylines: polylines,
      initialZoom: 15.0,
      minZoom: 10.0,
      maxZoom: 18.0,
      onPositionChanged: onPositionChanged,
    );
  }

  static Widget forEditing(
    MapController controller,
    LatLng center,
    List<Marker> markers,
    PositionCallback? onPositionChanged,
  ) {
    return MapService.to.buildOptimizedMap(
      controller: controller,
      initialCenter: center,
      markers: markers,
      initialZoom: 16.0,
      minZoom: 12.0,
      maxZoom: 18.0,
      onPositionChanged: onPositionChanged,
    );
  }
}

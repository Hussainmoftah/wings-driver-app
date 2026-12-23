import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:geolocator/geolocator.dart';

/// سبب تعذّر تشغيل تتبّع الموقع، لعرض رسالة مناسبة للمندوب.
enum LocationUnavailableReason {
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,

  /// لا توجد إضافة موقع على هذه المنصة (مثل بيئة الاختبار أو سطح المكتب).
  unsupportedPlatform,
}

/// يغلّف حزمة geolocator: التحقق من الأذونات وبثّ الموقع اللحظي.
class DeviceLocationService {
  /// أقل مسافة (بالأمتار) قبل إصدار تحديث جديد؛ تمنع الضجيج أثناء التوقف.
  static const int defaultDistanceFilterMeters = 10;

  /// يتحقق من خدمة الموقع والأذونات، ويعيد null عند الجاهزية أو سبب المنع.
  Future<LocationUnavailableReason?> ensureReady() async {
    // تعذّر الوصول إلى الموقع يجب ألا يُسقط الشاشة أبدًا، لذا تُترجم كل
    // الأخطاء إلى سبب يمكن عرضه بدل أن تُرمى للأعلى.
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return LocationUnavailableReason.serviceDisabled;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      return switch (permission) {
        LocationPermission.denied => LocationUnavailableReason.permissionDenied,
        LocationPermission.deniedForever =>
          LocationUnavailableReason.permissionDeniedForever,
        _ => null,
      };
    } on MissingPluginException catch (e) {
      debugPrint('DeviceLocationService: no platform implementation ($e)');
      return LocationUnavailableReason.unsupportedPlatform;
    } catch (e, st) {
      debugPrint('DeviceLocationService.ensureReady failed: $e\n$st');
      return LocationUnavailableReason.unsupportedPlatform;
    }
  }

  /// بثّ لحظي لموقع الجهاز. يتوقف البث تلقائيًا عند إلغاء الاشتراك.
  /// يستمر البثّ والتطبيق مصغّر أو الشاشة مقفلة: خدمة أمامية بإشعار على أندرويد،
  /// ووضع خلفية على iOS — حتى لا يسقط المندوب من ترشيح الطلبات أثناء القيادة.
  Stream<Position> watchPosition({
    int distanceFilterMeters = defaultDistanceFilterMeters,
  }) {
    return Geolocator.getPositionStream(
      locationSettings: _backgroundLocationSettings(distanceFilterMeters),
    ).handleError((Object e, StackTrace st) {
      // لا نُسقط الاشتراك: الأخطاء العابرة (فقدان الإشارة) شائعة أثناء القيادة.
      debugPrint('DeviceLocationService stream error: $e\n$st');
    });
  }

  /// إعدادات تتبّع تعمل في الخلفية، خاصة بكل منصّة.
  LocationSettings _backgroundLocationSettings(int distanceFilterMeters) {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return AndroidSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: distanceFilterMeters,
          // خدمة أمامية بإشعار دائم تُبقي النظام من قتل البثّ في الخلفية.
          foregroundNotificationConfig: const ForegroundNotificationConfig(
            notificationTitle: 'سديم كابتن — وضع التوصيل',
            notificationText: 'يتم تتبّع موقعك لإسناد الطلبات القريبة إليك.',
            enableWakeLock: true,
            setOngoing: true,
          ),
        );
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        return AppleSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: distanceFilterMeters,
          activityType: ActivityType.automotiveNavigation,
          // لا يوقف النظام التحديثات تلقائيًا، ويظهر مؤشر الموقع الأزرق للمستخدم.
          pauseLocationUpdatesAutomatically: false,
          showBackgroundLocationIndicator: true,
          allowBackgroundLocationUpdates: true,
        );
      default:
        return LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: distanceFilterMeters,
        );
    }
  }

  /// موقع تقريبي من الشبكة (أبراج/واي فاي) حين لا يلتقط الـ GPS إشارة، مثل داخل المباني.
  Future<Position?> approximate() async {
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 20),
        ),
      );
    } catch (e) {
      debugPrint('DeviceLocationService.approximate failed: $e');
      return null;
    }
  }

  /// آخر موقع معروف، لعرض شيء فوري قبل وصول أول تحديث من البث.
  Future<Position?> lastKnown() async {
    try {
      return await Geolocator.getLastKnownPosition();
    } catch (e) {
      debugPrint('DeviceLocationService.lastKnown failed: $e');
      return null;
    }
  }
}

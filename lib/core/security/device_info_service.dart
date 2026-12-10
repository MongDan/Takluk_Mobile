import 'package:flutter/foundation.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';
import '../network/dio_client.dart';

final deviceInfoServiceProvider = Provider<DeviceInfoService>((ref) {
  return DeviceInfoService(ref.read(secureStorageProvider));
});

class DeviceInfoService {
  final FlutterSecureStorage _storage;
  final DeviceInfoPlugin _deviceInfo = DeviceInfoPlugin();

  DeviceInfoService(this._storage);

  Future<String> getDeviceId() async {
    // Id stabil hasil cache. Kalau penyimpanan aman bermasalah, jangan
    // sampai memblokir alur login/verifikasi — lanjut generate id baru.
    String? cached;
    try {
      cached = await _storage.read(key: 'device_id');
    } catch (_) {
      // penyimpanan rusak/tidak bisa dibaca — tetap lanjut.
    }
    if (cached != null && cached.isNotEmpty) return cached;

    // Buat ID unik per instalasi (UUID v4) + stabil karena disimpan di cache.
    // Tidak memakai android.id dari device_info_plus karena itu sebenarnya
    // `Build.ID` (identik untuk semua perangkat dengan build yang sama),
    // sehingga bisa memicu konflik "single device binding" di backend.
    String deviceId;
    try {
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final ios = await _deviceInfo.iosInfo;
        deviceId = ios.identifierForVendor ??
            'ios-${_uuid.v4()}';
      } else {
        deviceId = _uuid.v4();
      }
    } catch (_) {
      // device_info_plus gagal (beberapa perangkat/emulator) — fallback.
      deviceId = _uuid.v4();
    }

    try {
      await _storage.write(key: 'device_id', value: deviceId);
    } catch (_) {
      // Tidak fatal; id tetap dipakai di sesi berjalan.
    }
    return deviceId;
  }

  final Uuid _uuid = const Uuid();

  Future<String> getDeviceModel() async {
    if (kIsWeb) {
      final web = await _deviceInfo.webBrowserInfo;
      return '${web.browserName.name} • ${web.platform ?? 'Web'}';
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      final android = await _deviceInfo.androidInfo;
      return '${android.brand} ${android.model}';
    } else if (defaultTargetPlatform == TargetPlatform.iOS) {
      final ios = await _deviceInfo.iosInfo;
      return ios.utsname.machine;
    }
    return 'Desktop Device';
  }
}


import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:takluk/core/security/device_info_service.dart';

/// Subclass FlutterSecureStorage yang selalu gagal baca/tulis —
/// mensimulasikan keystore/setting Android yang bermasalah.
class _FailingStorage extends FlutterSecureStorage {
  @override
  Future<String?> read({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    throw Exception('simulasi: secure storage read gagal');
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    throw Exception('simulasi: secure storage write gagal');
  }
}

void main() {
  group('DeviceInfoService.getDeviceId', () {
    test('tetap mengembalikan ID walau penyimpanan aman gagal', () async {
      final service = DeviceInfoService(_FailingStorage());

      final id = await service.getDeviceId();
      expect(id, isNotEmpty);
      final id2 = await service.getDeviceId();
      expect(id2, isNotEmpty);
    });
  });
}
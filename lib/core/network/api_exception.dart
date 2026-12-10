import 'package:dio/dio.dart';
import 'json_utils.dart';

/// Error terstandar dari backend Takluk.
///
/// Backend selalu mengirim bentuk:
/// `{ "success": false, "error_code": "...", "message": "..." }`
class ApiException implements Exception {
  final String code;
  final String message;
  final int? statusCode;

  /// Pengecualian teknologi asli (mis. `SocketException`, `HandshakeException`)
  /// bila ada — membantu diagnosa penyebab sesungguhnya.
  final Object? cause;

  const ApiException({
    required this.code,
    required this.message,
    this.statusCode,
    this.cause,
  });

  bool get isUnauthorized => statusCode == 401;
  bool get isPaymentRequired => statusCode == 402;
  bool get isDeviceMismatch => code == 'DEVICE_MISMATCH';
  bool get isAccountDisabled => code == 'ACCOUNT_DISABLED';
  bool get isNotFound => statusCode == 404;
  bool get isNetworkError =>
      code == 'NETWORK_ERROR' || code == 'CONNECTION_TIMEOUT';

  /// Sesi tidak valid lagi (token kedaluwarsa / perangkat berpindah).
  bool get requiresReLogin => isUnauthorized || isDeviceMismatch;

  factory ApiException.fromDio(DioException error) {
    final response = error.response;
    final data = response?.data;

    if (data is Map) {
      final json = asJsonMap(data);
      final code = pickString(json, ['error_code', 'code'], fallback: '');
      final message = pickString(json, ['message'], fallback: '');
      if (code.isNotEmpty || message.isNotEmpty) {
        return ApiException(
          code: code.isEmpty ? 'API_ERROR' : code,
          message: message.isEmpty
              ? 'Terjadi kesalahan pada server Takluk.'
              : message,
          statusCode: response?.statusCode,
          cause: error.error,
        );
      }
    }

    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return ApiException(
          code: 'CONNECTION_TIMEOUT',
          message: 'Koneksi ke server Takluk terlalu lama. Coba lagi ya!',
          cause: error.error,
        );
      case DioExceptionType.connectionError:
        return ApiException(
          code: 'NETWORK_ERROR',
          message:
              'Tidak dapat terhubung ke server Takluk. Periksa koneksi '
              'internet perangkat, matikan VPN/proxy bila aktif, lalu coba lagi.',
          cause: error.error,
        );
      case DioExceptionType.unknown:
        // `unknown` bisa berupa error socket (jaringan) ATAU kendala lain
        // (mis. error di plugin/interceptor). Jangan menyesatkan pengguna
        // sebagai masalah internet bila ini bukan koneksi.
        final causeText = error.error?.toString() ?? '';
        // Deteksi berbasis teks agar aman di semua platform
        // (tanpa ketergantungan dart:io yang tidak tersedia di web).
        final isGenuineNetwork =
            causeText.contains('SocketException') ||
            causeText.contains('Failed host lookup') ||
            causeText.contains('Connection refused') ||
            causeText.contains('HandshakeException') ||
            causeText.contains('network is unreachable') ||
            causeText.contains('ClientException');
        if (isGenuineNetwork) {
          return ApiException(
            code: 'NETWORK_ERROR',
            message:
                'Tidak dapat terhubung ke server Takluk. Periksa koneksi '
                'internet perangkat, matikan VPN/proxy bila aktif, lalu coba lagi.',
            cause: error.error,
          );
        }
        return ApiException(
          code: 'INTERNAL_ERROR',
          message: 'Terjadi kendala teknis aplikasi. Coba mulai ulang aplikasi, '
              'atau laporkan bila masalah berlanjut.',
          cause: error.error,
        );
      case DioExceptionType.cancel:
        return const ApiException(
          code: 'REQUEST_CANCELLED',
          message: 'Permintaan dibatalkan.',
        );
      case DioExceptionType.badCertificate:
        return ApiException(
          code: 'BAD_CERTIFICATE',
          message: 'Sertifikat keamanan server tidak valid di perangkat ini.',
          cause: error.error,
        );
      case DioExceptionType.badResponse:
        return ApiException(
          code: 'API_ERROR',
          message: 'Server Takluk mengembalikan respons yang tidak dikenali.',
          statusCode: response?.statusCode,
          cause: error.error,
        );
    }
  }

  @override
  String toString() => message;
}

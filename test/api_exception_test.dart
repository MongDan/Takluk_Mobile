import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:takluk/core/network/api_exception.dart';

void main() {
  group('ApiException.fromDio', () {
    test('unknown dengan SocketException -> NETWORK_ERROR (bukan INTERNAL)', () {
      final e = DioException(
        requestOptions: RequestOptions(path: '/api/auth/request-otp'),
        type: DioExceptionType.unknown,
        error: Exception(
          'SocketException: Failed host lookup: taklukbe-production.up.railway.app (OS Error: No address associated with hostname, errno = 8)',
        ),
      );
      final apiError = ApiException.fromDio(e);
      expect(apiError.code, 'NETWORK_ERROR');
      expect(apiError.isNetworkError, isTrue);
    });

    test('unknown tanpa penyebab jaringan -> INTERNAL_ERROR (jangan menyesatkan)', () {
      final e = DioException(
        requestOptions: RequestOptions(path: '/api/auth/request-otp'),
        type: DioExceptionType.unknown,
        error: Exception('RangeError (index): Invalid value: Not in inclusive range'),
      );
      final apiError = ApiException.fromDio(e);
      expect(apiError.code, 'INTERNAL_ERROR');
      expect(apiError.isNetworkError, isFalse);
    });

    test('connectionError -> NETWORK_ERROR dengan pesan jelas', () {
      final e = DioException(
        requestOptions: RequestOptions(path: '/api/auth/request-otp'),
        type: DioExceptionType.connectionError,
        error: Exception('Connection refused'),
      );
      final apiError = ApiException.fromDio(e);
      expect(apiError.code, 'NETWORK_ERROR');
      expect(apiError.isNetworkError, isTrue);
    });

    test('respons Map error diutamakan sebagai pesan dari server', () {
      final e = DioException(
        requestOptions: RequestOptions(path: '/api/auth/verify-otp'),
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: RequestOptions(path: '/api/auth/verify-otp'),
          statusCode: 400,
          data: {'success': false, 'error_code': 'OTP_INVALID', 'message': 'Kode OTP salah'},
        ),
      );
      final apiError = ApiException.fromDio(e);
      expect(apiError.code, 'OTP_INVALID');
      expect(apiError.message, 'Kode OTP salah');
    });
  });
}
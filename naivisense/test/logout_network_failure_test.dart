import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:naivisense/core/constants/app_constants.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:naivisense/data/services/storage_service.dart';
import 'package:naivisense/data/repositories/auth_repository.dart';

class OfflineApi extends ApiService {
  @override
  Future<Response<T>> post<T>(String path, {dynamic data}) async {
    throw DioException(
      requestOptions: RequestOptions(path: path),
      type: DioExceptionType.connectionError,
    );
  }
}

void main() {
  test(
    'failed server logout keeps session identity and reports failure',
    () async {
      SharedPreferences.setMockInitialValues({
        AppConstants.keyUserId: 'current-user',
      });
      await expectLater(
        AuthRepository(OfflineApi()).logout(),
        throwsA(isA<AppException>()),
      );
      expect(await StorageService.instance.getUserId(), 'current-user');
    },
  );
}

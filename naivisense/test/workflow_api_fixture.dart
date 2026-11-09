import 'package:dio/dio.dart';
import 'package:naivisense/data/services/api_service.dart';

class WorkflowApiFixture extends ApiService {
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? params,
  }) async {
    final Object data;
    if (path == '/sessions/calendar-context') {
      data = {
        'timezone': 'Asia/Kolkata',
        'center_now': DateTime.now().toIso8601String(),
      };
    } else if (path == '/sessions/calendar-booking-preview') {
      data = {'will_export': false, 'recipients': <String>[]};
    } else if (path == '/sessions/calendar' ||
        path == '/users/therapists-overview') {
      data = <dynamic>[];
    } else if (path.startsWith('/form-drafts/')) {
      data = {'data': null, 'updated_at': null};
    } else {
      throw StateError('Unexpected workflow fixture read: $path');
    }
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data: data as T,
    );
  }
}

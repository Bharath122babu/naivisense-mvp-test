import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/core/utils/calendar_date.dart';
import 'package:naivisense/data/repositories/reports_repository.dart';
import 'package:naivisense/data/repositories/payments_repository.dart';
import 'package:naivisense/data/services/api_service.dart';

class CapturingApi extends ApiService {
  Map<String, dynamic>? params;
  final String expectedPath;
  CapturingApi({this.expectedPath = '/reports/progress'});
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? params,
  }) async {
    expect(path, expectedPath);
    this.params = params;
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data:
          (expectedPath == '/payments'
                  ? <dynamic>[]
                  : <String, dynamic>{
                      'child_id': 'child-1',
                      'sessions_by_week': <dynamic>[],
                      'compliance': <String, dynamic>{},
                    })
              as T,
    );
  }
}

void main() {
  test('child payments use the query name accepted by the backend', () async {
    final api = CapturingApi(expectedPath: '/payments');
    expect(
      await PaymentsRepository(api).getPayments(childId: 'child-1'),
      isEmpty,
    );
    expect(api.params, {'childId': 'child-1'});
  });
  test('birthdays retain the selected calendar day, including leap day', () {
    expect(calendarDate(DateTime(2018, 1, 5)), '2018-01-05');
    expect(calendarDate(DateTime(2024, 2, 29)), '2024-02-29');
  });
  test(
    'report repository sends calendar boundaries and parses the response',
    () async {
      final api = CapturingApi();
      final report = await ReportsRepository(api).getProgress(
        childId: 'child-1',
        from: DateTime(2026, 10, 1),
        to: DateTime(2026, 10, 6),
      );
      expect(api.params, {
        'childId': 'child-1',
        'from': '2026-10-01',
        'to': '2026-10-06',
      });
      expect(report.childId, 'child-1');
    },
  );
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';
import 'package:naivisense/data/services/api_service.dart';

final googleCalendarRepositoryProvider = Provider<GoogleCalendarRepository>((
  ref,
) {
  return GoogleCalendarRepository(ref.read(apiServiceProvider));
});

class GoogleCalendarRepository {
  final ApiService _api;

  GoogleCalendarRepository(this._api);

  Future<String> getGoogleAuthUrl() async {
    final platform = kIsWeb ? 'web' : 'android';
    final res = await _api.get('/google/auth', params: {'platform': platform});

    return res.data['url'] as String;
  }

  Future<Map<String, dynamic>> status() async =>
      Map<String, dynamic>.from((await _api.get('/google/status')).data as Map);

  Future<int> syncUpcoming() async =>
      ((await _api.post('/google/sync-upcoming')).data['queued'] as num)
          .toInt();

  Future<void> setOfflineExport(bool value) async {
    await _api.put('/google/preferences', data: {'sync_offline': value});
  }

  Future<void> retainOldEvents() async {
    await _api.post(
      '/google/retain-old-events',
      data: {'confirm_retained_events': true},
    );
  }

  Future<int> checkUpcoming() async =>
      ((await _api.post('/google/check-upcoming')).data['queued'] as num)
          .toInt();

  Future<bool> disconnect() async =>
      (await _api.delete('/google/connection')).data['revocation_confirmed'] ==
      true;
}

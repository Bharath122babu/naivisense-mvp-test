import 'package:naivisense/data/services/resource_cache.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/api_service.dart';
import '../services/error_handler_service.dart';
import '../models/child.dart';

final childrenRepositoryProvider = Provider<ChildrenRepository>(
  (ref) => ChildrenRepository(ref.read(apiServiceProvider)),
);

final childByIdProvider = FutureProvider.autoDispose.family<ChildModel, String>(
  (ref, id) => resourceRead(
    ref,
    resource: 'children',
    childId: id,
    load: () => ref.read(childrenRepositoryProvider).getChild(id),
  ),
);

class ChildrenRepository {
  final ApiService _api;
  ChildrenRepository(this._api);

  Future<List<ChildModel>> getChildren() async {
    try {
      final res = await _api.get('/children', params: {'directory': true});
      final list = res.data as List<dynamic>;
      return list.map((e) {
        try {
          return ChildModel.fromJson(e as Map<String, dynamic>);
        } catch (err) {
          rethrow;
        }
      }).toList();
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<ChildModel> getChild(String id) async {
    try {
      final res = await _api.get('/children/$id');
      return ChildModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  /// The full raw child document — every field captured at original
  /// enrollment (medical/home-context/goals/consent/functional-baseline/
  /// previous-therapy/etc.), not just the lean subset `ChildModel`
  /// carries for dashboard cards and lists. Used by the enrollment
  /// wizard's edit mode so every step can prefill from the real record.
  Future<Map<String, dynamic>> getChildRaw(String id) async {
    try {
      final res = await _api.get('/children/$id');
      return res.data as Map<String, dynamic>;
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<ChildModel> createChild(Map<String, dynamic> data) async {
    try {
      final res = await _api.post('/children', data: data);
      return ChildModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<ChildModel> updateChild(String id, Map<String, dynamic> data) async {
    try {
      final res = await _api.patch('/children/$id', data: data);
      return ChildModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  /// Soft-delete: moves the child to the Recycle Bin for 30 days
  /// (`deleteChild` on the backend), not an immediate hard delete.
  Future<void> deleteChild(String id) async {
    try {
      await _api.delete('/children/$id');
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<ChildModel> restoreChild(String id) async {
    try {
      final res = await _api.post('/children/$id/restore');
      return ChildModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<List<ChildModel>> getDeletedChildren() async {
    try {
      final res = await _api.get('/children/deleted');
      final list = res.data as List<dynamic>;
      return list
          .map((e) => ChildModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }
}

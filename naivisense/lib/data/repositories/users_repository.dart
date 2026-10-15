import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/api_service.dart';
import '../services/error_handler_service.dart';
import '../models/user.dart';

final usersRepositoryProvider = Provider<UsersRepository>(
  (ref) => UsersRepository(ref.read(apiServiceProvider)),
);

/// Centre-head-only edit/delete/restore over therapist and parent
/// accounts — the `User` half of Manage Enrollments (children go through
/// `ChildrenRepository`). Enrollment itself is unchanged and still goes
/// through `POST /users/therapists` / `POST /users/parents` directly.
class UsersRepository {
  final ApiService _api;
  UsersRepository(this._api);

  /// The full merged User + profile document — for a therapist this
  /// includes every field captured at enrollment (qualification,
  /// certifications, available_slots, etc. under a nested `profile` map)
  /// since those live in a separate collection the plain `UserModel`
  /// never carries. Returned raw (not parsed into `UserModel`) so the
  /// edit wizards can read every field without widening that model.
  Future<Map<String, dynamic>> getUserRaw(String id) async {
    try {
      final res = await _api.get('/users/$id');
      return res.data as Map<String, dynamic>;
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<UserModel> updateUser(String id, Map<String, dynamic> data) async {
    try {
      final res = await _api.patch('/users/$id', data: data);
      return UserModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  /// Soft-delete: moves the therapist/parent to the Recycle Bin for 30
  /// days, not an immediate hard delete.
  Future<void> deleteUser(String id) async {
    try {
      await _api.delete('/users/$id');
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<UserModel> restoreUser(String id) async {
    try {
      final res = await _api.post('/users/$id/restore');
      return UserModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<List<UserModel>> getDeletedUsers(String role) async {
    try {
      final res = await _api.get<List<dynamic>>(
        '/users/deleted',
        params: {'role': role},
      );
      final list = res.data ?? [];
      return list.map((e) => UserModel.fromJson(e as Map<String, dynamic>)).toList();
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }
}

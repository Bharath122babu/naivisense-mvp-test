import 'package:naivisense/data/services/resource_cache.dart';
import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../data/models/child.dart';
import '../../../data/models/concern.dart';
import '../../../data/repositories/children_repository.dart';
import '../../../data/repositories/concerns_repository.dart';
import '../../../data/repositories/videos_repository.dart';
import '../../../data/services/error_handler_service.dart';

final cpChildrenProvider = FutureProvider.autoDispose<List<ChildModel>>(
  (ref) => resourceRead(
    ref,
    resource: 'children',
    load: () => ref.read(childrenRepositoryProvider).getChildren(),
  ),
);

final cpChildConcernsProvider = FutureProvider.autoDispose
    .family<List<ConcernModel>, String>(
      (ref, childId) => resourceRead(
        ref,
        resource: 'concerns',
        childId: childId,
        load: () =>
            ref.read(concernsRepositoryProvider).getConcerns(childId: childId),
      ),
    );

class RaiseConcernState {
  final bool loading;
  final String? error;
  final bool success;
  const RaiseConcernState({
    this.loading = false,
    this.error,
    this.success = false,
  });
  RaiseConcernState copyWith({bool? loading, String? error, bool? success}) =>
      RaiseConcernState(
        loading: loading ?? this.loading,
        error: error,
        success: success ?? this.success,
      );
}

class RaiseConcernNotifier extends Notifier<RaiseConcernState> {
  @override
  RaiseConcernState build() => const RaiseConcernState();

  Future<ConcernModel?> submit(Map<String, dynamic> payload) async {
    if (state.loading) return null;
    state = const RaiseConcernState(loading: true);
    try {
      final concern = await ref
          .read(concernsRepositoryProvider)
          .createConcern(payload);
      state = state.copyWith(loading: false, success: true);
      return concern;
    } catch (e) {
      state = state.copyWith(
        loading: false,
        error: ErrorHandlerService.handle(e).message,
      );
      return null;
    }
  }

  Future<bool> submitWithVideo({
    required Map<String, dynamic> payload,
    required String childId,
    required String videoTitle,
    String? videoPath,
    Uint8List? videoBytes,
    String? videoFilename,
    required String mimeType,
  }) async {
    if (state.loading) return false;
    state = const RaiseConcernState(loading: true);
    try {
      final concern = await ref
          .read(concernsRepositoryProvider)
          .createConcern(payload);
      try {
        await ref
            .read(videosRepositoryProvider)
            .uploadVideo(
              childId: childId,
              title: videoTitle,
              category: 'clinical_observation',
              filePath: videoPath,
              fileBytes: videoBytes,
              fileName: videoFilename,
              mimeType: mimeType,
              visibility: 'internal',
              linkedConcernId: concern.id,
            );
      } catch (error) {
        // The concern is already committed. Do not invite a duplicate create.
        state = RaiseConcernState(
          success: true,
          error:
              'Concern saved, but the video was not uploaded. ${ErrorHandlerService.handle(error).message}',
        );
        return true;
      }
      state = const RaiseConcernState(success: true);
      return true;
    } catch (error) {
      state = RaiseConcernState(
        error: ErrorHandlerService.handle(error).message,
      );
      return false;
    }
  }
}

final raiseConcernProvider =
    NotifierProvider<RaiseConcernNotifier, RaiseConcernState>(
      RaiseConcernNotifier.new,
    );

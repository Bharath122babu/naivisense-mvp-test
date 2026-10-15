import 'dart:async';
import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/concern.dart';
import 'package:naivisense/data/models/video_item.dart';
import 'package:naivisense/data/repositories/concerns_repository.dart';
import 'package:naivisense/data/repositories/videos_repository.dart';
import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:naivisense/features/clinical_psychologist/providers/clinical_psychologist_provider.dart';

class Concerns implements ConcernsRepository {
  int calls = 0;
  bool fail = false;
  @override
  Future<ConcernModel> createConcern(Map<String, dynamic> data) async {
    calls++;
    if (fail)
      throw const AppException(
        'Cannot reach the server',
        code: 'CONNECTION_ERROR',
      );
    return ConcernModel(
      id: 'saved',
      childId: 'child',
      createdBy: 'staff',
      createdByRole: 'clinical_psychologist',
      category: 'health',
      description: 'Observation',
      status: 'open',
      createdAt: DateTime(2026),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class Videos implements VideosRepository {
  Uint8List? receivedBytes;
  String? receivedFilename;
  final gate = Completer<VideoItemModel>();
  final started = Completer<void>();
  @override
  Future<VideoItemModel> uploadVideo({
    required String childId,
    required String title,
    required String category,
    String? filePath,
    Uint8List? fileBytes,
    String? fileName,
    required String mimeType,
    String visibility = 'internal',
    String? description,
    String? linkedConcernId,
  }) {
    receivedBytes = fileBytes;
    receivedFilename = fileName;
    started.complete();
    return gate.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'browser concern attachments forward bytes and filename to the upload API',
    () async {
      final videos = Videos();
      final container = ProviderContainer(
        overrides: [
          concernsRepositoryProvider.overrideWithValue(Concerns()),
          videosRepositoryProvider.overrideWithValue(videos),
        ],
      );
      addTearDown(container.dispose);
      final bytes = Uint8List.fromList([1, 2, 3]);
      final result = container
          .read(raiseConcernProvider.notifier)
          .submitWithVideo(
            payload: {},
            childId: 'child',
            videoTitle: 'Observation',
            videoBytes: bytes,
            videoFilename: 'clip.webm',
            mimeType: 'video/webm',
          );
      await videos.started.future;
      expect(videos.receivedBytes, bytes);
      expect(videos.receivedFilename, 'clip.webm');
      videos.gate.completeError(const AppException('Synthetic upload failure'));
      expect(await result, isTrue);
    },
  );
  test(
    'attachment failure reports saved concern, keeps loading until upload ends, and prevents duplicates',
    () async {
      final concerns = Concerns();
      final videos = Videos();
      final container = ProviderContainer(
        overrides: [
          concernsRepositoryProvider.overrideWithValue(concerns),
          videosRepositoryProvider.overrideWithValue(videos),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(raiseConcernProvider.notifier);
      final result = notifier.submitWithVideo(
        payload: {'child_id': 'child'},
        childId: 'child',
        videoTitle: 'Observation',
        videoPath: 'test.mp4',
        mimeType: 'video/mp4',
      );
      await videos.started.future;
      expect(container.read(raiseConcernProvider).loading, isTrue);
      expect(await notifier.submit({'child_id': 'child'}), isNull);
      expect(concerns.calls, 1);
      videos.gate.completeError(
        const AppException('Upload timed out', code: 'TIMEOUT'),
      );
      expect(await result, isTrue);
      final state = container.read(raiseConcernProvider);
      expect(state.loading, isFalse);
      expect(state.success, isTrue);
      expect(
        state.error,
        contains('Concern saved, but the video was not uploaded'),
      );
    },
  );
  test('failed create finishes loading and never uploads video', () async {
    final concerns = Concerns()..fail = true;
    final videos = Videos();
    final container = ProviderContainer(
      overrides: [
        concernsRepositoryProvider.overrideWithValue(concerns),
        videosRepositoryProvider.overrideWithValue(videos),
      ],
    );
    addTearDown(container.dispose);
    final result = await container
        .read(raiseConcernProvider.notifier)
        .submitWithVideo(
          payload: {},
          childId: 'child',
          videoTitle: 'Observation',
          videoPath: 'test.mp4',
          mimeType: 'video/mp4',
        );
    expect(result, isFalse);
    expect(videos.started.isCompleted, isFalse);
    expect(container.read(raiseConcernProvider).loading, isFalse);
    expect(container.read(raiseConcernProvider).success, isFalse);
  });
}

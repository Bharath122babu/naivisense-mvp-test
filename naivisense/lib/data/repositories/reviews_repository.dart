import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/api_service.dart';
import '../services/error_handler_service.dart';
import '../models/review.dart';

final reviewsRepositoryProvider = Provider<ReviewsRepository>(
  (ref) => ReviewsRepository(ref.read(apiServiceProvider)),
);

class ReviewsRepository {
  final ApiService _api;
  ReviewsRepository(this._api);

  Future<List<ReviewModel>> getReviews({required String childId}) async {
    try {
      final res = await _api.get('/reviews', params: {'childId': childId});
      final list = res.data as List<dynamic>;
      return list
          .map((e) => ReviewModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<ReviewModel> update(
    ReviewModel original,
    Map<String, dynamic> changes,
  ) async {
    try {
      final response = await _api.patch(
        '/reviews/${original.id}',
        data: {...changes, 'expected_version': original.version},
      );
      return ReviewModel.fromJson(
        Map<String, dynamic>.from(response.data as Map),
      );
    } catch (error) {
      throw ErrorHandlerService.handle(error);
    }
  }
}

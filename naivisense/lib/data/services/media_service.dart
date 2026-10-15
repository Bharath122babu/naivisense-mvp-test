import 'package:flutter/material.dart';
import '../../features/videos/screens/protected_video_screen.dart';
import '../../core/constants/app_constants.dart';

String absoluteMediaUrl(String value) =>
    Uri.parse(AppConstants.baseUrl).resolve(value).toString();

Future<void> playProtectedVideo(BuildContext context, String id) async {
  await Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => ProtectedVideoScreen(videoId: id)),
  );
}

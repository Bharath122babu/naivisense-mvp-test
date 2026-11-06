import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';
import '../../../core/constants/app_constants.dart';
import '../../../data/services/api_service.dart';
import '../../../data/services/storage_service.dart';

class ProtectedVideoScreen extends ConsumerStatefulWidget {
  final String videoId;
  const ProtectedVideoScreen({super.key, required this.videoId});
  @override
  ConsumerState<ProtectedVideoScreen> createState() => _ProtectedVideoState();
}

class _ProtectedVideoState extends ConsumerState<ProtectedVideoScreen> {
  VideoPlayerController? _controller;
  String? _error;
  bool _loading = true;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    VideoPlayerController? pending;
    try {
      // This also renews HTTP credentials when needed before handing the token to the native player.
      final response = await ref
          .read(apiServiceProvider)
          .get('/videos/${widget.videoId}');
      final data = response.data as Map;
      final base = Uri.parse(AppConstants.baseUrl);
      final uri = base
          .resolve(data['url'] as String)
          .replace(query: '', fragment: '');
      if (uri.origin != base.origin ||
          !uri.path.startsWith('/api/v1/media/videos/'))
        throw StateError('Invalid video source');
      final headers = <String, String>{};
      if (!kIsWeb) {
        final token = await StorageService.instance.getAccessToken();
        if (token == null) throw StateError('Sign in to play this video');
        headers['Authorization'] = 'Bearer $token';
      }
      // Browsers use the same-origin HttpOnly session cookie; native players use the access token.
      pending = VideoPlayerController.networkUrl(uri, httpHeaders: headers);
      await pending.initialize();
      if (!mounted) {
        await pending.dispose();
        return;
      }
      final old = _controller;
      _controller = pending;
      pending = null;
      await old?.dispose();
      if (!mounted) return;
      setState(() => _loading = false);
    } catch (_) {
      await pending?.dispose();
      if (mounted)
        setState(() {
          _loading = false;
          _error =
              'Could not play this video. Check your connection and try again.';
        });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Video')),
    body: Center(
      child: _loading
          ? const CircularProgressIndicator()
          : _error != null
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(_error!),
                ),
                FilledButton(onPressed: _load, child: const Text('Retry')),
              ],
            )
          : ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: _controller!,
              builder: (context, value, _) => SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AspectRatio(
                      aspectRatio: value.aspectRatio > 0
                          ? value.aspectRatio
                          : 16 / 9,
                      child: VideoPlayer(_controller!),
                    ),
                    if (value.hasError)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            const Text(
                              'Playback stopped. Refresh to renew access.',
                            ),
                            TextButton(
                              onPressed: _load,
                              child: const Text('Refresh video'),
                            ),
                          ],
                        ),
                      ),
                    VideoProgressIndicator(
                      _controller!,
                      allowScrubbing: true,
                      padding: const EdgeInsets.all(16),
                    ),
                    IconButton(
                      tooltip: value.isPlaying ? 'Pause' : 'Play',
                      icon: Icon(
                        value.isPlaying ? Icons.pause : Icons.play_arrow,
                      ),
                      onPressed: () => value.isPlaying
                          ? _controller!.pause()
                          : _controller!.play(),
                    ),
                  ],
                ),
              ),
            ),
    ),
  );
}

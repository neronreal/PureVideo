import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';

class MediaService {
  late final MyAudioHandler _audioHandler;

  MyAudioHandler get audioHandler => _audioHandler;

  Future<void> init() async {
    _audioHandler = await AudioService.init(
      builder: () => MyAudioHandler(),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'io.github.majusss.purevideo.media',
        androidNotificationChannelName: 'PureVideo Media',
        androidNotificationOngoing: true,
        rewindInterval: Duration(seconds: 10),
        fastForwardInterval: Duration(seconds: 10),
      ),
    );
  }
}

class MyAudioHandler extends BaseAudioHandler {
  MyAudioHandler();

  VoidCallback? _onPlay;
  VoidCallback? _onPause;
  ValueChanged<Duration>? _onSeek;
  VoidCallback? _onFastForward;
  VoidCallback? _onRewind;
  VoidCallback? _onStop;

  void attachCallbacks({
    required VoidCallback onPlay,
    required VoidCallback onPause,
    required ValueChanged<Duration> onSeek,
    required VoidCallback onFastForward,
    required VoidCallback onRewind,
    VoidCallback? onStop,
  }) {
    _onPlay = onPlay;
    _onPause = onPause;
    _onSeek = onSeek;
    _onFastForward = onFastForward;
    _onRewind = onRewind;
    _onStop = onStop;
  }

  void clearCallbacks() {
    _onPlay = null;
    _onPause = null;
    _onSeek = null;
    _onFastForward = null;
    _onRewind = null;
    _onStop = null;
  }

  void add(MediaItem media) {
    mediaItem.add(media);
  }

  @override
  Future<void> play() async => _onPlay?.call();

  @override
  Future<void> pause() async => _onPause?.call();

  @override
  Future<void> seek(Duration position) async => _onSeek?.call(position);

  @override
  Future<void> fastForward() async => _onFastForward?.call();

  @override
  Future<void> rewind() async => _onRewind?.call();

  @override
  Future<void> stop() async {
    _onStop?.call();
    playbackState.add(PlaybackState(
      playing: false,
      processingState: AudioProcessingState.idle,
    ));
  }
}

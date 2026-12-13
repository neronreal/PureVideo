import 'dart:async';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_cast_framework/cast.dart' hide PlayerState;
import 'package:media_kit/media_kit.dart' hide PlayerState;
import 'package:media_kit_video/media_kit_video.dart';
import 'package:pip/pip.dart';
import 'package:purevideo/core/services/cast_proxy_service.dart';
import 'package:purevideo/core/services/media_service.dart';
import 'package:purevideo/core/services/settings_service.dart';
import 'package:purevideo/core/services/watched_service.dart';
import 'package:purevideo/core/utils/supported_enum.dart';
import 'package:purevideo/data/models/link_model.dart';
import 'package:purevideo/data/models/movie_model.dart';
import 'package:purevideo/data/repositories/movie_repository.dart';
import 'package:purevideo/data/repositories/video_source_repository.dart';
import 'package:purevideo/di/injection_container.dart';
import 'package:purevideo/presentation/player/bloc/player_event.dart';
import 'package:purevideo/presentation/player/bloc/player_state.dart';

class PlayerBloc extends Bloc<PlayerEvent, PlayerState> {
  static const MethodChannel _castChannel = MethodChannel('purevideo/cast');

  final WatchedService watchedService = getIt();
  final CastProxyService _castProxyService = getIt<CastProxyService>();

  late final Player _player;
  late final VideoController _controller;
  late StreamSubscription<Duration> _positionSubscription;
  late StreamSubscription<Duration?> _durationSubscription;
  late StreamSubscription<bool> _playingSubscription;
  late StreamSubscription<bool> _bufferingSubscription;
  late StreamSubscription<Tracks> _tracksSubscription;
  late StreamSubscription<String> _errorSubscription;
  late StreamSubscription<bool> _completedSubscription;
  StreamSubscription<MediaStatus>? _castStatusSubscription;

  Timer? _hideControlsTimer;
  Timer? _seekingTimer;
  Timer? _seekCommitTimer;
  Timer? _debounceHideControlsTimer;
  Timer? _bufferingDebounceTimer;
  VoidCallback? _castStateListener;
  bool _hasPendingSeek = false;
  DateTime? _seekGuardUntil;

  final VideoSourceRepository _videoSourceRepository =
      getIt<VideoSourceRepository>();
  final Map<SupportedService, MovieRepository> _movieRepositories =
      getIt<Map<SupportedService, MovieRepository>>();
  final MediaService _mediaService = getIt<MediaService>();
  final SettingsService _settingsService = getIt<SettingsService>();

  AudioSession? _audioSession;

  MovieDetailsModel? _movie;
  int? _seasonIndex;
  int? _episodeIndex;
  int? _initialSourceIndex;
  int _lastSavedSecond = -1;
  int _lastEmittedSecond = -1;
  int _lastKnownDurationSeconds = 0;
  Duration _latestPosition = Duration.zero;
  bool _localMediaOpened = false;
  int _openGeneration = 0;
  String? _pendingAudioUrl;
  Duration? _pendingInitialSeek;
  bool _applyingMediaSetup = false;
  bool _deferPlayUntilSetup = false;
  Timer? _pendingSetupSafetyTimer;
  Timer? _bufferingSafetyTimer;

  PlayerBloc()
      : super(PlayerState(
            castFramework: getIt<FlutterCastFramework>(),
            pipFramework: Pip())) {
    on<InitializePlayer>(_onInitializePlayer);
    on<LoadVideoSources>(_onLoadVideoSources);
    on<InitializeVideoPlayer>(_onInitializeVideoPlayer);
    on<PlayPause>(_onPlayPause);
    on<SeekTo>(_onSeekTo);
    on<SeekWithDirection>(_onSeekWithDirection);
    on<ChangeVideoSource>(_onChangeVideoSource);
    on<ToggleControlsVisibility>(_onToggleControlsVisibility);
    on<ShowControls>(_onShowControls);
    on<HideControls>(_onHideControls);
    on<HideSeekingIndicator>(_onHideSeekingIndicator);
    on<UpdatePosition>(_onUpdatePosition);
    on<UpdateDuration>(_onUpdateDuration);
    on<UpdatePlayingState>(_onUpdatePlayingState);
    on<UpdateBufferingState>(_onUpdateBufferingState);
    on<PlayerError>(_onPlayerError);
    on<DisposePlayer>(_onDisposePlayer);
    on<ToggleImmersiveMode>(_onToggleImmersiveMode);
    on<CastVideo>(_onCastVideo);
    on<UpdateCastState>(_onUpdateCastState);
  }

  bool _mediaItemAdded = false;

  bool get _isCastConnected =>
      state.castFramework.castContext.state.value == CastState.connected;

  void _saveWatchedProgress([int? overrideSeconds, bool notify = false]) {
    if (_movie == null) return;
    try {
      final sec = overrideSeconds ?? _latestPosition.inSeconds;
      final durSec = _lastKnownDurationSeconds > 0
          ? _lastKnownDurationSeconds
          : (state.duration.inSeconds > 0 ? state.duration.inSeconds : null);
      if (_movie!.isSeries &&
          _seasonIndex != null &&
          _episodeIndex != null &&
          _movie!.seasons != null &&
          _seasonIndex! < _movie!.seasons!.length &&
          _episodeIndex! < _movie!.seasons![_seasonIndex!].episodes.length) {
        final seasons = _movie!.seasons!;
        final currentSeason = seasons[_seasonIndex!];
        final currentEp = currentSeason.episodes[_episodeIndex!];
        SeasonModel? nextSeason;
        EpisodeModel? nextEp;
        if (notify &&
            durSec != null &&
            durSec > 120 &&
            sec > 0 &&
            (durSec - sec) <= 120) {
          if (_episodeIndex! + 1 < currentSeason.episodes.length) {
            nextSeason = currentSeason;
            nextEp = currentSeason.episodes[_episodeIndex! + 1];
          } else if (_seasonIndex! + 1 < seasons.length &&
              seasons[_seasonIndex! + 1].episodes.isNotEmpty) {
            nextSeason = seasons[_seasonIndex! + 1];
            nextEp = nextSeason.episodes.first;
          }
        }

        watchedService.watchEpisode(
          _movie!,
          currentSeason,
          currentEp,
          sec,
          totalDuration: durSec,
          notify: nextEp == null ? notify : false,
        );

        if (nextSeason != null && nextEp != null) {
          watchedService.watchEpisode(
            _movie!,
            nextSeason,
            nextEp,
            0,
            preserveZero: true,
            watchedAtOverride:
                DateTime.now().add(const Duration(milliseconds: 5)),
            notify: true,
          );
        }
      } else {
        watchedService.watchMovie(
          _movie!,
          sec,
          totalDuration: durSec,
          notify: notify,
        );
      }
    } catch (e) {
      debugPrint('Error saving watched progress: $e');
    }
  }

  @override
  Future<void> close() {
    try {
      _audioSession?.setActive(false);
    } catch (_) {}
    try {
      _mediaService.audioHandler.clearCallbacks();
      _mediaService.audioHandler.playbackState.add(PlaybackState(
        playing: false,
        processingState: AudioProcessingState.idle,
      ));
    } catch (_) {}
    _saveWatchedProgress(null, true);
    try {
      state.pipFramework.dispose();
    } catch (_) {}
    _disposeMediaKit();
    _hideControlsTimer?.cancel();
    _seekingTimer?.cancel();
    _seekCommitTimer?.cancel();
    _debounceHideControlsTimer?.cancel();
    _bufferingDebounceTimer?.cancel();
    _pendingSetupSafetyTimer?.cancel();
    _bufferingSafetyTimer?.cancel();
    _castStatusSubscription?.cancel();
    if (_castStateListener != null) {
      try {
        state.castFramework.castContext.state
            .removeListener(_castStateListener!);
      } catch (e) {
        debugPrint('Error removing cast state listener: $e');
      }
    }
    try {
      state.castFramework.castContext.sessionManager.remoteMediaClient
          .onProgressUpdated = null;
    } catch (_) {}
    return super.close();
  }

  Future<void> _initMediaKit() async {
    _player = Player(
      configuration: const PlayerConfiguration(
        bufferSize: 64 * 1024 * 1024,
      ),
    );

    _controller = VideoController(
      _player,
      configuration: const VideoControllerConfiguration(
        enableHardwareAcceleration: true,
      ),
    );

    try {
      final dynamic nativePlayer = _player.platform;
      await Future.wait<void>([
        nativePlayer.setProperty('audio-channels', 'stereo'),
        nativePlayer.setProperty('cache', 'yes'),
        nativePlayer.setProperty('cache-secs', '90'),
        nativePlayer.setProperty('demuxer-readahead-secs', '60'),
        nativePlayer.setProperty('demuxer-max-bytes', '67108864'),
        nativePlayer.setProperty('demuxer-max-back-bytes', '12582912'),
        nativePlayer.setProperty('cache-pause', 'yes'),
        nativePlayer.setProperty('cache-pause-initial', 'no'),
        nativePlayer.setProperty('cache-pause-wait', '3'),
        nativePlayer.setProperty('framedrop', 'vo'),
      ]);
    } catch (_) {}

    _positionSubscription = _player.stream.position.listen((position) {
      if (_isCastConnected || state.isCasting) return;
      if (_hasPendingSeek ||
          (_seekGuardUntil != null &&
              DateTime.now().isBefore(_seekGuardUntil!))) {
        return;
      }
      if (position.inMilliseconds > 0 &&
          state.isBuffering &&
          !_deferPlayUntilSetup &&
          _pendingAudioUrl == null &&
          _pendingInitialSeek == null &&
          !_player.state.buffering) {
        _bufferingDebounceTimer?.cancel();
        add(const UpdateBufferingState(isBuffering: false));
      }
      _latestPosition = position;
      final sec = position.inSeconds;
      if (sec != _lastEmittedSecond) {
        _lastEmittedSecond = sec;
        add(UpdatePosition(position: position));
      }
    });

    _durationSubscription = _player.stream.duration.listen((duration) {
      if (_isCastConnected || state.isCasting) return;
      if (duration.inSeconds > 0) {
        if (_pendingAudioUrl != null || _pendingInitialSeek != null) {
          _applyPendingMediaSetup(_openGeneration);
        }
        if (duration.inSeconds != state.duration.inSeconds) {
          add(UpdateDuration(duration: duration));
        }
      }
    });

    _tracksSubscription = _player.stream.tracks.listen((tracks) {
      if (_isCastConnected || state.isCasting) return;
      if ((_pendingAudioUrl != null || _pendingInitialSeek != null) &&
          tracks.video.any((t) => t.id != 'auto' && t.id != 'no')) {
        _applyPendingMediaSetup(_openGeneration);
      }
    });

    _errorSubscription = _player.stream.error.listen((error) {
      if (error.isNotEmpty) {
        debugPrint('[PlayerBloc] media_kit error: $error');
      }
    });

    _playingSubscription = _player.stream.playing.listen((playing) {
      if (_isCastConnected || state.isCasting) return;
      if (playing != state.isPlaying) {
        add(UpdatePlayingState(isPlaying: playing));
      }
    });

    _bufferingSubscription = _player.stream.buffering.listen((buffering) {
      if (_isCastConnected || state.isCasting) return;
      _bufferingDebounceTimer?.cancel();
      if (buffering) {
        _bufferingDebounceTimer = Timer(const Duration(milliseconds: 900), () {
          if (!isClosed && !state.isBuffering && !state.isCasting) {
            add(const UpdateBufferingState(isBuffering: true));
          }
        });
      } else {
        if (state.isBuffering) {
          add(const UpdateBufferingState(isBuffering: false));
        }
      }
    });

    _completedSubscription = _player.stream.completed.listen((completed) {
      if (!completed || _isCastConnected || state.isCasting) return;
      final durSec = _lastKnownDurationSeconds > 0
          ? _lastKnownDurationSeconds
          : state.duration.inSeconds;
      if (durSec > 0) {
        _latestPosition = Duration(seconds: durSec);
        _saveWatchedProgress(durSec, true);
      }
    });
  }

  void _disposeMediaKit() {
    try {
      _positionSubscription.cancel();
    } catch (_) {}
    try {
      _durationSubscription.cancel();
    } catch (_) {}
    try {
      _playingSubscription.cancel();
    } catch (_) {}
    try {
      _bufferingSubscription.cancel();
    } catch (_) {}
    try {
      _tracksSubscription.cancel();
    } catch (_) {}
    try {
      _errorSubscription.cancel();
    } catch (_) {}
    try {
      _completedSubscription.cancel();
    } catch (_) {}
    try {
      _player.dispose();
    } catch (_) {}
  }

  Future<void> _applyPendingMediaSetup(int gen) async {
    if (isClosed || gen != _openGeneration || _applyingMediaSetup) return;
    final audioUrl = _pendingAudioUrl;
    final initialSeek = _pendingInitialSeek;
    final shouldResumePlay = _deferPlayUntilSetup;
    if (audioUrl == null && initialSeek == null && !shouldResumePlay) return;

    _applyingMediaSetup = true;
    _pendingAudioUrl = null;
    _pendingInitialSeek = null;
    _pendingSetupSafetyTimer?.cancel();

    try {
      if (audioUrl != null && audioUrl.isNotEmpty) {
        debugPrint('[PlayerBloc] Attaching external audio: $audioUrl');
        await _player.setAudioTrack(
          AudioTrack.uri(
            audioUrl,
            title: 'Audio',
            language: 'pl',
          ),
        );
      }
      if (!isClosed && gen == _openGeneration && initialSeek != null) {
        debugPrint('[PlayerBloc] Deferred seek to ${initialSeek.inSeconds}s');
        await _player.seek(initialSeek);
      }
    } catch (e) {
      debugPrint('[PlayerBloc] Error in _applyPendingMediaSetup: $e');
    } finally {
      _applyingMediaSetup = false;
      if (shouldResumePlay && !isClosed && gen == _openGeneration) {
        _deferPlayUntilSetup = false;
        try {
          await _player.play();
        } catch (_) {}
        if (!isClosed) {
          add(const UpdatePlayingState(isPlaying: true));
          add(const UpdateBufferingState(isBuffering: false));
        }
      }
    }
  }

  void _attachCastListeners() {
    try {
      final sessionManager = state.castFramework.castContext.sessionManager;
      final rmc = sessionManager.remoteMediaClient;

      rmc.onProgressUpdated = (final progressMs, final durationMs) {
        if (isClosed) return;
        if (durationMs > 0) {
          final dur = Duration(milliseconds: durationMs);
          if ((dur.inSeconds - state.duration.inSeconds).abs() >= 1) {
            add(UpdateDuration(duration: dur));
          }
        }
        if (progressMs >= 0) {
          final pos = Duration(milliseconds: progressMs);
          _latestPosition = pos;
          if (pos.inSeconds != _lastEmittedSecond) {
            _lastEmittedSecond = pos.inSeconds;
            add(UpdatePosition(position: pos));
          }
        }
      };

      _castStatusSubscription ??= rmc.mediaStatusStream.listen((status) {
        if (isClosed) return;
        final streamDur = status.mediaInfo?.streamDuration;
        if (streamDur != null && streamDur > 0) {
          final dur = Duration(milliseconds: streamDur);
          if (dur.inSeconds != state.duration.inSeconds) {
            add(UpdateDuration(duration: dur));
          }
        }
        final ps = status.playerState;
        if (ps != null) {
          final idx = ps.index;
          // 2 = playing, 3 = paused, 4 = buffering, 5 = loading
          if (idx == 2 && !state.isPlaying) {
            add(const UpdatePlayingState(isPlaying: true));
            add(const UpdateBufferingState(isBuffering: false));
          } else if (idx == 3 && state.isPlaying) {
            add(const UpdatePlayingState(isPlaying: false));
            add(const UpdateBufferingState(isBuffering: false));
          } else if ((idx == 4 || idx == 5) && !state.isBuffering) {
            add(const UpdateBufferingState(isBuffering: true));
          }
        }
      });

      if (_castStateListener == null) {
        _castStateListener = () async {
          if (isClosed) return;
          final castState = state.castFramework.castContext.state.value;
          if (castState == CastState.connected) {
            String? deviceName;
            try {
              deviceName = await _castChannel.invokeMethod<String>('getDeviceName');
            } catch (_) {}
            if (!isClosed) {
              add(UpdateCastState(isCasting: true, deviceName: deviceName));
              if (state.selectedSource != null) {
                add(const CastVideo());
              }
            }
          } else if (castState == CastState.unconnected ||
              castState == CastState.unavailable) {
            if (!isClosed && state.isCasting) {
              add(const UpdateCastState(isCasting: false));
            }
          }
        };
        state.castFramework.castContext.state.addListener(_castStateListener!);
      }
    } catch (e) {
      debugPrint('Error initializing google cast listeners: $e');
    }
  }

  Future<void> _onUpdateCastState(
    UpdateCastState event,
    Emitter<PlayerState> emit,
  ) async {
    emit(state.copyWith(
      isCasting: event.isCasting,
      castDeviceName: event.deviceName,
      clearCastDeviceName: !event.isCasting,
    ));

    if (!event.isCasting &&
        !_localMediaOpened &&
        state.selectedSource != null &&
        !state.selectedSource!.host.contains('(Web)')) {
      try {
        _localMediaOpened = true;
        await _player.open(
          Media(
            state.selectedSource!.url,
            httpHeaders: state.selectedSource!.headers ?? {},
            start: _latestPosition,
          ),
          play: true,
        );
        emit(state.copyWith(
          isBuffering: false,
          isPlaying: true,
        ));
      } catch (e) {
        debugPrint('Error resuming local player after cast disconnect: $e');
      }
    }
  }

  Future<void> _onInitializePlayer(
    InitializePlayer event,
    Emitter<PlayerState> emit,
  ) async {
    _movie = event.movie;
    _seasonIndex = event.seasonIndex;
    _episodeIndex = event.episodeIndex;
    _initialSourceIndex = event.initialSourceIndex;

    await _initMediaKit();
    _attachCastListeners();

    const options = PipOptions(
      autoEnterEnabled: true,
      aspectRatioX: 16,
      aspectRatioY: 9,
      sourceRectHintLeft: 0,
      sourceRectHintTop: 0,
      sourceRectHintRight: 1080,
      sourceRectHintBottom: 720,
      sourceContentView: 0,
      contentView: 0,
      preferredContentWidth: 480,
      preferredContentHeight: 270,
      controlStyle: 2,
    );

    () async {
      try {
        await state.pipFramework.setup(options);
        await state.pipFramework
            .registerStateChangedObserver(PipStateChangedObserver(
          onPipStateChanged: (pipState, error) {
            switch (pipState) {
              case PipState.pipStateStarted:
                if (!isClosed) {
                  emit(state.copyWith(isOverlayVisible: false));
                }
                _hideControlsTimer?.cancel();
                break;
              default:
                break;
            }
          },
        ));
      } catch (_) {}
    }();

    emit(state.copyWith(
      isLoading: true,
      errorMessage: null,
    ));

    _mediaService.audioHandler.attachCallbacks(
      onPlay: () {
        if (!isClosed && !state.isPlaying) add(const PlayPause());
      },
      onPause: () {
        if (!isClosed && state.isPlaying) add(const PlayPause());
      },
      onSeek: (pos) {
        if (!isClosed && state.duration.inMilliseconds > 0) {
          add(SeekTo(
            position: (pos.inMilliseconds / state.duration.inMilliseconds)
                .clamp(0.0, 1.0),
          ));
        }
      },
      onFastForward: () {
        if (!isClosed) add(const SeekWithDirection(isForward: true));
      },
      onRewind: () {
        if (!isClosed) add(const SeekWithDirection(isForward: false));
      },
      onStop: () {
        if (!isClosed && state.isPlaying) add(const PlayPause());
      },
    );

    add(const LoadVideoSources());
  }

  Future<void> _onLoadVideoSources(
    LoadVideoSources event,
    Emitter<PlayerState> emit,
  ) async {
    if (_movie == null) return;

    emit(state.copyWith(
      isLoading: true,
      errorMessage: null,
    ));

    try {
      MovieDetailsModel movieDetails;

      if (_seasonIndex != null && _episodeIndex != null) {
        final combinedSeasons = _movie!.seasons;
        final targetSeason = (combinedSeasons != null &&
                _seasonIndex! < combinedSeasons.length)
            ? combinedSeasons[_seasonIndex!]
            : null;
        final targetEpisode = (targetSeason != null &&
                _episodeIndex! < targetSeason.episodes.length)
            ? targetSeason.episodes[_episodeIndex!]
            : null;

        final cachedSources = (targetSeason != null && targetEpisode != null)
            ? _videoSourceRepository.getCachedEpisodeSources(
                _movie!.title,
                targetSeason.number,
                targetEpisode.number,
              )
            : null;

        if (cachedSources != null && cachedSources.isNotEmpty) {
          movieDetails = _movie!.copyWith(directUrls: cachedSources);
        } else {
          final hostFutures = <Future<EpisodeModel?>>[];
          for (final service in _movie!.services) {
            final movieRepository = _movieRepositories[service.service];
            if (movieRepository == null) continue;
            final svcSeasons = service.seasons;
            if (svcSeasons == null || svcSeasons.isEmpty) continue;

            SeasonModel? season;
            if (targetSeason != null) {
              for (final s in svcSeasons) {
                if (s.number == targetSeason.number) {
                  season = s;
                  break;
                }
              }
            } else if (_seasonIndex! < svcSeasons.length) {
              season = svcSeasons[_seasonIndex!];
            }
            if (season == null || season.episodes.isEmpty) continue;

            EpisodeModel? episode;
            if (targetEpisode != null) {
              for (final e in season.episodes) {
                if (e.number == targetEpisode.number) {
                  episode = e;
                  break;
                }
              }
            } else if (_episodeIndex! < season.episodes.length) {
              episode = season.episodes[_episodeIndex!];
            }
            if (episode == null) continue;

            final targetEp = episode;
            final srcName = service.service.sourceLabel;
            if (targetEp.videoUrls != null && targetEp.videoUrls!.isNotEmpty) {
              final tagged = targetEp.videoUrls!
                  .map((l) => l.sourceName != null
                      ? l
                      : l.copyWith(sourceName: srcName))
                  .toList();
              hostFutures.add(Future.value(targetEp.copyWith(videoUrls: tagged)));
            } else {
              hostFutures.add(() async {
                try {
                  final episodeWithHosts =
                      await movieRepository.getEpisodeHosts(targetEp);
                  final tagged = (episodeWithHosts.videoUrls ??
                          const <HostLink>[])
                      .map((l) => l.sourceName != null
                          ? l
                          : l.copyWith(sourceName: srcName))
                      .toList();
                  return episodeWithHosts.copyWith(videoUrls: tagged);
                } catch (e) {
                  debugPrint(
                      'Error loading episode hosts (${service.service}): $e');
                  return null;
                }
              }());
            }
          }

          final episodes = (await Future.wait(hostFutures))
              .whereType<EpisodeModel>()
              .toList();

          final tempModel = MovieDetailsModel(
            services: [
              ServiceMovieDetailsModel(
                  service: SupportedService.values.first,
                  url: '',
                  title: '',
                  description: '',
                  imageUrl: '',
                  isSeries: true,
                  videoUrls:
                      episodes.expand((e) => e.videoUrls!).toList()),
            ],
            filmwebInfo: _movie!.filmwebInfo,
          );

          movieDetails = await _videoSourceRepository.scrapeVideoUrls(tempModel);
          if (targetSeason != null &&
              targetEpisode != null &&
              movieDetails.directUrls != null &&
              movieDetails.directUrls!.isNotEmpty) {
            _videoSourceRepository.cacheEpisodeSources(
              _movie!.title,
              targetSeason.number,
              targetEpisode.number,
              movieDetails.directUrls!,
            );
          }
        }
      } else {
        movieDetails = _movie!;
        if (movieDetails.directUrls == null ||
            movieDetails.directUrls!.isEmpty) {
          movieDetails = await _videoSourceRepository.scrapeVideoUrls(_movie!);
        }
      }

      if (movieDetails.directUrls != null &&
          movieDetails.directUrls!.isNotEmpty) {
        final sources =
            _settingsService.filterSourcesByQuality(movieDetails.directUrls!);
        final idx = (_initialSourceIndex != null &&
                _initialSourceIndex! >= 0 &&
                _initialSourceIndex! < sources.length)
            ? _initialSourceIndex!
            : 0;
        final selectedSource = sources[idx];

        emit(state.copyWith(
          videoSources: sources,
          selectedSource: selectedSource,
          isLoading: false,
        ));

        add(InitializeVideoPlayer(source: selectedSource));
      } else {
        emit(state.copyWith(
          isLoading: false,
          errorMessage: 'Nie znaleziono źródeł odtwarzania',
        ));
      }
    } catch (e) {
      emit(state.copyWith(
        isLoading: false,
        errorMessage: 'Wystąpił błąd: $e',
      ));
    }
  }

  Future<void> _onInitializeVideoPlayer(
    InitializeVideoPlayer event,
    Emitter<PlayerState> emit,
  ) async {
    emit(state.copyWith(
      selectedSource: event.source,
      displayState: 'Przygotowywanie odtwarzacza...',
      isBuffering: true,
    ));

    _attachCastListeners();

    try {
      if (_audioSession == null) {
        _audioSession = await AudioSession.instance;
        await _audioSession!.configure(const AudioSessionConfiguration.music());
      }
    } catch (e) {
      debugPrint('Error initializing audio session: $e');
    }

    try {
      final Map<String, String> headers = event.source.headers ?? {};

      int? watchedPosition;
      if (_seasonIndex != null && _episodeIndex != null) {
        final episode =
            _movie!.seasons![_seasonIndex!].episodes[_episodeIndex!];
        final watchedEpisode = watchedService.getByEpisode(_movie!, episode);
        watchedPosition = watchedEpisode?.watchedTime;
      } else {
        final watchedMovie = watchedService.getByMovie(_movie!);
        watchedPosition = watchedMovie?.watchedTime;
      }

      _lastKnownDurationSeconds = 0;
      if (watchedPosition != null && watchedPosition > 0) {
        _latestPosition = Duration(seconds: watchedPosition);
      }
      _saveWatchedProgress(watchedPosition ?? 0);

      debugPrint('[PlayerBloc] Opening media: ${event.source.url}');

      _bufferingSafetyTimer?.cancel();
      _bufferingSafetyTimer = Timer(const Duration(seconds: 6), () {
        if (!isClosed && state.isBuffering) {
          add(const UpdateBufferingState(isBuffering: false));
        }
      });

      if (event.source.host.contains('(Web)')) {
        _localMediaOpened = false;
        await _player.stop();
        emit(state.copyWith(
          isBuffering: false,
          isPlaying: true,
          selectedSource: event.source,
          displayState: '',
        ));
        return;
      }

      if (_isCastConnected) {
        _localMediaOpened = false;
        try {
          await _player.pause();
        } catch (_) {}
        String? deviceName;
        try {
          deviceName = await _castChannel.invokeMethod<String>('getDeviceName');
        } catch (_) {}
        emit(state.copyWith(
          isCasting: true,
          castDeviceName: deviceName,
          selectedSource: event.source,
          displayState: 'Przesyłanie na TV...',
        ));
        add(const CastVideo());
        return;
      }

      final openGen = ++_openGeneration;
      _pendingAudioUrl = null;
      _pendingInitialSeek = null;
      _applyingMediaSetup = false;
      _deferPlayUntilSetup = false;
      _pendingSetupSafetyTimer?.cancel();

      if (_localMediaOpened) {
        try {
          await _player.stop();
        } catch (_) {}
        _localMediaOpened = false;
      }

      if (isClosed || openGen != _openGeneration) return;

      final lowerUrl = event.source.url.toLowerCase();
      final isSegmented =
          lowerUrl.contains('.m3u8') || lowerUrl.contains('.mpd');
      final isCdaSegmented = lowerUrl.contains('cda.pl') && isSegmented;
      final pendingAudio = event.source.audioUrl?.trim();
      final hasExternalAudio = pendingAudio != null && pendingAudio.isNotEmpty;
      final resumeSec =
          (watchedPosition != null && watchedPosition > 0) ? watchedPosition : 0;

      try {
        final dynamic nativePlayer = _player.platform;
        if (isSegmented) {
          await nativePlayer.setProperty('stream-lavf-o', '');
        } else {
          await nativePlayer.setProperty(
            'stream-lavf-o',
            'reconnect=1,reconnect_streamed=1,reconnect_delay_max=2',
          );
        }
      } catch (_) {}

      if (isClosed || openGen != _openGeneration) return;

      _pendingAudioUrl = hasExternalAudio ? pendingAudio : null;
      _pendingInitialSeek =
          (resumeSec > 0 && (hasExternalAudio || isCdaSegmented))
              ? Duration(seconds: resumeSec)
              : null;
      final deferPlay = hasExternalAudio || _pendingInitialSeek != null;
      _deferPlayUntilSetup = deferPlay;

      _localMediaOpened = true;
      await _player.open(
        Media(
          event.source.url,
          httpHeaders: headers,
          start: (!hasExternalAudio && !isCdaSegmented && resumeSec > 0)
              ? Duration(seconds: resumeSec)
              : Duration.zero,
        ),
        play: !deferPlay,
      );

      if (!isClosed &&
          openGen == _openGeneration &&
          (_pendingAudioUrl != null || _pendingInitialSeek != null)) {
        if (_player.state.duration.inSeconds > 0 ||
            _player.state.tracks.video
                .any((t) => t.id != 'auto' && t.id != 'no')) {
          _applyPendingMediaSetup(openGen);
        } else {
          _pendingSetupSafetyTimer = Timer(const Duration(seconds: 4), () async {
            if (isClosed || openGen != _openGeneration || !_deferPlayUntilSetup) {
              return;
            }
            if (_pendingAudioUrl != null || _pendingInitialSeek != null) {
              await _applyPendingMediaSetup(openGen);
            } else {
              _deferPlayUntilSetup = false;
              try {
                await _player.play();
              } catch (_) {}
              if (!isClosed) {
                add(const UpdatePlayingState(isPlaying: true));
                add(const UpdateBufferingState(isBuffering: false));
              }
            }
          });
        }
      }

      emit(state.copyWith(
        isBuffering: _deferPlayUntilSetup || _player.state.buffering,
        isPlaying: !_deferPlayUntilSetup,
        isCasting: false,
        selectedSource: event.source,
        displayState: '',
      ));
    } catch (e) {
      emit(state.copyWith(
        isBuffering: false,
        errorMessage: 'Błąd inicjalizacji odtwarzacza: $e',
      ));
    }
  }

  Future<void> _onPlayPause(
    PlayPause event,
    Emitter<PlayerState> emit,
  ) async {
    if (state.isCasting || _isCastConnected) {
      final rmc = state.castFramework.castContext.sessionManager.remoteMediaClient;
      final nextPlaying = !state.isPlaying;
      try {
        if (nextPlaying) {
          rmc.play();
        } else {
          rmc.pause();
        }
      } catch (e) {
        debugPrint('Cast play/pause error: $e');
      }
      emit(state.copyWith(isPlaying: nextPlaying));
      _saveWatchedProgress();
      if (state.isOverlayVisible) {
        _resetHideControlsTimer();
      }
      return;
    }

    _audioSession?.setActive(!state.isPlaying);
    _player.playOrPause();
    _saveWatchedProgress();
    if (state.isOverlayVisible) {
      _resetHideControlsTimer();
    }
  }

  Future<void> _onSeekTo(
    SeekTo event,
    Emitter<PlayerState> emit,
  ) async {
    _seekCommitTimer?.cancel();
    _hasPendingSeek = false;
    _seekGuardUntil = DateTime.now().add(const Duration(milliseconds: 450));
    final position = Duration(
      milliseconds: (event.position * state.duration.inMilliseconds).round(),
    );
    _latestPosition = position;
    _lastEmittedSecond = position.inSeconds;

    if (state.isCasting || _isCastConnected) {
      try {
        await _castChannel.invokeMethod('seek', {
          'positionMs': position.inMilliseconds,
        });
      } catch (e) {
        debugPrint('Cast seek error: $e');
      }
      emit(state.copyWith(position: position));
      _saveWatchedProgress(position.inSeconds);
      return;
    }

    _player.seek(position);
    emit(state.copyWith(position: position));
    _saveWatchedProgress(position.inSeconds);
    _updateNotification();
  }

  Future<void> _onSeekWithDirection(
    SeekWithDirection event,
    Emitter<PlayerState> emit,
  ) async {
    final direction =
        event.isForward ? SeekDirection.forward : SeekDirection.backward;
    final int stackedSeconds =
        (state.isSeeking && state.seekDirection == direction)
            ? state.seekSeconds + 10
            : 10;

    int newPositionSeconds = _latestPosition.inSeconds;
    if (direction == SeekDirection.backward) {
      newPositionSeconds = max(0, newPositionSeconds - 10);
    } else {
      final maxDur = state.duration.inSeconds;
      newPositionSeconds = maxDur > 0
          ? min(newPositionSeconds + 10, maxDur)
          : newPositionSeconds + 10;
    }

    final newPos = Duration(seconds: newPositionSeconds);
    _latestPosition = newPos;
    _lastEmittedSecond = newPositionSeconds;
    _hasPendingSeek = true;
    _seekGuardUntil = DateTime.now().add(const Duration(milliseconds: 600));

    emit(state.copyWith(
      seekDirection: direction,
      isSeeking: true,
      seekSeconds: stackedSeconds,
      isOverlayVisible: event.hideOverlay ? false : state.isOverlayVisible,
      position: newPos,
    ));

    _seekingTimer?.cancel();
    _seekingTimer = Timer(const Duration(milliseconds: 800), () {
      if (!isClosed) add(const HideSeekingIndicator());
    });

    _seekCommitTimer?.cancel();
    _seekCommitTimer = Timer(const Duration(milliseconds: 180), () async {
      if (isClosed) return;
      _hasPendingSeek = false;
      _seekGuardUntil = DateTime.now().add(const Duration(milliseconds: 350));
      final targetPos = _latestPosition;
      if (state.isCasting || _isCastConnected) {
        try {
          await _castChannel.invokeMethod('seek', {
            'positionMs': targetPos.inMilliseconds,
          });
        } catch (e) {
          debugPrint('Cast seek error: $e');
        }
        _saveWatchedProgress(targetPos.inSeconds);
        return;
      }

      _player.seek(targetPos);
      _saveWatchedProgress(targetPos.inSeconds);
      _updateNotification();
    });
  }

  Future<void> _onChangeVideoSource(
    ChangeVideoSource event,
    Emitter<PlayerState> emit,
  ) async {
    emit(state.copyWith(selectedSource: event.source));
    add(InitializeVideoPlayer(source: event.source));
  }

  Future<void> _onToggleControlsVisibility(
    ToggleControlsVisibility event,
    Emitter<PlayerState> emit,
  ) async {
    if (state.isOverlayVisible) {
      emit(state.copyWith(isOverlayVisible: false));
      _hideControlsTimer?.cancel();
    } else {
      emit(state.copyWith(
        isOverlayVisible: true,
        position: _latestPosition,
      ));
      _resetHideControlsTimer();
    }
  }

  Future<void> _onShowControls(
    ShowControls event,
    Emitter<PlayerState> emit,
  ) async {
    if (!state.isOverlayVisible) {
      emit(state.copyWith(
        isOverlayVisible: true,
        position: _latestPosition,
      ));
    }
    _resetHideControlsTimer();
  }

  Future<void> _onHideControls(
    HideControls event,
    Emitter<PlayerState> emit,
  ) async {
    if (state.isOverlayVisible) {
      emit(state.copyWith(isOverlayVisible: false));
    }
  }

  Future<void> _onHideSeekingIndicator(
    HideSeekingIndicator event,
    Emitter<PlayerState> emit,
  ) async {
    emit(state.copyWith(isSeeking: false, seekSeconds: 0));
  }

  Future<void> _onUpdatePosition(
    UpdatePosition event,
    Emitter<PlayerState> emit,
  ) async {
    if (_hasPendingSeek ||
        (_seekGuardUntil != null &&
            DateTime.now().isBefore(_seekGuardUntil!))) {
      return;
    }
    _latestPosition = event.position;
    final curSec = event.position.inSeconds;
    if (curSec > 0 && (curSec - _lastSavedSecond).abs() >= 180) {
      _lastSavedSecond = curSec;
      _saveWatchedProgress(curSec);
    }
    if (state.isOverlayVisible) {
      emit(state.copyWith(position: event.position));
    }
  }

  Future<void> _onUpdateDuration(
    UpdateDuration event,
    Emitter<PlayerState> emit,
  ) async {
    emit(state.copyWith(duration: event.duration));
    if (event.duration.inSeconds == 0) {
      return;
    }
    final bool durationJustDiscovered = _lastKnownDurationSeconds == 0;
    _lastKnownDurationSeconds = event.duration.inSeconds;
    if (durationJustDiscovered) {
      _saveWatchedProgress(null, false);
    }

    if (!_mediaItemAdded && _movie != null) {
      _mediaItemAdded = true;
      final poster = MovieModel.normalizePosterUrl(_movie!.imageUrl);
      String subtitle = 'PureVideo';
      if (_movie!.isSeries &&
          _seasonIndex != null &&
          _episodeIndex != null &&
          _movie!.seasons != null &&
          _seasonIndex! < _movie!.seasons!.length &&
          _episodeIndex! < _movie!.seasons![_seasonIndex!].episodes.length) {
        final s = _movie!.seasons![_seasonIndex!];
        final e = s.episodes[_episodeIndex!];
        subtitle = e.title.trim().isNotEmpty
            ? 'S${s.number}:E${e.number} • ${e.title.trim()}'
            : 'Sezon ${s.number}, Odcinek ${e.number}';
      }
      _mediaService.audioHandler.add(MediaItem(
        id: '${_movie!.title}|$subtitle',
        title: _movie!.title,
        artist: subtitle,
        album: _movie!.title,
        artUri: poster.startsWith('http') ? Uri.tryParse(poster) : null,
        duration: state.duration,
      ));
      _updateNotification();
    }
  }

  Future<void> _onUpdatePlayingState(
    UpdatePlayingState event,
    Emitter<PlayerState> emit,
  ) async {
    emit(state.copyWith(isPlaying: event.isPlaying));
    _updateNotification();
  }

  Future<void> _onUpdateBufferingState(
    UpdateBufferingState event,
    Emitter<PlayerState> emit,
  ) async {
    if (event.isBuffering) {
      emit(state.copyWith(isBuffering: true));
    } else {
      emit(state.copyWith(
        isBuffering: false,
        displayState: '',
      ));
    }
  }

  Future<void> _onPlayerError(
    PlayerError event,
    Emitter<PlayerState> emit,
  ) async {
    emit(state.copyWith(
      isBuffering: false,
      errorMessage: event.message,
    ));
  }

  Future<void> _onDisposePlayer(
    DisposePlayer event,
    Emitter<PlayerState> emit,
  ) async {
    if (isClosed) return;
    try {
      _audioSession?.setActive(false);
    } catch (_) {}
    try {
      _mediaService.audioHandler.clearCallbacks();
      _mediaService.audioHandler.playbackState.add(PlaybackState(
        playing: false,
        processingState: AudioProcessingState.idle,
      ));
    } catch (_) {}
    _saveWatchedProgress(null, true);
    try {
      state.pipFramework.dispose();
    } catch (_) {}
    _disposeMediaKit();
    _hideControlsTimer?.cancel();
    _seekingTimer?.cancel();
    _seekCommitTimer?.cancel();
    _debounceHideControlsTimer?.cancel();
    _bufferingDebounceTimer?.cancel();
  }

  void _resetHideControlsTimer() {
    _debounceHideControlsTimer?.cancel();
    _bufferingDebounceTimer?.cancel();
    _debounceHideControlsTimer = Timer(const Duration(milliseconds: 500), () {
      _hideControlsTimer?.cancel();
      _hideControlsTimer = Timer(const Duration(seconds: 3), () {
        if (!isClosed && state.isPlaying) {
          add(const HideControls());
        }
      });
    });
  }

  Future<void> _onToggleImmersiveMode(
    ToggleImmersiveMode event,
    Emitter<PlayerState> emit,
  ) async {
    emit(state.copyWith(isImersive: !state.isImersive));
  }

  VideoController get controller => _controller;

  void setVolume(double normalizedVolume) {
    try {
      final vol = (normalizedVolume.clamp(0.0, 1.0)) * 100.0;
      _player.setVolume(vol);
    } catch (_) {}
  }

  Future<void> _onCastVideo(CastVideo event, Emitter<PlayerState> emit) async {
    if (!_isCastConnected) return;

    final source = state.selectedSource;
    if (source == null) {
      emit(state.copyWith(
        errorMessage: 'Nie wybrano źródła wideo do przesłania.',
      ));
      return;
    }

    if (source.host.contains('(Web)')) {
      emit(state.copyWith(
        errorMessage:
            'To źródło otwarto w trybie Web. Wybierz natywne źródło z listy (np. CDA, Byse, Rumble), aby przesłać na TV.',
      ));
      return;
    }

    try {
      await _player.pause();
    } catch (_) {}

    final castUrl = await _castProxyService.registerStream(
      url: source.url,
      headers: source.headers,
    );

    String? deviceName = state.castDeviceName;
    if (deviceName == null || deviceName.isEmpty) {
      try {
        deviceName = await _castChannel.invokeMethod<String>('getDeviceName');
      } catch (_) {}
    }

    final posterUrl = MovieModel.normalizePosterUrl(_movie?.imageUrl ?? '');
    final webImages = posterUrl.startsWith('http')
        ? <WebImage>[WebImage(url: posterUrl)]
        : <WebImage>[];

    final isHls = source.url.toLowerCase().contains('.m3u8');
    final durationMs =
        state.duration.inMilliseconds > 0 ? state.duration.inMilliseconds : -1;

    try {
      state.castFramework.castContext.sessionManager.remoteMediaClient.load(
        MediaLoadRequestData(
          currentTime: _latestPosition.inMilliseconds,
          shouldAutoplay: true,
          mediaInfo: MediaInfo(
            streamDuration: durationMs,
            streamType: StreamType.buffered,
            contentType: isHls ? 'application/x-mpegurl' : 'video/mp4',
            contentId: castUrl,
            customDataAsJson: '{}',
            mediaMetadata: MediaMetadata(
              mediaType: _movie?.isSeries == true
                  ? MediaType.tvShow
                  : MediaType.movie,
              strings: (_movie != null &&
                      _movie!.isSeries &&
                      _seasonIndex != null &&
                      _episodeIndex != null)
                  ? {
                      MediaMetadataKey.title.name: _movie!
                          .seasons![_seasonIndex!]
                          .episodes[_episodeIndex!]
                          .title,
                      MediaMetadataKey.subtitle.name: _movie!.title,
                    }
                  : {MediaMetadataKey.title.name: _movie?.title ?? 'PureVideo'},
              webImages: webImages,
            ),
          ),
        ),
      );

      emit(state.copyWith(
        isCasting: true,
        castDeviceName: deviceName,
        isBuffering: false,
        isPlaying: true,
        displayState: '',
      ));
    } catch (e) {
      debugPrint('Error loading media on Cast: $e');
      emit(state.copyWith(
        errorMessage: 'Nie udało się wysłać wideo na TV: $e',
      ));
    }
  }

  void _updateNotification() {
    try {
      _mediaService.audioHandler.playbackState.add(PlaybackState(
        controls: [
          MediaControl.rewind,
          if (state.isPlaying) MediaControl.pause else MediaControl.play,
          MediaControl.fastForward,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.play,
          MediaAction.pause,
          MediaAction.playPause,
          MediaAction.rewind,
          MediaAction.fastForward,
          MediaAction.stop,
        },
        androidCompactActionIndices: const [0, 1, 2],
        playing: state.isPlaying,
        updatePosition: _latestPosition,
        processingState: state.isBuffering
            ? AudioProcessingState.buffering
            : AudioProcessingState.ready,
        bufferedPosition: state.duration,
        speed: state.isPlaying ? 1.0 : 0.0,
      ));
    } catch (_) {}
  }
}

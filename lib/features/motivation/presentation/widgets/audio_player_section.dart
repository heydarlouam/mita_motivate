import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:mita_motivate/core/audio/local_audio_cache_service.dart';
import 'package:mita_motivate/core/catalog/catalog_cache_service.dart';
import 'package:mita_motivate/core/services/service_locator.dart';
import 'package:mita_motivate/core/notifications/notification_service.dart';
import 'package:mita_motivate/features/motivation/data/models/music_item_model.dart';
import 'package:mita_motivate/features/motivation/presentation/providers/user_activity_provider.dart';
import 'package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart';
import 'package:mita_motivate/core/theme/neumorphic_theme_data.dart';

/// Plays private audio. Playback progress is stored only on this device.
class AudioPlayerSection extends StatefulWidget {
  const AudioPlayerSection({
    super.key,
    required this.item,
    required this.activityProvider,
    required this.notificationService,
  });

  final MusicItemModel item;
  final UserActivityProvider activityProvider;
  final NotificationService notificationService;

  @override
  State<AudioPlayerSection> createState() => _AudioPlayerSectionState();
}

class _AudioPlayerSectionState extends State<AudioPlayerSection> {
  late final Player _player;
  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<Duration>? _durationSubscription;
  StreamSubscription<bool>? _playingSubscription;
  StreamSubscription<bool>? _completionSubscription;
  StreamSubscription<String>? _errorSubscription;

  Duration _position = Duration.zero;
  Duration? _duration;
  bool _loading = true;
  bool _seeking = false;
  String? _error;
  DateTime _lastProgressSave = DateTime.fromMillisecondsSinceEpoch(0);
  bool _completed = false;
  bool _hasPlayed = false;
  bool _isPlaying = false;
  Duration _resumePosition = Duration.zero;
  bool _resumeAppliedOnPlay = false;
  DateTime _lastNotificationUpdate = DateTime.fromMillisecondsSinceEpoch(0);
  bool _resourcesReleased = false;
  bool _playbackActionInProgress = false;
  Future<void>? _prepareTask;
  Future<void> _progressSaveQueue = Future<void>.value();
  late final LocalAudioCacheService _audioCache = LocalAudioCacheService();

  @override
  void initState() {
    super.initState();
    widget.notificationService.setNowPlayingActionHandler(_togglePlayback);
    widget.notificationService.setNowPlayingSeekHandler(
      (position) => _seek(position.inSeconds.toDouble()),
    );
    // Initialize the native media engine only when the audio player is opened.
    MediaKit.ensureInitialized();
    _player = Player();
    _positionSubscription = _player.stream.position.listen(_onPosition);
    _durationSubscription = _player.stream.duration.listen((duration) {
      if (duration > Duration.zero && mounted) {
        setState(() => _duration = duration);
      }
    });
    _playingSubscription = _player.stream.playing.listen((playing) {
      if (mounted) setState(() => _isPlaying = playing);
      _isPlaying = playing;
      if (_hasPlayed) {
        unawaited(widget.notificationService.showNowPlaying(
          itemId: widget.item.id,
          title: widget.item.title,
          isPlaying: playing,
          position: _position,
          duration: _duration ?? Duration.zero,
        ));
      }
    });
    _completionSubscription = _player.stream.completed.listen((completed) {
      if (!completed || _completed) return;
      _completed = true;
      _position = _duration ?? _position;
      _resumePosition = Duration.zero;
      _saveProgress(completed: true, force: true);
      if (mounted) setState(() {});
    });
    _errorSubscription = _player.stream.error.listen((message) {
      if (!mounted || message.isEmpty) return;
      setState(() {
        _loading = false;
        _error = 'پخش فایل صوتی با مشکل مواجه شد.';
      });
    });
    _prepareTask = _prepare();
  }

  Future<void> _prepare() async {
    try {
      var source = widget.item.source;
      if ((source == null || source.isEmpty) &&
          widget.item.audioObjectPath?.isNotEmpty == true) {
        debugPrint(
          '[MITA_AUDIO][PLAYER] resolving source; item=${widget.item.id}',
        );
        final resolved = await locator<CatalogCacheService>()
            .resolveAudioSource(widget.item);
        source = resolved.source;
      }
      if (!mounted) return;
      if (source == null || source.isEmpty) {
        setState(() {
          _loading = false;
          _error = 'فایل صوتی برای این محتوا در دسترس نیست.';
        });
        return;
      }

      final sourceKind = source.startsWith('http') ? 'stream' : 'local';
      debugPrint(
        '[MITA_AUDIO][PLAYER] open start; item=${widget.item.id}; '
        'source=$sourceKind',
      );
      await _player.open(Media(source), play: false);
      debugPrint(
        '[MITA_AUDIO][PLAYER] ready; item=${widget.item.id}; '
        'duration=${_player.state.duration.inSeconds}s',
      );
      final stateDuration = _player.state.duration;
      final duration = stateDuration > Duration.zero
          ? stateDuration
          : (widget.item.durationSec != null && widget.item.durationSec! > 0
              ? Duration(seconds: widget.item.durationSec!)
              : null);
      final progress = await widget.activityProvider.getPlaybackProgress(
        legacyContentId: widget.item.id,
      );
      final wasCompleted = progress?['completed'] == true;
      final savedSeconds =
          (progress?['position_seconds'] as num?)?.toInt() ?? 0;
      final maxSavedSeconds = duration?.inSeconds;
      final resumeSeconds = maxSavedSeconds == null
          ? savedSeconds
          : savedSeconds.clamp(0, maxSavedSeconds);
      final restoredPosition = wasCompleted
          ? Duration.zero
          : Duration(seconds: resumeSeconds);
      // Preserve the saved local position until the user starts playback.
      _resumePosition = restoredPosition;
      _resumeAppliedOnPlay = false;
      if (restoredPosition > Duration.zero) {
        await _player.seek(restoredPosition);
      }
      if (!mounted) return;
      setState(() {
        _duration = duration;
        _position = restoredPosition;
        _completed = wasCompleted;
        _loading = false;
      });
    } catch (error, stackTrace) {
      debugPrint(
        '[MITA_AUDIO][PLAYER] prepare failed; item=${widget.item.id}: $error',
      );
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'بارگذاری فایل صوتی انجام نشد. اتصال اینترنت را بررسی کنید.';
      });
    }
  }

  void _onPosition(Duration value) {
    if (!_seeking) {
      if (mounted) {
        setState(() => _position = value);
      } else {
        _position = value;
      }
    }
    if (_hasPlayed &&
        DateTime.now().difference(_lastNotificationUpdate) >=
            const Duration(seconds: 1)) {
      _lastNotificationUpdate = DateTime.now();
      unawaited(widget.notificationService.showNowPlaying(
        itemId: widget.item.id,
        title: widget.item.title,
        isPlaying: _isPlaying,
        position: value,
        duration: _duration ?? Duration.zero,
      ));
    }
    // Use elapsed wall-clock time rather than position delta: seeking backwards
    // must not prevent subsequent periodic progress saves.
    if (_hasPlayed &&
        _isPlaying &&
        DateTime.now().difference(_lastProgressSave) >=
            const Duration(seconds: 15)) {
      unawaited(_saveProgress(completed: false));
    }
  }

  Future<void> _saveProgress({
    required bool completed,
    bool force = false,
    Duration? positionOverride,
  }) {
    final now = DateTime.now();
    if (!force &&
        now.difference(_lastProgressSave) < const Duration(seconds: 15)) {
      return _progressSaveQueue;
    }

    _lastProgressSave = now;
    if (positionOverride != null) {
      _position = positionOverride;
    } else {
      final latestPosition = _player.state.position;
      if (latestPosition > Duration.zero || _position == Duration.zero) {
        _position = latestPosition;
      }
    }
    final positionSeconds = _position.inSeconds;
    // Serialize writes to the local store. Position ticks, seeks, completion,
    // pause and dispose can otherwise race and let an older write win.
    _progressSaveQueue = _progressSaveQueue
        .catchError((_) {})
        .then((_) => widget.activityProvider.savePlaybackProgress(
              legacyContentId: widget.item.id,
              positionSeconds: positionSeconds,
              completed: completed,
            ));
    return _progressSaveQueue;
  }

  Future<void> _togglePlayback() async {
    if (_loading || _error != null || _resourcesReleased || _playbackActionInProgress) return;
    _playbackActionInProgress = true;
    try {
      if (_isPlaying) {
        await _player.pause();
        _isPlaying = false;
        debugPrint('[MITA_AUDIO][PLAYER] pause; item=${widget.item.id}; '
            'position=${_player.state.position.inSeconds}s');
        // Read the native player's final position after pause so the local
        // resume point and the notification never lag behind the audio.
        _position = _player.state.position;
        _resumePosition = _position;
        await _saveProgress(
          completed: false,
          force: true,
          positionOverride: _position,
        );
        await widget.notificationService.showNowPlaying(
          itemId: widget.item.id,
          title: widget.item.title,
          isPlaying: false,
          position: _position,
          duration: _duration ?? Duration.zero,
        );
        // Keep the paused player and its notification action alive when the
        // item sheet has been dismissed. The notification can resume playback.
      } else {
        if (_completed) {
          await _player.seek(Duration.zero);
          _position = Duration.zero;
          _resumePosition = Duration.zero;
          _resumeAppliedOnPlay = true;
          _completed = false;
        } else if (!_resumeAppliedOnPlay &&
            _resumePosition > Duration.zero) {
          // Re-apply the restored seek immediately before the first play.
          // This covers Android backends that reset to zero during open().
          await _player.seek(_resumePosition);
          _position = _resumePosition;
          _resumeAppliedOnPlay = true;
        }
        await _player.play();
        _hasPlayed = true;
        debugPrint('[MITA_AUDIO][PLAYER] play; item=${widget.item.id}; '
            'position=${_position.inSeconds}s');
        final bucketId = widget.item.audioBucketId;
        final objectPath = widget.item.audioObjectPath;
        if (bucketId != null &&
            bucketId.isNotEmpty &&
            objectPath != null &&
            objectPath.isNotEmpty) {
          // Do not await the download: playback must remain responsive.
          unawaited(_audioCache.prefetchInBackground(
            bucketId: bucketId,
            objectPath: objectPath,
          ));
        }
        await widget.notificationService.showNowPlaying(
          itemId: widget.item.id,
          title: widget.item.title,
          isPlaying: true,
          position: _position,
          duration: _duration ?? Duration.zero,
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'پخش فایل صوتی با مشکل مواجه شد.';
        });
      }
    } finally {
      _playbackActionInProgress = false;
      // If the sheet was closed while playback was starting/pausing, finish
      // the native operation first and only then release the Player.
      if (!mounted && !_isPlaying) {
        await _releasePlayerResources();
      }
    }
  }

  Future<void> _seek(double seconds) async {
    final requestedSeconds = seconds
        .round()
        .clamp(0, _duration?.inSeconds ?? seconds.round())
        .toInt();
    final target = Duration(seconds: requestedSeconds);
    await _player.seek(target);
    _position = target;
    _resumePosition = target;
    _resumeAppliedOnPlay = true;
    _seeking = false;
    await _saveProgress(
      completed: false,
      force: true,
      positionOverride: target,
    );
    if (mounted) setState(() {});
  }

  String _format(Duration value) {
    final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    final hours = value.inHours;
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }

  Future<void> _releasePlayerResources() async {
    if (_resourcesReleased) return;
    _resourcesReleased = true;
    widget.notificationService.setNowPlayingActionHandler(null);
    widget.notificationService.setNowPlayingSeekHandler(null);
    // Do not dispose libmpv while open/seek/resume preparation is still in
    // flight. Its native callbacks must remain alive until the operation ends.
    try {
      await _prepareTask;
    } catch (_) {}
    await _positionSubscription?.cancel();
    await _durationSubscription?.cancel();
    await _playingSubscription?.cancel();
    await _completionSubscription?.cancel();
    await _errorSubscription?.cancel();
    await widget.notificationService.hideNowPlaying();
    await _player.dispose();
  }

  @override
  void dispose() {
    if (_hasPlayed) {
      unawaited(_saveProgress(completed: _completed, force: true));
    }

    if (_isPlaying || _playbackActionInProgress) {
      // Keep the Player alive while playing or while a native play/pause
      // operation is still in flight. The notification action releases it
      // after playback has actually paused.
    } else {
      unawaited(_releasePlayerResources());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final total = _duration ?? Duration.zero;
    final maxSeconds = total.inSeconds > 0 ? total.inSeconds.toDouble() : 1.0;
    final current = _position.inSeconds.clamp(0, maxSeconds.toInt()).toDouble();

    final playerContent = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.graphic_eq_rounded, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'پخش فایل صوتی',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (_loading)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: theme.textTheme.bodyMedium?.copyWith(color: colors.error),
            ),
            if (widget.item.source != null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _loading = true;
                      _error = null;
                    });
                    _prepareTask = _prepare();
                  },
                  icon: const Icon(Icons.refresh),
                  label: const Text('تلاش دوباره'),
                ),
              ),
          ] else ...[
            const SizedBox(height: 12),
            Slider(
              value: current,
              min: 0,
              max: maxSeconds,
              onChangeStart: (_) => _seeking = true,
              onChanged: _loading || _duration == null
                  ? null
                  : (value) => setState(
                        () => _position = Duration(seconds: value.round()),
                      ),
              onChangeEnd: _seek,
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(_format(_position), style: theme.textTheme.bodySmall),
                Text(
                  _duration == null ? '--:--' : _format(total),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Center(
              child: FilledButton.tonalIcon(
                onPressed: _loading ? null : _togglePlayback,
                icon: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  transitionBuilder: (child, animation) => ScaleTransition(
                    scale: animation,
                    child: FadeTransition(opacity: animation, child: child),
                  ),
                  child: Icon(
                    _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    key: ValueKey(_isPlaying),
                  ),
                ),
                label: Text(_isPlaying ? 'توقف موقت' : 'پخش'),
              ),
            ),
          ],
        ],
      );

    if (theme.extension<NeumorphicThemeData>() != null) {
      return NeumorphicSurface(
        radius: 20,
        depth: 8,
        padding: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: playerContent,
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.55)),
      ),
      child: playerContent,
    );
  }
}

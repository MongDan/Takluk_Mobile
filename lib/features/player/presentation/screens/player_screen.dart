import 'dart:async';
import 'dart:math';
import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:video_player/video_player.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/domain/models/video_model.dart';
import '../../../../core/domain/models/watch_history_model.dart';
import '../../../../core/security/screen_security.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/push_page_header.dart';
import '../../../../core/widgets/takluk_math_view.dart';
import '../../../../core/widgets/takluk_segmented_control.dart';
import '../../../../core/widgets/takluk_toast.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../home/data/progress_repository.dart';
import '../../../home/presentation/providers/home_provider.dart';
import '../../../progress/presentation/providers/progress_provider.dart';
import '../providers/player_provider.dart';

class PlayerScreen extends ConsumerStatefulWidget {
  final String videoId;

  const PlayerScreen({super.key, required this.videoId});

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen>
    with SingleTickerProviderStateMixin {
  VideoModel? _video;
  VideoPlaybackModel? _playback;
  bool _isLoading = true;
  String? _error;
  bool _isLocked = false;

  bool _isPlaying = true;
  double _currentPositionSec = 0;
  double _playbackSpeed = 1.0;
  Timer? _watermarkTimer;
  Timer? _heartbeatTimer;

  // Pemutar video sungguhan (Signed HLS Bunny.net).
  VideoPlayerController? _videoController;
  ChewieController? _chewieController;
  bool _playerInitializing = false;
  String? _playerError;
  int _lastSyncedSecond = -1;
  bool _completionSynced = false;
  Timer? _streamRefreshTimer;

  // Watermark position
  double _watermarkX = 0.2;
  double _watermarkY = 0.3;
  final Random _random = Random();

  // Screen protection state
  bool _isScreenCaptured = false;
  StreamSubscription<bool>? _captureSubscription;

  // Selected sub-tab: 0 = Bab, 1 = Catatan Rumus
  int _selectedTabIndex = 0;

  // Bookmark pop animation
  late AnimationController _bookmarkAnimCtrl;
  late Animation<double> _bookmarkScale;

  /// Video yang sudah selesai dimuat dari API.
  VideoModel get _currentVideo => _video!;

  @override
  void initState() {
    super.initState();

    // Initialize security
    ScreenSecurity.enableSecureMode();
    _captureSubscription =
        ScreenSecurity.onScreenCaptureChanged.listen((captured) {
      if (mounted) setState(() => _isScreenCaptured = captured);
    });

    // Bookmark animation
    _bookmarkAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _bookmarkScale = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.3), weight: 50),
      TweenSequenceItem(tween: Tween(begin: 1.3, end: 1.0), weight: 50),
    ]).animate(CurvedAnimation(parent: _bookmarkAnimCtrl, curve: Curves.easeInOut));

    _loadVideo();
  }

  /// Memuat metadata video (`/videos/:id`) dan Signed HLS URL (`/videos/:id/play`).
  Future<void> _loadVideo() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    // Pastikan tombol "Coba Lagi" benar-benar mengambil data baru.
    ref.invalidate(videoDetailProvider(widget.videoId));
    ref.invalidate(videoPlaybackProvider(widget.videoId));

    try {
      final detail =
          await ref.read(videoDetailProvider(widget.videoId).future);
      if (!mounted) return;

      final lastPosition =
          ref.read(progressRepositoryProvider).lastPositionOf(widget.videoId);
      setState(() {
        _video = detail;
        _currentPositionSec = lastPosition.toDouble();
        _isLoading = false;
      });

      try {
        final playback =
            await ref.read(videoPlaybackProvider(widget.videoId).future);
        if (!mounted) return;
        setState(() => _playback = playback);
        await _initPlayer(playback);
      } on ApiException catch (error) {
        if (!mounted) return;
        if (error.isPaymentRequired) {
          setState(() => _isLocked = true);
        } else {
          TaklukToast.show(context, error.message, isError: true);
        }
      }

      _startTimers();
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = 'Gagal memuat video. Coba lagi ya!';
      });
    }
  }

  void _skip(int deltaSec) {
    _seekTo(_currentPositionSec + deltaSec);
  }

  void _cycleSpeed() {
    const speeds = [1.0, 1.25, 1.5, 2.0];
    final nextIdx = (speeds.indexOf(_playbackSpeed) + 1) % speeds.length;
    final newSpeed = speeds[nextIdx];
    setState(() => _playbackSpeed = newSpeed);
    _videoController?.setPlaybackSpeed(newSpeed);
  }

  void _startTimers() {
    _watermarkTimer?.cancel();
    _heartbeatTimer?.cancel();

    // Watermark random position timer (every 4 seconds)
    _watermarkTimer =
        Timer.periodic(const Duration(seconds: AppConstants.watermarkIntervalSec), (_) {
      if (mounted) {
        setState(() {
          _watermarkX = 0.1 + _random.nextDouble() * 0.6;
          _watermarkY = 0.1 + _random.nextDouble() * 0.6;
        });
      }
    });

    // Progress sync heartbeat every 30 seconds
    _heartbeatTimer = Timer.periodic(
      const Duration(seconds: AppConstants.progressSyncIntervalSec),
      (_) => _syncProgress(),
    );
  }

  /// Memilih URL yang bisa diputar `video_player`/`chewie`.
  /// Prioritas: Signed HLS Bunny.net, lalu `embed_player_url` bila ternyata
  /// menunjuk langsung ke berkas media (embed iframe HTML tidak bisa diputar
  /// native di mobile).
  String? _resolvePlayableUrl(VideoPlaybackModel playback) {
    final hls = playback.hlsStreamUrl.trim();
    if (hls.isNotEmpty) return hls;

    final embed = playback.embedPlayerUrl.trim();
    if (embed.isNotEmpty &&
        (embed.contains('.m3u8') || embed.contains('.mp4'))) {
      return embed;
    }
    return null;
  }

  /// Inisialisasi `VideoPlayerController` + `ChewieController` dari Signed HLS
  /// URL. Dipanggil saat load pertama maupun saat token 2 jam di-refresh.
  Future<void> _initPlayer(VideoPlaybackModel playback) async {
    final url = _resolvePlayableUrl(playback);

    if (url == null) {
      if (!mounted) return;
      setState(() {
        _playerInitializing = false;
        _playerError =
            'Signed HLS Stream belum tersedia dari server. Coba muat ulang.';
      });
      return;
    }

    final previousVideo = _videoController;
    final previousChewie = _chewieController;

    if (mounted) {
      setState(() {
        _playerInitializing = true;
        _playerError = null;
      });
    }

    final controller = VideoPlayerController.networkUrl(Uri.parse(url));
    try {
      await controller.initialize();
      await controller.setPlaybackSpeed(_playbackSpeed);
      if (!mounted) {
        await controller.dispose();
        return;
      }

      final resumeAt = _currentPositionSec.floor();
      if (resumeAt > 0 && resumeAt < controller.value.duration.inSeconds) {
        await controller.seekTo(Duration(seconds: resumeAt));
      }
      controller.addListener(_onPlayerTick);

      final chewie = ChewieController(
        videoPlayerController: controller,
        autoPlay: true,
        looping: false,
        showControls: false,
        allowFullScreen: true,
        deviceOrientationsAfterFullScreen: DeviceOrientation.values,
        errorBuilder: (context, message) =>
            _buildPlayerErrorState(message, showRetry: true),
      );

      setState(() {
        _videoController = controller;
        _chewieController = chewie;
        _playerInitializing = false;
        _playerError = null;
        _isPlaying = true;
        _completionSynced = false;
      });

      _scheduleStreamRefresh(playback.expiresInSeconds);

      // Lepas listener lama segera, lalu dispose controller-nya SETELAH frame
      // berikutnya supaya widget Chewie lama sempat unmount dulu.
      if (previousVideo != null && previousVideo != controller) {
        previousVideo.removeListener(_onPlayerTick);
      }
      if (previousChewie != null || previousVideo != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          previousChewie?.dispose();
          if (previousVideo != null && previousVideo != controller) {
            await previousVideo.dispose();
          }
        });
      }
    } catch (error) {
      await controller.dispose();
      if (!mounted) return;
      setState(() {
        _playerInitializing = false;
        _playerError =
            'Gagal memuat stream video. Periksa koneksi lalu coba lagi.';
      });
      debugPrint('Gagal inisialisasi video player: $error');
    }
  }

  /// Sinkronisasi posisi & status putar dari controller ke UI.
  void _onPlayerTick() {
    final controller = _videoController;
    if (controller == null || !controller.value.isInitialized || !mounted) {
      return;
    }

    final position = controller.value.position.inMilliseconds / 1000.0;
    final duration = controller.value.duration;
    final isPlaying = controller.value.isPlaying;
    final second = position.floor();
    final finished = duration > Duration.zero &&
        controller.value.position >=
            duration - const Duration(milliseconds: 500);

    if (second != _lastSyncedSecond) {
      _lastSyncedSecond = second;
      setState(() {
        _currentPositionSec = position;
        _isPlaying = isPlaying;
      });
    } else if (_isPlaying != isPlaying) {
      setState(() => _isPlaying = isPlaying);
    }

    if (finished && !_completionSynced) {
      _completionSynced = true;
      _syncProgress(isCompleted: true);
    }
  }

  Future<void> _togglePlayPause() async {
    final controller = _videoController;
    if (controller == null || !controller.value.isInitialized) return;

    if (controller.value.isPlaying) {
      await controller.pause();
    } else {
      if (controller.value.duration > Duration.zero &&
          controller.value.position >= controller.value.duration) {
        await controller.seekTo(Duration.zero);
      }
      await controller.play();
    }
    if (mounted) setState(() => _isPlaying = controller.value.isPlaying);
  }

  Future<void> _seekTo(double seconds) async {
    final controller = _videoController;
    if (controller == null || !controller.value.isInitialized) {
      if (mounted) setState(() => _currentPositionSec = seconds);
      return;
    }
    await controller.seekTo(Duration(seconds: seconds.round()));
    if (mounted) setState(() => _currentPositionSec = seconds);
  }

  double get _totalDurationSec {
    final controllerDuration = _videoController?.value.duration.inSeconds ?? 0;
    if (controllerDuration > 0) return controllerDuration.toDouble();
    return (_video?.durationSeconds ?? 0).toDouble();
  }

  /// Refresh signed URL sebelum token Bunny.net (2 jam) kedaluwarsa.
  void _scheduleStreamRefresh(int expiresInSeconds) {
    _streamRefreshTimer?.cancel();
    if (expiresInSeconds <= 0) return;

    final margin =
        expiresInSeconds > 600 ? 300 : (expiresInSeconds * 0.2).floor();
    final effective =
        (expiresInSeconds - margin).clamp(30, expiresInSeconds).toInt();
    _streamRefreshTimer =
        Timer(Duration(seconds: effective), _refreshPlayback);
  }

  Future<void> _refreshPlayback() async {
    if (!mounted) return;
    setState(() {
      _playerInitializing = true;
      _playerError = null;
    });

    try {
      ref.invalidate(videoPlaybackProvider(widget.videoId));
      final playback =
          await ref.read(videoPlaybackProvider(widget.videoId).future);
      if (!mounted) return;
      setState(() => _playback = playback);
      await _initPlayer(playback);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _playerInitializing = false;
        _playerError = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _playerInitializing = false;
        _playerError = 'Gagal memuat ulang stream video.';
      });
    }
  }

  Future<void> _syncProgress({bool isCompleted = false}) async {
    final video = _video;
    if (video == null || video.durationSeconds <= 0) return;

    final completed = isCompleted ||
        (_currentPositionSec / video.durationSeconds >=
            AppConstants.completionThreshold);

    try {
      await ref.read(progressRepositoryProvider).sync(
            videoId: video.id,
            lastPositionSec: _currentPositionSec.toInt(),
            watchedDeltaSec: AppConstants.progressSyncIntervalSec,
          );
      ref.invalidate(continueWatchingProvider);
      if (completed && mounted) setState(() => _isPlaying = false);
    } on ApiException catch (error) {
      debugPrint('Gagal sync progres: ${error.message}');
    }
  }

  Future<void> _toggleBookmark() async {
    final video = _video;
    if (video == null) return;

    _bookmarkAnimCtrl.forward(from: 0);
    final bookmarks =
        ref.read(bookmarksProvider).valueOrNull ?? const <WatchHistoryModel>[];
    final newValue = !bookmarks.any((w) => w.videoId == video.id);

    try {
      await ref.read(progressRepositoryProvider).setBookmark(video.id, newValue);
      ref.invalidate(bookmarksProvider);
      ref.invalidate(continueWatchingProvider);
      if (mounted) {
        setState(() {});
        TaklukToast.show(
          context,
          newValue ? 'Disimpan ke Bookmark' : 'Dihapus dari Bookmark',
        );
      }
    } on ApiException catch (error) {
      if (mounted) TaklukToast.show(context, error.message, isError: true);
    }
  }

  @override
  void dispose() {
    unawaited(_syncProgress());
    _watermarkTimer?.cancel();
    _heartbeatTimer?.cancel();
    _streamRefreshTimer?.cancel();
    _captureSubscription?.cancel();
    _bookmarkAnimCtrl.dispose();
    _videoController?.removeListener(_onPlayerTick);
    _chewieController?.dispose();
    _videoController?.dispose();
    ScreenSecurity.disableSecureMode();
    super.dispose();
  }

  String _formatTime(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  /// Bagian dalam kotak 16:9 — memilih antara state terkunci, loading, error,
  /// atau video HLS sungguhan.
  Widget _buildVideoSurface(BuildContext context) {
    if (_isLocked) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              LucideIcons.lock,
              color: Colors.white.withOpacity(0.35),
              size: 40,
            ),
            const SizedBox(height: 10),
            Text(
              'Materi khusus pelanggan Takluk',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 12,
                color: Colors.white.withOpacity(0.6),
              ),
            ),
          ],
        ),
      );
    }

    if (_playerError != null) {
      return _buildPlayerErrorState(_playerError!);
    }

    if (_playerInitializing ||
        _videoController == null ||
        _chewieController == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              _currentVideo.courseSymbol ?? '∫',
              style: TextStyle(
                fontSize: 48,
                color: Colors.white.withOpacity(0.18),
                fontWeight: FontWeight.w300,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _playback == null
                  ? 'Menyiapkan Signed HLS Stream…'
                  : 'Streaming HLS Terenkripsi • aktif ${(_playback!.expiresInSeconds / 60).round()} menit',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 12,
                color: Colors.white.withOpacity(0.5),
              ),
            ),
          ],
        ),
      );
    }

    return Chewie(controller: _chewieController!);
  }

  Widget _buildPlayerErrorState(String message, {bool showRetry = true}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              LucideIcons.alertTriangle,
              color: TaklukColors.accent,
              size: 28,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 11,
                color: Colors.white.withOpacity(0.75),
              ),
            ),
            if (showRetry) ...[
              const SizedBox(height: 12),
              GestureDetector(
                onTap: _refreshPlayback,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.35),
                    borderRadius: BorderRadius.circular(50),
                    border: Border.all(color: Colors.white38),
                  ),
                  child: const Text(
                    'Muat Ulang Stream',
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final video = _video;

    if (_isLoading) {
      return Scaffold(
        backgroundColor: TaklukColors.bg,
        appBar: const PushPageHeader(title: 'Memuat Video'),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null || video == null) {
      return Scaffold(
        backgroundColor: TaklukColors.bg,
        appBar: const PushPageHeader(title: 'Materi Pembelajaran'),
        body: EmptyState(
          icon: LucideIcons.wifiOff,
          title: 'Gagal Memuat Video',
          subtitle: _error ?? 'Video tidak ditemukan.',
          actionLabel: 'Coba Lagi',
          onAction: _loadVideo,
        ),
      );
    }

    final bookmarks =
        ref.watch(bookmarksProvider).valueOrNull ?? const <WatchHistoryModel>[];
    final isBookmarked = bookmarks.any((w) => w.videoId == video.id);

    return Scaffold(
      backgroundColor: TaklukColors.bg,
      appBar: PushPageHeader(
        title: video.courseName ?? 'Materi Pembelajaran',
        actions: [
          IconButton(
            icon: Icon(
              _isScreenCaptured ? LucideIcons.shieldAlert : LucideIcons.shieldCheck,
              color: _isScreenCaptured ? TaklukColors.error : TaklukColors.primary,
            ),
            tooltip: 'Simulasi Keamanan Layar',
            onPressed: () {
              setState(() => _isScreenCaptured = !_isScreenCaptured);
              TaklukToast.show(
                context,
                _isScreenCaptured
                    ? 'Simulasi perekaman layar aktif (layar diblokir)'
                    : 'Proteksi layar aman (FLAG_SECURE)',
                isError: _isScreenCaptured,
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // 16:9 Video Player Box
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              children: [
                // Video Surface — diputar langsung dari Signed HLS Bunny.net
                Positioned.fill(
                  child: ColoredBox(
                    color: Colors.black,
                    child: _buildVideoSurface(context),
                  ),
                ),

                // DRM Protection Badge
                Positioned(
                  top: 12,
                  left: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.65),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.shield, color: TaklukColors.accent, size: 12),
                        SizedBox(width: 4),
                        Text(
                          'Dilindungi',
                          style: TextStyle(
                            fontFamily: 'Poppins',
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Dynamic Moving Watermark (Name • NIM • Email)
                Positioned(
                  left: MediaQuery.of(context).size.width * _watermarkX,
                  top: (MediaQuery.of(context).size.width * (9 / 16)) * _watermarkY,
                  child: IgnorePointer(
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 600),
                      opacity: 0.35,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '${user?.fullName ?? 'Aisyah Putri'} • ${user?.nim ?? '12250312345'} • ${user?.email ?? 'demo@takluk.id'}',
                          style: const TextStyle(
                            fontFamily: 'Poppins',
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // Black Screen Block when screen recording detected
                if (_isScreenCaptured)
                  Container(
                    color: Colors.black,
                    padding: const EdgeInsets.all(24),
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: const [
                          Icon(LucideIcons.shieldAlert, color: TaklukColors.error, size: 42),
                          SizedBox(height: 12),
                          Text(
                            'Perekaman Layar Terdeteksi & Diblokir',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: 'Poppins',
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(height: 6),
                          Text(
                            'Konten Takluk dilindungi hak cipta demi menjaga karya tutor.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: 'Poppins',
                              fontSize: 11,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                // Player Controls Overlay
                if (!_isScreenCaptured)
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(14, 20, 14, 8),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [
                            Colors.black.withOpacity(0.85),
                            Colors.transparent,
                          ],
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Progress Bar
                          SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                              trackHeight: 3,
                              activeTrackColor: TaklukColors.accent,
                              inactiveTrackColor: Colors.white30,
                              thumbColor: TaklukColors.accent,
                            ),
                            child: Slider(
                              value: _currentPositionSec
                                  .clamp(0, _totalDurationSec)
                                  .toDouble(),
                              min: 0,
                              max: _totalDurationSec <= 0 ? 1 : _totalDurationSec,
                              onChanged: (val) {
                                setState(() => _currentPositionSec = val);
                              },
                              onChangeEnd: _seekTo,
                            ),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  // Skip -10s
                                  GestureDetector(
                                    onTap: () => _skip(-10),
                                    child: const Icon(
                                      LucideIcons.rotateCcw,
                                      color: Colors.white,
                                      size: 17,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  // Play / Pause
                                  GestureDetector(
                                    onTap: _togglePlayPause,
                                    child: Icon(
                                      _isPlaying ? LucideIcons.pause : LucideIcons.play,
                                      color: Colors.white,
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  // Skip +10s
                                  GestureDetector(
                                    onTap: () => _skip(10),
                                    child: const Icon(
                                      LucideIcons.rotateCw,
                                      color: Colors.white,
                                      size: 17,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    '${_formatTime(_currentPositionSec.toInt())} / ${_formatTime(_totalDurationSec.toInt())}',
                                    style: const TextStyle(
                                      fontFamily: 'Poppins',
                                      fontSize: 11,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                              Row(
                                children: [
                                  GestureDetector(
                                    onTap: _cycleSpeed,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white24,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        '${_playbackSpeed}x',
                                        style: TextStyle(
                                          fontFamily: 'Poppins',
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white.withOpacity(0.9),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  GestureDetector(
                                    onTap: () =>
                                        _chewieController?.enterFullScreen(),
                                    child: const Icon(
                                      LucideIcons.maximize,
                                      color: Colors.white,
                                      size: 16,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Video Info & Interactive Actions
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        _currentVideo.title,
                        style: const TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: TaklukColors.ink,
                          height: 1.3,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    GestureDetector(
                      onTap: _toggleBookmark,
                      child: AnimatedBuilder(
                        animation: _bookmarkScale,
                        builder: (context, child) => Transform.scale(
                          scale: _bookmarkScale.value,
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: isBookmarked ? TaklukColors.tintWarm : TaklukColors.tint,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              isBookmarked ? LucideIcons.bookmarkMinus : LucideIcons.bookmark,
                              size: 20,
                              color: isBookmarked ? TaklukColors.accent : TaklukColors.primary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: TaklukColors.tint,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        _currentVideo.category.label,
                        style: const TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: TaklukColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Tutor: ${_currentVideo.tutorName ?? 'Asisten Lab'}',
                      style: const TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 12,
                        color: TaklukColors.muted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Tabs: Bab vs Catatan/Rumus
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: TaklukSegmentedControl(
              segments: const ['Daftar Bab', 'Catatan & Rumus'],
              selectedIndex: _selectedTabIndex,
              onChanged: (i) => setState(() => _selectedTabIndex = i),
            ),
          ),
          const SizedBox(height: 12),

          // Tab content
          Expanded(
            child: _selectedTabIndex == 0 ? _buildChaptersTab() : _buildNotesTab(),
          ),
        ],
      ),
    );
  }

  Widget _buildChaptersTab() {
    if (_currentVideo.chapters.isEmpty) {
      return const Center(
        child: Text(
          'Belum ada penanda bab untuk video ini',
          style: TextStyle(fontFamily: 'Poppins', fontSize: 13, color: TaklukColors.muted),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      itemCount: _currentVideo.chapters.length,
      itemBuilder: (context, index) {
        final chapter = _currentVideo.chapters[index];
        final isActive = _currentPositionSec >= chapter.startSecond &&
            (index == _currentVideo.chapters.length - 1 ||
                _currentPositionSec < _currentVideo.chapters[index + 1].startSecond);

        return GestureDetector(
          onTap: () {
            _seekTo(chapter.startSecond.toDouble());
            if (!_isPlaying) _togglePlayPause();
          },
          child: Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: isActive ? TaklukColors.tintWarm : TaklukColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isActive ? TaklukColors.accent.withOpacity(0.5) : TaklukColors.line,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  isActive ? LucideIcons.playCircle : LucideIcons.circle,
                  size: 18,
                  color: isActive ? TaklukColors.accent : TaklukColors.muted,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    chapter.title,
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 13,
                      fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                      color: isActive ? TaklukColors.ink : TaklukColors.ink,
                    ),
                  ),
                ),
                Text(
                  chapter.formattedStart,
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isActive ? TaklukColors.accent : TaklukColors.muted,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildNotesTab() {
    final markdown = _currentVideo.summaryMarkdown ?? '### Belum ada catatan\nCatatan dan ringkasan rumus akan segera ditambahkan oleh tutor.';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: TaklukColors.surface,
          borderRadius: TaklukRadius.cardBR,
          border: Border.all(color: TaklukColors.line),
        ),
        child: TaklukMathView(
          text: markdown,
          textStyle: const TextStyle(
            fontFamily: 'Poppins',
            fontSize: 13,
            color: TaklukColors.ink,
            height: 1.6,
          ),
        ),
      ),
    );
  }
}


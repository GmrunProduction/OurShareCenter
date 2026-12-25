import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../core/utils/file_helper.dart';

class MediaPlayerScreen extends StatefulWidget {
  final String fileUrl;
  final String fileName;
  final bool isAudio;

  const MediaPlayerScreen({
    super.key,
    required this.fileUrl,
    required this.fileName,
    this.isAudio = false,
  });

  @override
  State<MediaPlayerScreen> createState() => _MediaPlayerScreenState();
}

class _MediaPlayerScreenState extends State<MediaPlayerScreen> {
  late final VideoPlayerController _controller;
  bool _isInitialized = false;
  bool _isDownloading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.fileUrl));
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    try {
      await _controller.initialize();
      if (!mounted) return;
      setState(() => _isInitialized = true);
      await _controller.play();
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.toString());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _formatDuration(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (hours > 0) return '$hours:$minutes:$seconds';
    return '$minutes:$seconds';
  }

  Future<void> _download() async {
    setState(() => _isDownloading = true);
    try {
      await FileHelper.downloadOrOpenFile(
        context: context,
        url: widget.fileUrl,
        fileName: widget.fileName,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('ดาวน์โหลดไม่สำเร็จ: $e')));
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black87,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        leading: IconButton(
          tooltip: 'ย้อนกลับ',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          widget.fileName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white),
        ),
        actions: [
          IconButton(
            tooltip: 'ดาวน์โหลดไฟล์',
            onPressed: _isDownloading ? null : _download,
            icon: _isDownloading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.download_rounded),
          ),
        ],
      ),
      body: Center(
        child: _errorMessage != null
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      size: 56,
                      color: Colors.orangeAccent,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'ไม่สามารถเล่นไฟล์รูปแบบนี้ในแอปได้',
                      style: TextStyle(fontSize: 16, color: Colors.white),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _errorMessage!,
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                      textAlign: TextAlign.center,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: _isDownloading ? null : _download,
                      icon: const Icon(Icons.download_rounded),
                      label: const Text('ดาวน์โหลดไปเปิดด้วยแอปอื่น'),
                    ),
                  ],
                ),
              )
            : !_isInitialized
            ? const CircularProgressIndicator()
            : Column(
                children: [
                  Expanded(
                    child: Center(
                      child: widget.isAudio
                          ? Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(32),
                                  decoration: BoxDecoration(
                                    color: colors.primaryContainer.withValues(
                                      alpha: 0.25,
                                    ),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.audiotrack_rounded,
                                    size: 84,
                                    color: colors.primary,
                                  ),
                                ),
                                const SizedBox(height: 20),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                  ),
                                  child: Text(
                                    widget.fileName,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                              ],
                            )
                          : GestureDetector(
                              onTap: () {
                                if (_controller.value.isPlaying) {
                                  _controller.pause();
                                } else {
                                  _controller.play();
                                }
                              },
                              child: AspectRatio(
                                aspectRatio: _controller.value.aspectRatio == 0
                                    ? 16 / 9
                                    : _controller.value.aspectRatio,
                                child: VideoPlayer(_controller),
                              ),
                            ),
                    ),
                  ),
                  SafeArea(
                    top: false,
                    child: Container(
                      color: Colors.black87,
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                      child: ValueListenableBuilder<VideoPlayerValue>(
                        valueListenable: _controller,
                        builder: (context, value, _) {
                          final totalMs = value.duration.inMilliseconds
                              .toDouble();
                          final posMs = value.position.inMilliseconds
                              .toDouble()
                              .clamp(0.0, totalMs > 0 ? totalMs : 1.0);
                          final isMuted = value.volume == 0;

                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Slider(
                                value: posMs,
                                max: totalMs > 0 ? totalMs : 1.0,
                                onChanged: totalMs > 0
                                    ? (v) => _controller.seekTo(
                                        Duration(milliseconds: v.toInt()),
                                      )
                                    : null,
                              ),
                              Row(
                                children: [
                                  IconButton(
                                    color: Colors.white,
                                    icon: Icon(
                                      value.isPlaying
                                          ? Icons.pause_rounded
                                          : Icons.play_arrow_rounded,
                                      size: 30,
                                    ),
                                    onPressed: () {
                                      if (value.isPlaying) {
                                        _controller.pause();
                                      } else {
                                        _controller.play();
                                      }
                                    },
                                  ),
                                  Text(
                                    '${_formatDuration(value.position)} / ${_formatDuration(value.duration)}',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12,
                                    ),
                                  ),
                                  const Spacer(),
                                  IconButton(
                                    color: Colors.white,
                                    icon: Icon(
                                      isMuted
                                          ? Icons.volume_off_rounded
                                          : Icons.volume_up_rounded,
                                    ),
                                    onPressed: () => _controller.setVolume(
                                      isMuted ? 1.0 : 0.0,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

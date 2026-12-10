import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:just_audio/just_audio.dart';
import 'main.dart';
import 'api.dart';

/// Cinematic detail: artwork full-bleed, info + player over a bottom scrim.
class PaintingScreen extends StatefulWidget {
  final String paintingId;
  const PaintingScreen({super.key, required this.paintingId});

  @override
  State<PaintingScreen> createState() => _PaintingScreenState();
}

class _PaintingScreenState extends State<PaintingScreen> {
  final _player = AudioPlayer();
  Painting? _painting;
  String? _lang;
  Object? _error;
  bool _loading = true;
  bool _audioReady = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final p = await Api.painting(widget.paintingId);
      if (!mounted) return;
      setState(() {
        _painting = p;
        _lang = p.audio.isEmpty ? null : (p.trackFor(p.defaultLang)?.lang ?? p.defaultLang);
        _loading = false;
      });
      await _setAudio(p);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  Future<void> _setAudio(Painting p) async {
    if (_lang == null) return;
    final track = p.trackFor(_lang!);
    if (track == null) return;
    setState(() => _audioReady = false);
    try {
      await _player.setUrl(track.url);
      if (mounted) setState(() => _audioReady = true);
    } catch (_) {
      if (mounted) setState(() => _audioReady = false);
    }
  }

  Future<void> _changeLang(String lang) async {
    setState(() => _lang = lang);
    await _player.stop();
    await _setAudio(_painting!);
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          _backdrop(),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x00141414), Color(0x55141414), kCanvas],
                stops: [0.35, 0.7, 1.0],
              ),
            ),
          ),
          // back button
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Align(
                alignment: Alignment.topLeft,
                child: IconButton(
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0x99000000),
                  ),
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
            ),
          ),
          // info + player panel
          SafeArea(
            child: Align(
              alignment: Alignment.bottomLeft,
              child: _panel(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _backdrop() {
    if (_loading) return Container(color: kCanvas);
    if (_painting == null) return Container(color: kCanvasRaised);
    return CachedNetworkImage(
      imageUrl: _painting!.largeUrl,
      fit: BoxFit.contain,
      alignment: Alignment.topCenter,
      errorWidget: (_, __, ___) => Container(
        color: kCanvasRaised,
        child: const Center(
          child: Icon(Icons.broken_image, color: kTextDim, size: 64),
        ),
      ),
    );
  }

  Widget _panel() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: CircularProgressIndicator(),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Could not load this painting.',
                style: TextStyle(color: kText, fontSize: 18)),
            const SizedBox(height: 8),
            Text('$_error', style: const TextStyle(color: kTextDim)),
            const SizedBox(height: 16),
            FilledButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    }
    final p = _painting!;
    final lang = _lang ?? p.defaultLang;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(40, 0, 40, 32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              p.text(p.title, lang),
              style: TextStyle(
                fontSize: MediaQuery.of(context).size.width < 420 ? 30 : 40,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                height: 1.05,
                shadows: [Shadow(blurRadius: 16, color: Colors.black54)],
              ),
            ),
            if (p.text(p.description, lang).isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                p.text(p.description, lang),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: kText, fontSize: 15, height: 1.4),
              ),
            ],
            const SizedBox(height: 24),
            _languageRow(p),
            const SizedBox(height: 20),
            _playerControls(),
          ],
        ),
      ),
    );
  }

  Widget _languageRow(Painting p) {
    final langs = p.audio.map((t) => t.lang).toList();
    if (langs.isEmpty) {
      return const Text('No audio available.', style: TextStyle(color: kTextDim));
    }
    return Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Icon(Icons.record_voice_over, color: kTextDim, size: 20),
        const SizedBox(width: 4),
        for (final l in langs)
          ChoiceChip(
            label: Text(l.toUpperCase()),
            selected: _lang == l,
            onSelected: (_) => _changeLang(l),
            selectedColor: kAccent,
            labelStyle: TextStyle(
              color: _lang == l ? Colors.white : kTextDim,
              fontWeight: FontWeight.w600,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
              side: BorderSide(
                color: _lang == l ? kAccent : const Color(0xFF4D4D4D),
              ),
            ),
          ),
      ],
    );
  }

  Widget _playerControls() {
    final p = _painting!;
    if (p.audio.isEmpty) return const SizedBox.shrink();
    return Row(
      children: [
        StreamBuilder<PlayerState>(
          stream: _player.playerStateStream,
          builder: (_, snap) {
            final playing = snap.data?.playing ?? false;
            final processing = snap.data?.processingState;
            final busy = processing == ProcessingState.loading ||
                processing == ProcessingState.buffering;
            return IconButton.filled(
              iconSize: 34,
              style: IconButton.styleFrom(
                backgroundColor: kAccent,
                foregroundColor: Colors.white,
                minimumSize: const Size(64, 64),
              ),
              icon: busy
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2.5),
                    )
                  : Icon(playing ? Icons.pause : Icons.play_arrow),
              onPressed: _audioReady
                  ? () => playing ? _player.pause() : _player.play()
                  : null,
            );
          },
        ),
        const SizedBox(width: 20),
        Expanded(
          child: StreamBuilder<Duration>(
            stream: _player.positionStream,
            builder: (_, snap) {
              final pos = snap.data ?? Duration.zero;
              final dur = _player.duration ?? Duration.zero;
              return Column(
                children: [
                  Slider(
                    value: pos.inMilliseconds
                        .clamp(0, dur.inMilliseconds)
                        .toDouble(),
                    max: dur.inMilliseconds.clamp(1, 1 << 31).toDouble(),
                    onChanged: (v) =>
                        _player.seek(Duration(milliseconds: v.round())),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_fmt(pos),
                          style: const TextStyle(
                              color: kTextDim,
                              fontSize: 12,
                              fontFeatures: [
                                FontFeature.tabularFigures(),
                              ])),
                      Text(_fmt(dur),
                          style: const TextStyle(
                              color: kTextDim,
                              fontSize: 12,
                              fontFeatures: [
                                FontFeature.tabularFigures(),
                              ])),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

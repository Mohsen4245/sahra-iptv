import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'i18n.dart';
import 'api.dart' show isSafeStreamUrl;
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

class PlayerScreen extends StatefulWidget {
  final String url, title;
  final bool live;
  const PlayerScreen({super.key, required this.url, required this.title, this.live = false});

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  late final Player player = Player();
  late final VideoController controller = VideoController(player);
  bool show = true;
  Timer? hideTimer;
  String? error;
  StreamSubscription<String>? errSub;

  @override
  void initState() {
    super.initState();
    if (isSafeStreamUrl(widget.url)) player.open(Media(widget.url));
    player.stream.width.listen((w) {
      if ((w ?? 0) > 0 && error != null && mounted) setState(() => error = null);
    });
    errSub = player.stream.error.listen((e) {
      // mpv warnings (e.g. "can force seekable") are not failures: ignore them
      // while the picture is actually rendering.
      final rendering = (player.state.width ?? 0) > 0;
      if (e.contains('force-seekable') || rendering) return;
      if (mounted) setState(() => error = e);
    });
    _arm();
  }

  void _arm() {
    hideTimer?.cancel();
    hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && player.state.playing) setState(() => show = false);
    });
  }

  void _poke() {
    setState(() => show = true);
    _arm();
  }

  @override
  void dispose() {
    hideTimer?.cancel();
    errSub?.cancel();
    player.dispose();
    super.dispose();
  }

  String _fmt(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }

  void _seekBy(int sec) {
    final target = player.state.position + Duration(seconds: sec);
    player.seek(target < Duration.zero ? Duration.zero : target);
    _poke();
  }

  Widget _resChip() {
    return StreamBuilder<int?>(
      stream: player.stream.height,
      initialData: player.state.height,
      builder: (c, s) {
        final h = s.data ?? 0;
        if (h <= 0) return const SizedBox.shrink();
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xCC131627),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: const Color(0xFF2A2F4D)),
          ),
          child: Tx(h >= 2000 ? '4K' : '${h}p',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
        );
      },
    );
  }

  String qSel = 'auto';

  static const _levels = <(String, String, int, int)>[
    // key, label, min height, max height
    ('480', '480', 0, 600),
    ('720', '720', 601, 900),
    ('1080', '1080', 901, 1500),
    ('4k', '4K', 1501, 99999),
  ];

  VideoTrack? _trackFor(List<VideoTrack> vs, int lo, int hi) {
    VideoTrack? best;
    for (final t in vs) {
      final h = t.h ?? 0;
      if (h >= lo && h <= hi && (best == null || h > (best.h ?? 0))) best = t;
    }
    return best;
  }

  void _pick(String key, List<VideoTrack> vs) {
    if (key == 'auto') {
      player.setVideoTrack(VideoTrack.auto());
      setState(() => qSel = 'auto');
      _poke();
      return;
    }
    final lv = _levels.firstWhere((l) => l.$1 == key);
    final t = _trackFor(vs, lv.$3, lv.$4);
    if (t == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Tx('الجودة دي مش متاحة في المصدر ده'),
        duration: Duration(seconds: 2),
      ));
      return;
    }
    player.setVideoTrack(t);
    setState(() => qSel = key);
    _poke();
  }

  Widget _qBtn(String key, String label, bool avail, VoidCallback onTap) {
    final sel = qSel == key;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: sel ? const Color(0xFF7C6BFF) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Tx(label,
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: sel
                    ? Colors.white
                    : (avail ? Colors.white : const Color(0x66FFFFFF)))),
      ),
    );
  }

  Widget _qualityButton() {
    return StreamBuilder<Tracks>(
      stream: player.stream.tracks,
      initialData: player.state.tracks,
      builder: (c, s) {
        final vs = (s.data?.video ?? <VideoTrack>[])
            .where((t) => t.id != 'auto' && t.id != 'no' && (t.h ?? 0) > 0)
            .toList();
        return Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: const Color(0xCC131627),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFF2A2F4D)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            _qBtn('auto', 'تلقائي', true, () => _pick('auto', vs)),
            for (final l in _levels)
              _qBtn(l.$1, l.$2, _trackFor(vs, l.$3, l.$4) != null, () => _pick(l.$1, vs)),
          ]),
        );
      },
    );
  }

  Widget _seek() {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: StreamBuilder<Duration>(
        stream: player.stream.position,
        initialData: player.state.position,
        builder: (c, s) {
          final pos = s.data ?? Duration.zero;
          final dur = player.state.duration;
          final max = dur.inMilliseconds.toDouble();
          final val = max <= 0 ? 0.0 : pos.inMilliseconds.clamp(0, dur.inMilliseconds).toDouble();
          return Row(children: [
            Tx(_fmt(pos), style: const TextStyle(fontSize: 12)),
            Expanded(
              child: Slider(
                value: val,
                max: max <= 0 ? 1.0 : max,
                onChanged: (v) {
                  player.seek(Duration(milliseconds: v.round()));
                  _poke();
                },
              ),
            ),
            Tx(_fmt(dur), style: const TextStyle(fontSize: 12)),
          ]);
        },
      ),
    );
  }

  Widget _controls() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xCC000000), Color(0x00000000), Color(0xCC000000)],
          stops: [0, 0.5, 1],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(children: [
            IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () => Navigator.pop(context),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Tx(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
            ),
            if (widget.live)
              Container(
                margin: const EdgeInsetsDirectional.only(end: 8),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF5D6C),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: const Tx('LIVE',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
              ),
            _resChip(),
            const SizedBox(width: 8),
            _qualityButton(),
          ]),
          Column(mainAxisSize: MainAxisSize.min, children: [
            if (!widget.live) _seek(),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (!widget.live)
                IconButton(
                  iconSize: 32,
                  icon: const Icon(Icons.replay_10),
                  onPressed: () => _seekBy(-10),
                ),
              StreamBuilder<bool>(
                stream: player.stream.playing,
                initialData: player.state.playing,
                builder: (c, s) => IconButton(
                  iconSize: 48,
                  icon: Icon(s.data == true ? Icons.pause_circle : Icons.play_circle),
                  onPressed: () {
                    player.playOrPause();
                    _poke();
                  },
                ),
              ),
              if (!widget.live)
                IconButton(
                  iconSize: 32,
                  icon: const Icon(Icons.forward_10),
                  onPressed: () => _seekBy(10),
                ),
            ]),
          ]),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      onKeyEvent: (node, e) {
        if (e is! KeyDownEvent) return KeyEventResult.ignored;
        final k = e.logicalKey;
        if (k == LogicalKeyboardKey.select ||
            k == LogicalKeyboardKey.enter ||
            k == LogicalKeyboardKey.mediaPlayPause) {
          player.playOrPause();
          _poke();
          return KeyEventResult.handled;
        }
        if (!widget.live && k == LogicalKeyboardKey.arrowLeft) {
          _seekBy(-10);
          return KeyEventResult.handled;
        }
        if (!widget.live && k == LogicalKeyboardKey.arrowRight) {
          _seekBy(10);
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (show) {
              setState(() => show = false);
            } else {
              _poke();
            }
          },
          child: Stack(children: [
            Positioned.fill(
              child: Video(
                controller: controller,
                controls: NoVideoControls,
                fit: BoxFit.contain,
              ),
            ),
            if (error != null)
              Center(
                child: Tx(
                  'تعذّر تشغيل الفيديو. اتأكد من الاشتراك والإنترنت.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFFFF5D6C)),
                ),
              ),
            Positioned.fill(
              child: AnimatedOpacity(
                opacity: show ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: IgnorePointer(ignoring: !show, child: _controls()),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

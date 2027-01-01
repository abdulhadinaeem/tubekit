import 'package:flutter/material.dart';
import 'package:tubekit/tubekit.dart';

const videos = ['M7lc1UVf-VE', 'aqz-KE-bpKQ', 'jNQXAC9IVRw'];

void main() => runApp(
  MaterialApp(
    title: 'tubekit',
    theme: ThemeData(colorSchemeSeed: Colors.red),
    home: const Home(),
  ),
);

class Home extends StatelessWidget {
  const Home({super.key});

  @override
  Widget build(BuildContext context) {
    final pages = {
      "YouTube's controls": const PlayerPage(TubekitControls.youtube),
      'Controls below the video': const PlayerPage(TubekitControls.below),
      'Controls over the video': const PlayerPage(TubekitControls.overlay),
      'Playlist with chapters': const PlaylistPage(),
      'Floating player': const FloatingPage(),
      'List of videos': const ListPage(),
      'Feed': const FeedPage(),
    };
    return Scaffold(
      appBar: AppBar(title: const Text('tubekit')),
      body: ListView(
        children: [
          for (final MapEntry(:key, :value) in pages.entries)
            ListTile(
              title: Text(key),
              trailing: const Icon(Icons.chevron_right),
              onTap:
                  () => Navigator.of(
                    context,
                  ).push(MaterialPageRoute<void>(builder: (_) => value)),
            ),
        ],
      ),
    );
  }
}

/// One player with a link field, captions and the resume position.
class PlayerPage extends StatefulWidget {
  const PlayerPage(this.controls, {super.key});
  final TubekitControls controls;

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

final _resume = MemoryResumeStore();

class _PlayerPageState extends State<PlayerPage> {
  final _controller = TubekitController(
    source: TubekitSource.video(videos.first),
    options: const TubekitOptions(autoPlay: true, mute: true),
    resumeStore: _resume,
  );
  String? _inputError;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _open(String text) {
    final source = TubekitSource.tryParse(text);
    setState(() => _inputError = source == null ? 'Not a YouTube link' : null);
    if (source != null) _controller.load(source);
  }

  Future<void> _pickCaptions() async {
    final tracks = await _controller.captionTracks();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder:
          (context) => SimpleDialog(
            title: const Text('Captions'),
            children: [
              for (final (name, code) in [
                ('Off', null),
                for (final t in tracks) (t.name, t.languageCode),
              ])
                SimpleDialogOption(
                  child: Text(name),
                  onPressed: () {
                    _controller.setCaptions(code);
                    Navigator.pop(context);
                  },
                ),
            ],
          ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Player')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TubekitPlayer(
          controller: _controller,
          controls: widget.controls,
          borderRadius: BorderRadius.circular(16),
        ),
        const SizedBox(height: 16),
        ValueListenableBuilder(
          valueListenable: _controller,
          builder:
              (_, v, __) => Text(
                '${v.title}\n${v.author}\n${v.status.name}',
                style: Theme.of(context).textTheme.bodyLarge,
              ),
        ),
        const SizedBox(height: 16),
        TextField(
          decoration: InputDecoration(
            labelText: 'YouTube link',
            border: const OutlineInputBorder(),
            errorText: _inputError,
          ),
          onSubmitted: _open,
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton(
              onPressed: _controller.togglePlay,
              child: const Text('Play or pause'),
            ),
            OutlinedButton(
              onPressed: _pickCaptions,
              child: const Text('Captions'),
            ),
            OutlinedButton(
              onPressed: _controller.enterFullscreen,
              child: const Text('Fullscreen'),
            ),
            OutlinedButton(
              onPressed:
                  () => _controller.setSleepTimer(const Duration(minutes: 15)),
              child: const Text('Sleep in 15 minutes'),
            ),
          ],
        ),
      ],
    ),
  );
}

/// Your own list of videos in one player.
class PlaylistPage extends StatefulWidget {
  const PlaylistPage({super.key});

  @override
  State<PlaylistPage> createState() => _PlaylistPageState();
}

class _PlaylistPageState extends State<PlaylistPage> {
  final _controller = TubekitController(
    source: TubekitSource.video(videos.first),
  );
  late final _playlist = TubekitPlaylist(
    controller: _controller,
    items: [for (final v in videos) TubekitSource.video(v)],
    repeat: true,
  );

  @override
  void dispose() {
    _playlist.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Playlist'),
      actions: [
        IconButton(
          tooltip: 'Shuffle',
          icon: const Icon(Icons.shuffle),
          onPressed: _playlist.shuffle,
        ),
      ],
    ),
    body: ListenableBuilder(
      listenable: _playlist,
      builder:
          (_, __) => ListView(
            children: [
              TubekitPlayer(
                controller: _controller,
                controls: TubekitControls.below,
                config: TubekitControlsConfig(
                  playlist: _playlist,
                  chapters: [
                    if (_playlist.current?.videoId == videos.first)
                      ...TubekitChapter.parse(
                        '0:00 Hello\n5:00 Parameters\n12:00 Questions',
                      ),
                  ],
                ),
              ),
              for (final (i, item) in _playlist.items.indexed)
                ListTile(
                  selected: i == _playlist.index,
                  title: Text(item.videoId!),
                  onTap: () => _playlist.jumpTo(i),
                ),
            ],
          ),
    ),
  );
}

/// Scroll down while it plays.
class FloatingPage extends StatefulWidget {
  const FloatingPage({super.key});

  @override
  State<FloatingPage> createState() => _FloatingPageState();
}

class _FloatingPageState extends State<FloatingPage> {
  final _controller = TubekitController(
    source: TubekitSource.video(videos.first),
    options: const TubekitOptions(autoPlay: true, mute: true),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Floating player')),
    body: ListView(
      children: [
        TubekitPlayer(controller: _controller, floatWhenScrolledAway: true),
        for (var i = 1; i <= 40; i++) ListTile(title: Text('Comment $i')),
      ],
    ),
  );
}

/// Thumbnails that become players when tapped.
class ListPage extends StatelessWidget {
  const ListPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('List')),
    body: ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: 30,
      separatorBuilder: (_, __) => const SizedBox(height: 16),
      itemBuilder:
          (_, i) => TubekitLazyPlayer(
            source: TubekitSource.video(videos[i % videos.length]),
            borderRadius: BorderRadius.circular(16),
          ),
    ),
  );
}

/// Swipe up for the next video.
class FeedPage extends StatelessWidget {
  const FeedPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(title: const Text('Feed')),
    body: TubekitFeed(
      itemCount: 30,
      aspectRatio: 16 / 9,
      options: const TubekitOptions(mute: true, loop: true),
      sourceAt: (i) => TubekitSource.video(videos[i % videos.length]),
    ),
  );
}

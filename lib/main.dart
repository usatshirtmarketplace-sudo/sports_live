import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

void main() => runApp(const SportsLiveApp());

class Channel {
  final String name;
  final String category;
  final List<String> servers;

  const Channel({
    required this.name,
    required this.category,
    required this.servers,
  });
}

// এখানে এখন শুধু পাবলিক টেস্ট স্ট্রিম আছে।
// নিজের বৈধ/লাইসেন্স করা স্ট্রিম পেলে এই লিংকগুলো বদলে দিন।
const List<Channel> channels = [
  Channel(
    name: 'Demo Channel 1',
    category: 'Cricket',
    servers: [
      'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
      'https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8',
    ],
  ),
  Channel(
    name: 'Demo Channel 2',
    category: 'Football',
    servers: [
      'https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8',
      'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
    ],
  ),
  Channel(
    name: 'Demo Channel 3',
    category: 'Football',
    servers: [
      'https://demo.unified-streaming.com/k8s/features/stable/video/tears-of-steel/tears-of-steel.ism/.m3u8',
    ],
  ),
];

class SportsLiveApp extends StatelessWidget {
  const SportsLiveApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sports Live',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.green,
          brightness: Brightness.dark,
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _selected = 'All';

  @override
  Widget build(BuildContext context) {
    final categories = ['All', ...{for (final c in channels) c.category}];
    final visible = _selected == 'All'
        ? channels
        : channels.where((c) => c.category == _selected).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Sports Live')),
      body: Column(
        children: [
          SizedBox(
            height: 56,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              itemCount: categories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) => ChoiceChip(
                label: Text(categories[i]),
                selected: _selected == categories[i],
                onSelected: (_) => setState(() => _selected = categories[i]),
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: visible.length,
              itemBuilder: (_, i) {
                final ch = visible[i];
                return ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.live_tv)),
                  title: Text(ch.name),
                  subtitle: Text('${ch.category} • ${ch.servers.length} server'),
                  trailing: const Icon(Icons.play_arrow),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => PlayerScreen(channel: ch)),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class PlayerScreen extends StatefulWidget {
  final Channel channel;
  const PlayerScreen({super.key, required this.channel});

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  VideoPlayerController? _video;
  ChewieController? _chewie;
  int _server = 0;
  bool _loading = true;
  bool _switching = false;
  String? _error;

  int get _count => widget.channel.servers.length;

  @override
  void initState() {
    super.initState();
    _load(0);
  }

  Future<void> _releasePlayer() async {
    final oldChewie = _chewie;
    final oldVideo = _video;
    _chewie = null;
    _video = null;
    oldVideo?.removeListener(_onVideoUpdate);
    oldChewie?.dispose();
    await oldVideo?.dispose();
  }

  Future<void> _load(int index, {int tried = 0}) async {
    if (!mounted) return;
    setState(() {
      _server = index;
      _loading = true;
      _error = null;
    });
    await _releasePlayer();

    final controller = VideoPlayerController.networkUrl(
      Uri.parse(widget.channel.servers[index]),
    );

    try {
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      controller.addListener(_onVideoUpdate);
      _video = controller;
      _chewie = ChewieController(
        videoPlayerController: controller,
        autoPlay: true,
        isLive: true,
        allowFullScreen: true,
        allowMuting: true,
        allowPlaybackSpeedChanging: false,
        errorBuilder: (_, msg) => Center(child: Text('Error: $msg')),
      );
      _switching = false;
      setState(() => _loading = false);
    } catch (_) {
      await controller.dispose();
      if (!mounted) return;
      if (tried + 1 < _count) {
        _load((index + 1) % _count, tried: tried + 1);
      } else {
        _switching = false;
        setState(() {
          _loading = false;
          _error = 'কোনো সার্ভারই চালু হয়নি। ইন্টারনেট চেক করে আবার চেষ্টা করুন।';
        });
      }
    }
  }

  void _onVideoUpdate() {
    final v = _video;
    if (v == null || _switching) return;
    if (v.value.hasError && _count > 1) {
      _switching = true;
      _load((_server + 1) % _count, tried: 1);
    }
  }

  @override
  void dispose() {
    _video?.removeListener(_onVideoUpdate);
    _chewie?.dispose();
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.channel.name)),
      body: Column(
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: ColoredBox(
              color: Colors.black,
              child: _buildPlayerArea(),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'সার্ভার বদলান',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (int i = 0; i < _count; i++)
                  ChoiceChip(
                    label: Text('Server ${i + 1}'),
                    selected: _server == i,
                    onSelected: (_) => _load(i, tried: _count - 1),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlayerArea() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_error!, textAlign: TextAlign.center),
            ),
            FilledButton(
              onPressed: () => _load(0),
              child: const Text('আবার চেষ্টা করুন'),
            ),
          ],
        ),
      );
    }
    final c = _chewie;
    return c == null ? const SizedBox() : Chewie(controller: c);
  }
}

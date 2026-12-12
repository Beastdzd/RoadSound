import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.drivewave.app.channel.audio',
    androidNotificationChannelName: 'DriveWave Playback',
    androidNotificationOngoing: true,
  );
  runApp(const DriveWaveApp());
}

class DriveWaveApp extends StatelessWidget {
  const DriveWaveApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'DriveWave',
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0D0D0D),
        primaryColor: const Color(0xFFE53935),
      ),
      home: const PlayerHome(),
    );
  }
}

class PlayerHome extends StatefulWidget {
  const PlayerHome({super.key});

  @override
  State<PlayerHome> createState() => _PlayerHomeState();
}

class _PlayerHomeState extends State<PlayerHome> {
  final AudioPlayer _player = AudioPlayer();
  final YoutubeExplode _yt = YoutubeExplode();
  final TextEditingController _searchCtrl = TextEditingController();

  List> _results = [];
  List> _favorites = [];
  bool _loading = false;
  bool _showFavs = false;
  String _currentTitle = 'اختر أغنية للبدء';
  String _currentAuthor = 'DriveWave';
  String _currentId = '';

  @override
  void initState() {
    super.initState();
    _loadFavorites();
  }

  Future<void> _loadFavorites() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList('favs') ?? [];
    setState(() {
      _favorites = raw
          .map((e) => Map<String, String>.from(jsonDecode(e)))
          .toList();
    });
  }

  Future<void> _toggleFavorite(Map<String, String> item) async {
    final prefs = await SharedPreferences.getInstance();
    final exists = _favorites.any((e) => e['id'] == item['id']);
    setState(() {
      if (exists) {
        _favorites.removeWhere((e) => e['id'] == item['id']);
      } else {
        _favorites.insert(0, item);
      }
    });
    await prefs.setStringList(
      'favs',
      _favorites.map((e) => jsonEncode(e)).toList(),
    );
  }

  Future<void> _search(String query) async {
    if (query.trim().isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _showFavs = false;
    });
    try {
      final searchList = await _yt.search.search(query);
      final items = searchList.take(15).map((v) => {
            'id': v.id.value,
            'title': v.title,
            'author': v.author,
          }).toList();
      setState(() => _results = items);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ في البحث: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _playTrack(Map<String, String> track) async {
    setState(() {
      _loading = true;
      _currentTitle = track['title'] ?? '';
      _currentAuthor = track['author'] ?? '';
      _currentId = track['id'] ?? '';
    });
    try {
      final manifest = await _yt.videos.streamsClient.getManifest(_currentId);
      final audioInfo = manifest.audioOnly.sortByBitrate().first;
      final source = AudioSource.uri(
        audioInfo.url,
        tag: MediaItem(
          id: _currentId,
          title: _currentTitle,
          artist: _currentAuthor,
        ),
      );
      await _player.setAudioSource(source);
      await _player.play();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تشغيل المقطع، جرّب مقطعاً آخر')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _player.dispose();
    _yt.close();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeList = _showFavs ? _favorites : _results;

    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            Container(
              width: 280,
              color: const Color(0xFF161616),
              padding: const EdgeInsets.all(14),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'DriveWave',
                        style: TextStyle(
                          color: Color(0xFFE53935),
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _currentTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _currentAuthor,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.grey, fontSize: 14),
                      ),
                    ],
                  ),
                  if (_loading)
                    const LinearProgressIndicator(color: Color(0xFFE53935)),
                  StreamBuilder<PlayerState>(
                    stream: _player.playerStateStream,
                    builder: (context, snapshot) {
                      final playing = snapshot.data?.playing ?? false;
                      return Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          IconButton(
                            iconSize: 40,
                            icon: const Icon(Icons.replay_10),
                            onPressed: () => _player.seek(
                              _player.position - const Duration(seconds: 10),
                            ),
                          ),
                          CircleAvatar(
                            radius: 34,
                            backgroundColor: const Color(0xFFE53935),
                            child: IconButton(
                              iconSize: 42,
                              color: Colors.white,
                              icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                              onPressed: () =>
                                  playing ? _player.pause() : _player.play(),
                            ),
                          ),
                          IconButton(
                            iconSize: 40,
                            icon: const Icon(Icons.forward_10),
                            onPressed: () => _player.seek(
                              _player.position + const Duration(seconds: 10),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _showFavs
                            ? const Color(0xFFE53935)
                            : const Color(0xFF262626),
                      ),
                      icon: Icon(_showFavs ? Icons.search : Icons.favorite),
                      label: Text(
                        _showFavs ? 'العودة للبحث' : 'المفضلة (${_favorites.length})',
                        style: const TextStyle(fontSize: 16),
                      ),
                      onPressed: () => setState(() => _showFavs = !_showFavs),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: TextField(
                      controller: _searchCtrl,
                      textInputAction: TextInputAction.search,
                      onSubmitted: _search,
                      style: const TextStyle(fontSize: 17),
                      decoration: InputDecoration(
                        hintText: 'ابحث عن أغنية أو فنان...',
                        filled: true,
                        fillColor: const Color(0xFF1F1F1F),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.search, size: 28),
                          onPressed: () => _search(_searchCtrl.text),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: activeList.isEmpty
                        ? const Center(
                            child: Text(
                              'اكتب اسم الأغنية في الأعلى للبحث',
                              style: TextStyle(color: Colors.grey, fontSize: 16),
                            ),
                          )
                        : ListView.separated(
                            itemCount: activeList.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1, color: Color(0xFF222222)),
                            itemBuilder: (context, index) {
                              final item = activeList[index];
                              final isFav =
                                  _favorites.any((e) => e['id'] == item['id']);
                              return ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 6,
                                ),
                                title: Text(
                                  item['title'] ?? '',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 16),
                                ),
                                subtitle: Text(
                                  item['author'] ?? '',
                                  style: const TextStyle(color: Colors.grey),
                                ),
                                trailing: IconButton(
                                  icon: Icon(
                                    isFav ? Icons.favorite : Icons.favorite_border,
                                    color: isFav ? Colors.red : Colors.grey,
                                    size: 28,
                                  ),
                                  onPressed: () => _toggleFavorite(item),
                                ),
                                onTap: () => _playTrack(item),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

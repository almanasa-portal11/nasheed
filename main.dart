import 'dart:async';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'library.dart';

final player = AudioPlayer();
final store = LibraryStore();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.nasheed.player.channel.audio',
    androidNotificationChannelName: 'تشغيل الأناشيد',
    androidNotificationOngoing: true,
  );
  await store.load();
  runApp(const NasheedApp());
}

class NasheedApp extends StatelessWidget {
  const NasheedApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'مشغل الأناشيد',
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        builder: (c, w) => Directionality(textDirection: TextDirection.rtl, child: w!),
        theme: ThemeData(
          useMaterial3: true,
          colorSchemeSeed: const Color(0xFF1B7F5C),
          brightness: Brightness.dark,
        ),
        home: const HomePage(),
      );
}

String fmt(Duration d) {
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return d.inHours > 0 ? '${d.inHours}:$m:$s' : '$m:$s';
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Timer? _sleep;
  int? _sleepMin;

  Future<void> _play(List<Track> list, int i) async {
    await player.setAudioSources(
      list.map((t) => AudioSource.uri(Uri.file(t.path),
          tag: MediaItem(id: t.id, title: t.title, artist: t.artist))).toList(),
      initialIndex: i,
    );
    player.play();
  }

  void _setSleep(int? min) {
    _sleep?.cancel();
    setState(() => _sleepMin = min);
    if (min != null) {
      _sleep = Timer(Duration(minutes: min), () {
        player.pause();
        if (mounted) setState(() => _sleepMin = null);
      });
    }
  }

  void _speedDialog() => showModalBottomSheet(
        context: context,
        builder: (_) => StreamBuilder<double>(
          stream: player.speedStream,
          builder: (c, s) {
            final v = s.data ?? 1.0;
            return Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('السرعة: ${v.toStringAsFixed(2)}x'),
                Slider(value: v, min: 0.5, max: 2.0, divisions: 30, onChanged: player.setSpeed),
                Wrap(spacing: 8, children: [
                  for (final x in [0.75, 1.0, 1.25, 1.5, 2.0])
                    ActionChip(label: Text('${x}x'), onPressed: () => player.setSpeed(x)),
                ]),
              ]),
            );
          },
        ),
      );

  void _sleepDialog() => showModalBottomSheet(
        context: context,
        builder: (_) => ListView(shrinkWrap: true, children: [
          for (final m in [5, 15, 30, 45, 60])
            ListTile(title: Text('إيقاف بعد $m دقيقة'),
                onTap: () { _setSleep(m); Navigator.pop(context); }),
          ListTile(title: const Text('إلغاء المؤقت'),
              onTap: () { _setSleep(null); Navigator.pop(context); }),
        ]),
      );

  @override
  void dispose() { _sleep?.cancel(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final list = store.visible;
        return Scaffold(
          appBar: AppBar(
            title: const Text('مشغل الأناشيد'),
            actions: [
              IconButton(
                tooltip: 'المفضلة',
                icon: Icon(store.favoritesOnly ? Icons.favorite : Icons.favorite_border),
                onPressed: store.toggleFavoritesOnly,
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            icon: const Icon(Icons.add),
            label: const Text('إضافة ملفات'),
            onPressed: () async {
              final n = await store.addFromPicker();
              if (!context.mounted || n == 0) return;
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تمت إضافة $n ملف')));
            },
          ),
          body: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
              child: TextField(
                onChanged: store.setQuery,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search), hintText: 'بحث...',
                  border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(24))),
                  isDense: true,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(spacing: 8, children: [
                for (final e in {
                  LibFilter.nasheedOnly: 'بدون موسيقى',
                  LibFilter.musicOnly: 'موسيقى فقط',
                  LibFilter.all: 'الكل',
                }.entries)
                  ChoiceChip(
                    label: Text(e.value),
                    selected: store.filter == e.key,
                    onSelected: (_) => store.setFilter(e.key),
                  ),
              ]),
            ),
            Expanded(
              child: list.isEmpty
                  ? const Center(child: Text('لا توجد ملفات. اضغط "إضافة ملفات".'))
                  : ListView.builder(
                      itemCount: list.length,
                      itemBuilder: (c, i) {
                        final t = list[i];
                        return ListTile(
                          leading: Icon(t.hasMusic ? Icons.music_note : Icons.record_voice_over),
                          title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(t.artist.isEmpty ? (t.hasMusic ? 'فيها موسيقى' : 'نشيد') : t.artist),
                          onTap: () => _play(list, i),
                          trailing: PopupMenuButton<String>(
                            onSelected: (v) {
                              if (v == 'fav') store.toggleFav(t);
                              if (v == 'music') store.toggleMusic(t);
                              if (v == 'del') store.remove(t);
                            },
                            itemBuilder: (_) => [
                              PopupMenuItem(value: 'fav', child: Text(t.favorite ? 'إزالة من المفضلة' : 'إضافة للمفضلة')),
                              PopupMenuItem(value: 'music', child: Text(t.hasMusic ? 'تصنيف: بدون موسيقى' : 'تصنيف: فيها موسيقى')),
                              const PopupMenuItem(value: 'del', child: Text('حذف')),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            _buildPlayerBar(),
          ]),
        );
      },
    );
  }

  Widget _buildPlayerBar() {
    return StreamBuilder<SequenceState?>(
      stream: player.sequenceStateStream,
      builder: (context, snap) {
        final tag = snap.data?.currentSource?.tag;
        if (tag is! MediaItem) return const SizedBox.shrink();
        return Material(
          elevation: 8,
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(tag.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                StreamBuilder<Duration?>(
                  stream: player.durationStream,
                  builder: (c, d) {
                    final dur = d.data ?? Duration.zero;
                    return StreamBuilder<Duration>(
                      stream: player.positionStream,
                      builder: (c, p) {
                        final pos = p.data ?? Duration.zero;
                        final max = dur.inMilliseconds.toDouble();
                        return Row(children: [
                          Text(fmt(pos), style: const TextStyle(fontSize: 12)),
                          Expanded(
                            child: Slider(
                              value: pos.inMilliseconds.clamp(0, max <= 0 ? 1 : max).toDouble(),
                              max: max <= 0 ? 1 : max,
                              onChanged: (v) => player.seek(Duration(milliseconds: v.toInt())),
                            ),
                          ),
                          Text(fmt(dur), style: const TextStyle(fontSize: 12)),
                        ]);
                      },
                    );
                  },
                ),
                Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  StreamBuilder<bool>(
                    stream: player.shuffleModeEnabledStream,
                    builder: (c, s) => IconButton(
                      icon: Icon(Icons.shuffle, color: (s.data ?? false) ? Colors.greenAccent : null),
                      onPressed: () async {
                        final on = !(s.data ?? false);
                        if (on) await player.shuffle();
                        await player.setShuffleModeEnabled(on);
                      },
                    ),
                  ),
                  IconButton(iconSize: 30, icon: const Icon(Icons.skip_next), onPressed: player.seekToNext), // RTL: التالي يمين
                  IconButton(icon: const Icon(Icons.forward_10), onPressed: () => player.seek(player.position + const Duration(seconds: 10))),
                  StreamBuilder<PlayerState>(
                    stream: player.playerStateStream,
                    builder: (c, s) {
                      final playing = s.data?.playing ?? false;
                      return IconButton.filled(
                        iconSize: 36,
                        icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                        onPressed: playing ? player.pause : player.play,
                      );
                    },
                  ),
                  IconButton(icon: const Icon(Icons.replay_10), onPressed: () {
                    final p = player.position - const Duration(seconds: 10);
                    player.seek(p < Duration.zero ? Duration.zero : p);
                  }),
                  IconButton(iconSize: 30, icon: const Icon(Icons.skip_previous), onPressed: player.seekToPrevious),
                  StreamBuilder<LoopMode>(
                    stream: player.loopModeStream,
                    builder: (c, s) {
                      final m = s.data ?? LoopMode.off;
                      return IconButton(
                        icon: Icon(m == LoopMode.one ? Icons.repeat_one : Icons.repeat,
                            color: m == LoopMode.off ? null : Colors.greenAccent),
                        onPressed: () => player.setLoopMode(
                            LoopMode.values[(m.index + 1) % LoopMode.values.length]),
                      );
                    },
                  ),
                ]),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  TextButton.icon(onPressed: _speedDialog, icon: const Icon(Icons.speed), label: const Text('السرعة')),
                  TextButton.icon(
                    onPressed: _sleepDialog,
                    icon: const Icon(Icons.bedtime_outlined),
                    label: Text(_sleepMin == null ? 'مؤقت النوم' : '$_sleepMin د'),
                  ),
                ]),
              ]),
            ),
          ),
        );
      },
    );
  }
}

import 'dart:convert';
import 'dart:io';
import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Track {
  final String id, path;
  String title, artist;
  bool hasMusic; // true = فيها موسيقى/إيقاع
  bool favorite;
  Track({
    required this.id,
    required this.path,
    required this.title,
    this.artist = '',
    this.hasMusic = false,
    this.favorite = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id, 'path': path, 'title': title, 'artist': artist,
        'hasMusic': hasMusic, 'favorite': favorite,
      };
  factory Track.fromJson(Map<String, dynamic> j) => Track(
        id: j['id'], path: j['path'], title: j['title'],
        artist: j['artist'] ?? '', hasMusic: j['hasMusic'] ?? false,
        favorite: j['favorite'] ?? false,
      );
}

/// كاشف الموسيقى: يعتمد على الوسوم (Genre) واسم الملف.
/// لتحسين الدقة لاحقاً يمكن استبداله بنموذج تعلم آلي (مثل YAMNet عبر TFLite)
/// بتعديل الدالة detect فقط.
class MusicDetector {
  static const _clean = [
    'nasheed', 'anasheed', 'acapella', 'a cappella', 'vocals only',
    'نشيد', 'أناشيد', 'اناشيد', 'انشودة', 'أنشودة', 'بدون موسيقى', 'بدون ايقاع', 'بدون إيقاع',
  ];
  static const _music = [
    'music', 'instrumental', 'remix', 'beat', 'karaoke', 'موسيقى', 'موسيقي',
    'ريمكس', 'ايقاع', 'إيقاع', 'pop', 'rock', 'rap', 'hip hop', 'hip-hop',
    'electronic', 'dance', 'jazz', 'classical', 'metal', 'r&b', 'blues',
  ];

  static bool detect(String fileName, String? genre) {
    final text = '${fileName.toLowerCase()} ${(genre ?? '').toLowerCase()}';
    if (_clean.any(text.contains)) return false;
    return _music.any(text.contains);
  }
}

enum LibFilter { nasheedOnly, all, musicOnly }

class LibraryStore extends ChangeNotifier {
  final List<Track> tracks = [];
  LibFilter filter = LibFilter.nasheedOnly; // الافتراضي: بدون موسيقى
  String query = '';
  bool favoritesOnly = false;
  static const _key = 'tracks_v1';

  List<Track> get visible => tracks.where((t) {
        if (filter == LibFilter.nasheedOnly && t.hasMusic) return false;
        if (filter == LibFilter.musicOnly && !t.hasMusic) return false;
        if (favoritesOnly && !t.favorite) return false;
        if (query.isNotEmpty &&
            !('${t.title} ${t.artist}'.toLowerCase().contains(query.toLowerCase()))) {
          return false;
        }
        return true;
      }).toList();

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    if (raw != null) {
      tracks
        ..clear()
        ..addAll((jsonDecode(raw) as List).map((e) => Track.fromJson(e)));
      tracks.removeWhere((t) => !File(t.path).existsSync());
    }
    notifyListeners();
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(tracks.map((t) => t.toJson()).toList()));
    notifyListeners();
  }

  Future<int> addFromPicker() async {
    final res = await FilePicker.platform
        .pickFiles(type: FileType.audio, allowMultiple: true);
    if (res == null) return 0;
    final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/audio');
    await dir.create(recursive: true);
    var added = 0;
    for (final f in res.files) {
      if (f.path == null) continue;
      final id = '${DateTime.now().microsecondsSinceEpoch}_$added';
      final ext = f.path!.split('.').last;
      final dest = '${dir.path}/$id.$ext';
      await File(f.path!).copy(dest);
      var title = f.name.replaceAll(RegExp(r'\.[^.]+$'), '');
      var artist = '';
      String? genre;
      try {
        final m = readMetadata(File(dest), getImage: false);
        if ((m.title ?? '').isNotEmpty) title = m.title!;
        artist = m.artist ?? '';
        genre = m.genre;
      } catch (_) {}
      tracks.add(Track(
        id: id, path: dest, title: title, artist: artist,
        hasMusic: MusicDetector.detect(f.name, genre),
      ));
      added++;
    }
    await _save();
    return added;
  }

  Future<void> toggleMusic(Track t) async { t.hasMusic = !t.hasMusic; await _save(); }
  Future<void> toggleFav(Track t) async { t.favorite = !t.favorite; await _save(); }

  Future<void> remove(Track t) async {
    tracks.remove(t);
    try { await File(t.path).delete(); } catch (_) {}
    await _save();
  }

  void setFilter(LibFilter f) { filter = f; notifyListeners(); }
  void setQuery(String q) { query = q; notifyListeners(); }
  void toggleFavoritesOnly() { favoritesOnly = !favoritesOnly; notifyListeners(); }
}

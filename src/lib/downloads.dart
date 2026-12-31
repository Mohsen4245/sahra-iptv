import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart' show isSafeStreamUrl;

class DlItem {
  final String id, title, url, image;
  String status; // downloading | done | error
  int received, total;
  String path;
  DlItem({
    required this.id,
    required this.title,
    required this.url,
    this.image = '',
    this.status = 'downloading',
    this.received = 0,
    this.total = 0,
    this.path = '',
  });

  double get progress => total <= 0 ? 0 : (received / total).clamp(0, 1).toDouble();

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'url': url,
        'image': image,
        'status': status,
        'received': received,
        'total': total,
        'path': path,
      };

  factory DlItem.fromJson(Map<String, dynamic> j) => DlItem(
        id: '${j['id']}',
        title: '${j['title']}',
        url: '${j['url']}',
        image: '${j['image'] ?? ''}',
        status: '${j['status']}',
        received: (j['received'] as num?)?.toInt() ?? 0,
        total: (j['total'] as num?)?.toInt() ?? 0,
        path: '${j['path'] ?? ''}',
      );
}

/// Real offline downloads. Files live in the app's own storage
/// (no storage permission needed) and are removed when the app is uninstalled.
class Downloads extends ChangeNotifier {
  Downloads._();
  static final Downloads i = Downloads._();

  final List<DlItem> items = [];
  final Map<String, http.Client> _clients = {};
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    final p = await SharedPreferences.getInstance();
    final s = p.getString('downloads');
    if (s != null) {
      try {
        for (final j in jsonDecode(s) as List) {
          final d = DlItem.fromJson(j as Map<String, dynamic>);
          if (d.status == 'downloading') d.status = 'error'; // interrupted last time
          if (d.status == 'done' && !File(d.path).existsSync()) continue;
          items.add(d);
        }
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('downloads', jsonEncode(items.map((e) => e.toJson()).toList()));
  }

  DlItem? find(String id) {
    for (final d in items) {
      if (d.id == id) return d;
    }
    return null;
  }

  Future<void> start(String id, String title, String url, {String image = ''}) async {
    await load();
    final old = find(id);
    if (old != null && (old.status == 'downloading' || old.status == 'done')) return;
    if (old != null) items.remove(old);
    final d = DlItem(id: id, title: title, url: url, image: image);
    items.insert(0, d);
    notifyListeners();
    unawaited(_run(d));
  }

  Future<void> _run(DlItem d) async {
    final client = http.Client();
    _clients[d.id] = client;
    IOSink? sink;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final folder = Directory('${dir.path}/downloads');
      if (!folder.existsSync()) folder.createSync(recursive: true);
      var ext = 'mp4';
      final m = RegExp(r'\.([a-zA-Z0-9]{2,4})(?:\?|$)').firstMatch(d.url);
      if (m != null) ext = m.group(1)!.toLowerCase();
      if (ext == 'php' || ext == 'm3u8') ext = 'mp4';
      final safe = d.id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
      final file = File('${folder.path}/$safe.$ext');
      if (!isSafeStreamUrl(d.url) || !d.url.trim().startsWith('http')) {
        throw Exception('رابط التنزيل غير مدعوم');
      }
      final res = await client.send(http.Request('GET', Uri.parse(d.url)));
      if (res.statusCode >= 400) throw Exception('السيرفر رفض التنزيل (${res.statusCode})');
      d.total = res.contentLength ?? 0;
      sink = file.openWrite();
      var last = DateTime.now();
      await for (final chunk in res.stream) {
        sink.add(chunk);
        d.received += chunk.length;
        final now = DateTime.now();
        if (now.difference(last).inMilliseconds > 400) {
          last = now;
          notifyListeners();
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;
      d.path = file.path;
      d.status = 'done';
      if (d.total <= 0) d.total = d.received;
    } catch (_) {
      d.status = 'error';
      try {
        await sink?.close();
      } catch (_) {}
      try {
        // do not leave a half-written file taking up space
        final dir = await getApplicationDocumentsDirectory();
        final safe = d.id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
        for (final f in Directory('${dir.path}/downloads').listSync()) {
          if (f is File && f.uri.pathSegments.last.startsWith('$safe.')) f.deleteSync();
        }
      } catch (_) {}
    } finally {
      client.close();
      _clients.remove(d.id);
      notifyListeners();
      unawaited(_save());
    }
  }

  Future<void> remove(DlItem d) async {
    _clients.remove(d.id)?.close();
    items.remove(d);
    try {
      if (d.path.isNotEmpty) {
        final f = File(d.path);
        if (f.existsSync()) f.deleteSync();
      }
    } catch (_) {}
    notifyListeners();
    await _save();
  }

  int get usedBytes => items.where((e) => e.status == 'done').fold(0, (a, e) => a + e.total);
}

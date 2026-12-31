import 'dart:convert';
import 'dart:io' show HandshakeException;
import 'package:http/http.dart' as http;

/// Only network stream schemes are allowed. A hostile playlist must not be able
/// to make the player open local files (file://, content://) or other protocols.
bool isSafeStreamUrl(String u) {
  final x = Uri.tryParse(u.trim());
  if (x == null || !x.hasScheme) return false;
  const ok = {'http', 'https', 'rtmp', 'rtmps', 'rtsp', 'udp', 'rtp'};
  return ok.contains(x.scheme.toLowerCase());
}

String _s(dynamic v) => v == null ? '' : v.toString();

class Account {
  final String type; // 'xtream' | 'm3u'
  final String name, url, user, pass;
  const Account({
    required this.type,
    required this.name,
    required this.url,
    this.user = '',
    this.pass = '',
  });

  Map<String, dynamic> toJson() =>
      {'type': type, 'name': name, 'url': url, 'user': user, 'pass': pass};

  factory Account.fromJson(Map<String, dynamic> j) => Account(
        type: _s(j['type']),
        name: _s(j['name']),
        url: _s(j['url']),
        user: _s(j['user']),
        pass: _s(j['pass']),
      );
}

class Cat {
  final String id, name;
  const Cat(this.id, this.name);
}

class Item {
  final String id, name, cat, image, ext, url;
  const Item({
    required this.id,
    required this.name,
    required this.cat,
    this.image = '',
    this.ext = '',
    this.url = '',
  });
}

class Episode {
  final String id, title, url;
  final int season, num;
  const Episode({
    required this.id,
    required this.title,
    required this.url,
    required this.season,
    required this.num,
  });
}

class Library {
  final Account a;
  Library(this.a);

  List<Cat> liveCats = [], vodCats = [], serCats = [];
  List<Item> live = [], vod = [], series = [];

  late String _base = a.url.trim().replaceAll(RegExp(r'/+$'), '');

  String _swapScheme(String u) => u.startsWith('https://')
      ? 'http://${u.substring(8)}'
      : (u.startsWith('http://') ? 'https://${u.substring(7)}' : u);

  Future<http.Response> _get(Uri Function(String base) build) async {
    try {
      return await http.get(build(_base)).timeout(const Duration(seconds: 40));
    } on HandshakeException {
      // wrong http/https choice: retry with the other scheme and keep it
      final alt = _swapScheme(_base);
      final r = await http.get(build(alt)).timeout(const Duration(seconds: 40));
      _base = alt;
      return r;
    }
  }

  Future<dynamic> _api(String action, [Map<String, String> extra = const {}]) async {
    final q = <String, String>{'username': a.user, 'password': a.pass};
    if (action.isNotEmpty) q['action'] = action;
    q.addAll(extra);
    final r = await _get((b) =>
        Uri.parse('$b/player_api.php').replace(queryParameters: q));
    if (r.statusCode != 200) {
      throw Exception('رد السيرفر: ${r.statusCode}');
    }
    return jsonDecode(utf8.decode(r.bodyBytes));
  }

  /// Verifies the login. Throws an Exception with an Arabic message on failure.
  Future<void> check() async {
    if (a.type == 'm3u') {
      await _loadM3u();
      if (live.isEmpty) throw Exception('القائمة فاضية أو الرابط غلط');
      return;
    }
    final j = await _api('');
    final ui = (j is Map) ? j['user_info'] : null;
    if (ui is! Map || _s(ui['auth']) != '1') {
      throw Exception('اسم المستخدم أو كلمة السر غلط');
    }
    final st = _s(ui['status']);
    if (st.isNotEmpty && st != 'Active') {
      throw Exception('الاشتراك غير فعّال ($st)');
    }
  }

  Future<void> loadAll() async {
    if (a.type == 'm3u') {
      if (live.isEmpty) await _loadM3u();
      return;
    }
    Future<dynamic> safe(String action) =>
        _api(action).catchError((_) => <dynamic>[]);
    final r = await Future.wait<dynamic>([
      safe('get_live_categories'),
      safe('get_live_streams'),
      safe('get_vod_categories'),
      safe('get_vod_streams'),
      safe('get_series_categories'),
      safe('get_series'),
    ]);
    liveCats = _cats(r[0]);
    live = _items(r[1], 'stream_id', 'stream_icon', 'live');
    vodCats = _cats(r[2]);
    vod = _items(r[3], 'stream_id', 'stream_icon', 'vod');
    serCats = _cats(r[4]);
    series = _items(r[5], 'series_id', 'cover', 'series');
  }

  List<Cat> _cats(dynamic l) {
    if (l is! List) return <Cat>[];
    return l
        .whereType<Map>()
        .map<Cat>((e) => Cat(_s(e['category_id']), _s(e['category_name'])))
        .toList();
  }

  List<Item> _items(dynamic l, String idKey, String imgKey, String kind) {
    if (l is! List) return <Item>[];
    return l.whereType<Map>().map<Item>((e) {
      final id = _s(e[idKey]);
      final ext = _s(e['container_extension']);
      var url = '';
      if (kind == 'live') {
        url = '$_base/live/${a.user}/${a.pass}/$id.m3u8';
      } else if (kind == 'vod') {
        url = '$_base/movie/${a.user}/${a.pass}/$id.${ext.isEmpty ? 'mp4' : ext}';
      }
      return Item(
        id: id,
        name: _s(e['name']),
        cat: _s(e['category_id']),
        image: _s(e[imgKey]),
        ext: ext,
        url: url,
      );
    }).toList();
  }

  Future<List<Episode>> episodes(String seriesId) async {
    final j = await _api('get_series_info', {'series_id': seriesId});
    final eps = (j is Map) ? j['episodes'] : null;
    final out = <Episode>[];

    void add(dynamic e, String fallbackSeason) {
      if (e is! Map) return;
      final ext = _s(e['container_extension']);
      final id = _s(e['id']);
      out.add(Episode(
        id: id,
        title: _s(e['title']),
        season: int.tryParse(_s(e['season'])) ?? int.tryParse(fallbackSeason) ?? 1,
        num: int.tryParse(_s(e['episode_num'])) ?? 0,
        url: '$_base/series/${a.user}/${a.pass}/$id.${ext.isEmpty ? 'mp4' : ext}',
      ));
    }

    if (eps is Map) {
      eps.forEach((k, v) {
        if (v is List) {
          for (final e in v) {
            add(e, _s(k));
          }
        }
      });
    } else if (eps is List) {
      for (final v in eps) {
        if (v is List) {
          for (final e in v) {
            add(e, '1');
          }
        } else {
          add(v, '1');
        }
      }
    }
    return out;
  }

  Future<void> _loadM3u() async {
    if (!isSafeStreamUrl(a.url) || !a.url.trim().startsWith('http')) {
      throw Exception('رابط القائمة لازم يبدأ بـ http أو https');
    }
    final r = await http.get(Uri.parse(a.url.trim())).timeout(const Duration(seconds: 60));
    if (r.statusCode != 200) {
      throw Exception('رد السيرفر: ${r.statusCode}');
    }
    if (r.bodyBytes.length > 80 * 1024 * 1024) {
      throw Exception('القائمة كبيرة جداً');
    }
    final lines = const LineSplitter().convert(utf8.decode(r.bodyBytes, allowMalformed: true));
    final cats = <String, Cat>{};
    final items = <Item>[];
    var name = '', group = '', logo = '';
    for (final raw in lines) {
      final l = raw.trim();
      if (l.startsWith('#EXTINF')) {
        final c = l.indexOf(',');
        name = c >= 0 ? l.substring(c + 1).trim() : '';
        group = RegExp(r'group-title="([^"]*)"').firstMatch(l)?.group(1) ?? '';
        logo = RegExp(r'tvg-logo="([^"]*)"').firstMatch(l)?.group(1) ?? '';
      } else if (l.isNotEmpty && !l.startsWith('#')) {
        if (!isSafeStreamUrl(l)) {
          name = '';
          group = '';
          logo = '';
          continue;
        }
        final g = group.isEmpty ? 'عام' : group;
        cats.putIfAbsent(g, () => Cat(g, g));
        items.add(Item(
          id: '${items.length}',
          name: name.isEmpty ? l : name,
          cat: g,
          image: logo,
          url: l,
        ));
        name = '';
        group = '';
        logo = '';
      }
    }
    liveCats = cats.values.toList();
    live = items;
    vod = [];
    series = [];
    vodCats = [];
    serCats = [];
  }
}

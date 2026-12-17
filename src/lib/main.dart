import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'downloads.dart';
import 'player_screen.dart';

const cBg = Color(0xFF0B0D17);
const cPanel = Color(0xFF131627);
const cPanel2 = Color(0xFF1B1F36);
const cLine = Color(0xFF2A2F4D);
const cText = Color(0xFFF1F3F8);
const cMute = Color(0xFF8B95A7);
const cAccent = Color(0xFF7C6BFF);
const cAccent2 = Color(0xFF35D0FF);

const _grads = <List<Color>>[
  [Color(0xFF5B2A86), Color(0xFFE8505B)],
  [Color(0xFFC9741A), Color(0xFF3A1F0C)],
  [Color(0xFF0F4C75), Color(0xFF1B9AAA)],
  [Color(0xFF7A1F3D), Color(0xFFF08A5D)],
  [Color(0xFF2D4A3E), Color(0xFF9BC53D)],
  [Color(0xFF3C1D6E), Color(0xFF5EC2F0)],
];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  await SystemChrome.setPreferredOrientations(
      [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const NassarApp());
}

class NassarApp extends StatelessWidget {
  const NassarApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'سهرة IPTV',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: cBg,
        colorScheme: const ColorScheme.dark(
            primary: cAccent, secondary: cAccent2, surface: cPanel),
        focusColor: const Color(0x447C6BFF),
      ),
      builder: (c, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: const Boot(),
    );
  }
}


/// "سهرة IPTV" with the Arabic word lifted so it sits level with the Latin letters.
Widget brandName(double size, {Color color = cText}) {
  final st = TextStyle(fontSize: size, fontWeight: FontWeight.w800, color: color, height: 1.1);
  return Text.rich(TextSpan(children: [
    WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: Transform.translate(offset: Offset(0, -size * 0.14), child: Text('سهرة', style: st)),
    ),
    TextSpan(text: ' IPTV', style: st),
  ]));
}

// ───────────────────────── helpers ─────────────────────────

Widget artBox(String name) {
  final g = _grads[name.hashCode.abs() % _grads.length];
  return Container(
    decoration: BoxDecoration(
      gradient: LinearGradient(
          begin: Alignment.topRight, end: Alignment.bottomLeft, colors: g),
    ),
    alignment: Alignment.bottomRight,
    padding: const EdgeInsets.all(8),
    child: Text(name,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
  );
}

Widget artImage(String url, String name) {
  if (!url.startsWith('http')) return artBox(name);
  return Image.network(
    url,
    fit: BoxFit.cover,
    width: double.infinity,
    height: double.infinity,
    cacheWidth: 300,
    errorBuilder: (c, e, s) => artBox(name),
  );
}

String friendly(Object e) {
  final m = e.toString();
  if (m.startsWith('Exception: ')) return m.substring(11);
  if (m.contains('SocketException') ||
      m.contains('Failed host lookup') ||
      m.contains('TimeoutException') ||
      m.contains('ClientException')) {
    return 'تعذّر الوصول للسيرفر. اتأكد من العنوان ومن الإنترنت.';
  }
  if (m.contains('FormatException')) {
    return 'السيرفر رد بشكل مش مفهوم. اتأكد من العنوان والمنفذ.';
  }
  return m;
}

// ───────────────────────── boot / storage ─────────────────────────

class _BrandBig extends StatelessWidget {
  const _BrandBig();
  @override
  Widget build(BuildContext c) => brandName(44);
}

class Boot extends StatefulWidget {
  const Boot({super.key});
  @override
  State<Boot> createState() => _BootState();
}

class _BootState extends State<Boot> {
  Account? acc;
  bool ready = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final s = p.getString('acc');
    if (s != null) {
      try {
        acc = Account.fromJson(jsonDecode(s) as Map<String, dynamic>);
      } catch (_) {}
    }
    if (mounted) setState(() => ready = true);
  }

  Future<void> _save(Account? a) async {
    final p = await SharedPreferences.getInstance();
    if (a == null) {
      await p.remove('acc');
    } else {
      await p.setString('acc', jsonEncode(a.toJson()));
    }
    if (mounted) setState(() => acc = a);
  }

  @override
  Widget build(BuildContext context) {
    if (!ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (acc == null) return SetupScreen(onDone: _save);
    return Shell(
      key: ValueKey('${acc!.url}|${acc!.user}'),
      account: acc!,
      onReset: () => _save(null),
    );
  }
}

// ───────────────────────── setup ─────────────────────────

class SetupScreen extends StatefulWidget {
  final void Function(Account) onDone;
  const SetupScreen({super.key, required this.onDone});
  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  String type = 'xtream';
  final name = TextEditingController();
  final url = TextEditingController();
  final user = TextEditingController();
  final pass = TextEditingController();
  bool busy = false;
  String? err;

  @override
  void dispose() {
    name.dispose();
    url.dispose();
    user.dispose();
    pass.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final u = url.text.trim();
    if (!u.startsWith('http://') && !u.startsWith('https://')) {
      setState(() => err = 'العنوان لازم يبدأ بـ http:// أو https://');
      return;
    }
    if (type == 'xtream' && (user.text.trim().isEmpty || pass.text.isEmpty)) {
      setState(() => err = 'اكتب اسم المستخدم وكلمة السر');
      return;
    }
    setState(() {
      busy = true;
      err = null;
    });
    final acc = Account(
      type: type,
      name: name.text.trim().isEmpty ? 'سيرفري' : name.text.trim(),
      url: u,
      user: user.text.trim(),
      pass: pass.text,
    );
    try {
      await Library(acc).check();
      widget.onDone(acc);
    } catch (e) {
      if (mounted) setState(() => err = friendly(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  InputDecoration _dec(String label) => InputDecoration(
        labelText: label,
        filled: true,
        fillColor: cPanel2,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
        isDense: true,
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(children: [
        Expanded(
          flex: 4,
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color(0xFF2A1B7A), Color(0xFF6A4BFF), Color(0xFF35D0FF)],
              ),
            ),
            padding: const EdgeInsets.all(28),
            alignment: Alignment.centerRight,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _BrandBig(),
                const SizedBox(height: 6),
                const Text('اربط سيرفرك من أول مرة، وكله من هنا.',
                    style: TextStyle(fontSize: 14, color: Color(0xCCFFFFFF))),
              ],
            ),
          ),
        ),
        Expanded(
          flex: 6,
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('إعداد السيرفر',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 12),
                    Row(children: [
                      ChoiceChip(
                        label: const Text('Xtream Codes'),
                        selected: type == 'xtream',
                        onSelected: (_) => setState(() => type = 'xtream'),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('رابط M3U'),
                        selected: type == 'm3u',
                        onSelected: (_) => setState(() => type = 'm3u'),
                      ),
                    ]),
                    const SizedBox(height: 12),
                    TextField(controller: name, decoration: _dec('اسم السيرفر')),
                    const SizedBox(height: 10),
                    TextField(
                      controller: url,
                      textDirection: TextDirection.ltr,
                      keyboardType: TextInputType.url,
                      decoration: _dec(type == 'xtream'
                          ? 'عنوان السيرفر مع المنفذ (http://host:8080)'
                          : 'رابط قائمة M3U'),
                    ),
                    if (type == 'xtream') ...[
                      const SizedBox(height: 10),
                      Row(children: [
                        Expanded(
                          child: TextField(
                            controller: user,
                            textDirection: TextDirection.ltr,
                            decoration: _dec('اسم المستخدم'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: pass,
                            textDirection: TextDirection.ltr,
                            obscureText: true,
                            decoration: _dec('كلمة السر'),
                          ),
                        ),
                      ]),
                    ],
                    if (err != null) ...[
                      const SizedBox(height: 10),
                      Text(err!, style: const TextStyle(color: Color(0xFFFF5D6C))),
                    ],
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: busy ? null : _go,
                      style: FilledButton.styleFrom(
                        backgroundColor: cAccent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: busy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('فحص ودخول',
                              style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const LegalScreen())),
                      child: const Text('بالدخول إنت بتوافق على الشروط وسياسة الخصوصية',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: cMute)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

// ───────────────────────── shell ─────────────────────────

class Shell extends StatefulWidget {
  final Account account;
  final VoidCallback onReset;
  const Shell({super.key, required this.account, required this.onReset});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  late final Library lib = Library(widget.account);
  late Future<void> loading = lib.loadAll();
  int tab = 0;
  String q = '';

  @override
  void initState() {
    super.initState();
    Downloads.i.load();
  }

  void _download(String id, String title, String url, String image) {
    Downloads.i.start(id, title, url, image: image);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('بدأ تنزيل: $title'),
      duration: const Duration(seconds: 2),
    ));
  }

  static const _tabs = <(IconData, String)>[
    (Icons.home_rounded, 'الرئيسية'),
    (Icons.live_tv_rounded, 'بث مباشر'),
    (Icons.movie_rounded, 'أفلام'),
    (Icons.video_library_rounded, 'مسلسلات'),
    (Icons.download_rounded, 'التنزيلات'),
    (Icons.settings_rounded, 'الإعداد'),
  ];

  void _play(String url, String title, {bool live = false}) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => PlayerScreen(url: url, title: title, live: live),
    ));
  }

  void _openSeries(Item s) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => SeriesDetail(lib: lib, item: s, play: _play, download: _download),
    ));
  }

  Widget _content() {
    switch (tab) {
      case 0:
        return HomeTab(
            lib: lib, go: (i) => setState(() => tab = i), play: _play, openSeries: _openSeries);
      case 1:
        return Browse(
            key: const ValueKey('live'),
            cats: lib.liveCats,
            items: lib.live,
            query: q,
            tiles: true,
            onTap: (i) => _play(i.url, i.name, live: true));
      case 2:
        return lib.vod.isEmpty
            ? const Center(child: Text('مفيش أفلام في الاشتراك ده', style: TextStyle(color: cMute)))
            : Browse(
                key: const ValueKey('vod'),
                cats: lib.vodCats,
                items: lib.vod,
                query: q,
                tiles: false,
                onDownload: (i) => _download('vod_${i.id}', i.name, i.url, i.image),
                onTap: (i) => _play(i.url, i.name));
      case 3:
        return lib.series.isEmpty
            ? const Center(child: Text('مفيش مسلسلات في الاشتراك ده', style: TextStyle(color: cMute)))
            : Browse(
                key: const ValueKey('ser'),
                cats: lib.serCats,
                items: lib.series,
                query: q,
                tiles: false,
                onTap: _openSeries);
      case 4:
        return DownloadsTab(play: _play);
      default:
        return SettingsTab(account: widget.account, lib: lib, onReset: widget.onReset);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(children: [
        Container(
          width: 150,
          decoration: const BoxDecoration(
            color: cPanel,
            border: Border(left: BorderSide(color: cLine)),
          ),
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
              child: Row(children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    gradient: const LinearGradient(colors: [cAccent, cAccent2]),
                  ),
                  child: const Text('س',
                      style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17)),
                ),
                const SizedBox(width: 8),
                brandName(15),
              ]),
            ),
            for (var i = 0; i < _tabs.length; i++)
              NavItem(
                icon: _tabs[i].$1,
                label: _tabs[i].$2,
                selected: tab == i,
                onTap: () => setState(() => tab = i),
              ),
          ]),
        ),
        Expanded(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Row(children: [
                SizedBox(
                  width: 300,
                  height: 40,
                  child: TextField(
                    onChanged: (v) => setState(() => q = v),
                    decoration: InputDecoration(
                      hintText: 'ابحث في مكتبتك',
                      prefixIcon: const Icon(Icons.search, size: 20),
                      filled: true,
                      fillColor: cPanel,
                      isDense: true,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: cLine)),
                    ),
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: cPanel,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: cLine),
                  ),
                  child: Text(widget.account.name,
                      style: const TextStyle(fontSize: 12, color: cMute)),
                ),
              ]),
            ),
            Expanded(
              child: FutureBuilder<void>(
                future: loading,
                builder: (c, s) {
                  if (tab == 4) return _content(); // downloads work offline
                  if (s.connectionState != ConnectionState.done) {
                    return const Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 12),
                        Text('جاري تحميل القنوات والأفلام والمسلسلات...',
                            style: TextStyle(color: cMute)),
                      ]),
                    );
                  }
                  if (s.hasError) {
                    return Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text('تعذّر تحميل المكتبة\n${friendly(s.error!)}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Color(0xFFFF5D6C))),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () => setState(() => loading = lib.loadAll()),
                          child: const Text('حاول تاني'),
                        ),
                      ]),
                    );
                  }
                  return _content();
                },
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

class NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const NavItem(
      {super.key,
      required this.icon,
      required this.label,
      required this.selected,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? cPanel2 : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(children: [
            Icon(icon, size: 20, color: selected ? cAccent : cMute),
            const SizedBox(width: 10),
            Expanded(
              child: Text(label,
                  style: TextStyle(
                      fontSize: 13,
                      color: selected ? cText : cMute,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w400)),
            ),
          ]),
        ),
      ),
    );
  }
}

// ───────────────────────── cards ─────────────────────────

class PosterCard extends StatelessWidget {
  final Item item;
  final VoidCallback onTap;
  final VoidCallback? onDownload;
  const PosterCard({super.key, required this.item, required this.onTap, this.onDownload});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Stack(children: [
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: artImage(item.image, item.name),
              ),
            ),
            if (onDownload != null)
              PositionedDirectional(
                top: 4,
                end: 4,
                child: Material(
                  color: const Color(0xAA0B0D17),
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: onDownload,
                    child: const Padding(
                      padding: EdgeInsets.all(6),
                      child: Icon(Icons.download_rounded, size: 18),
                    ),
                  ),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 4),
        Text(item.name,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
      ]),
    );
  }
}

class ChannelTile extends StatelessWidget {
  final Item item;
  final VoidCallback onTap;
  const ChannelTile({super.key, required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: cPanel,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cLine),
        ),
        child: Row(children: [
          SizedBox(
            width: 44,
            height: 44,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: artImage(item.image, ''),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(item.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          ),
          const Icon(Icons.play_arrow_rounded, color: cAccent),
        ]),
      ),
    );
  }
}

// ───────────────────────── browse (live / movies / series) ─────────────────────────

class Browse extends StatefulWidget {
  final List<Cat> cats;
  final List<Item> items;
  final String query;
  final bool tiles;
  final void Function(Item) onTap;
  final void Function(Item)? onDownload;
  const Browse({
    super.key,
    required this.cats,
    required this.items,
    required this.query,
    required this.tiles,
    required this.onTap,
    this.onDownload,
  });
  @override
  State<Browse> createState() => _BrowseState();
}

class _BrowseState extends State<Browse> {
  String cat = '';

  Widget _chip(String t, bool sel, VoidCallback onTap) {
    return ChoiceChip(
      label: Text(t, style: const TextStyle(fontSize: 12)),
      selected: sel,
      onSelected: (_) => onTap(),
      selectedColor: const Color(0x337C6BFF),
      backgroundColor: cPanel2,
      side: BorderSide(color: sel ? cAccent : cLine),
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.query.trim().toLowerCase();
    final byCat = <String, List<Item>>{};
    for (final i in widget.items) {
      if (cat.isNotEmpty && i.cat != cat) continue;
      if (q.isNotEmpty && !i.name.toLowerCase().contains(q)) continue;
      byCat.putIfAbsent(i.cat, () => <Item>[]).add(i);
    }
    final sections = <(String, List<Item>)>[];
    final seen = <String>{};
    for (final c in widget.cats) {
      final l = byCat[c.id];
      if (l != null && l.isNotEmpty) {
        sections.add((c.name, l));
        seen.add(c.id);
      }
    }
    for (final e in byCat.entries) {
      if (!seen.contains(e.key) && e.value.isNotEmpty) sections.add(('أخرى', e.value));
    }

    final grid = widget.tiles
        ? const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 320, mainAxisExtent: 64, crossAxisSpacing: 10, mainAxisSpacing: 10)
        : const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 130, childAspectRatio: 0.6, crossAxisSpacing: 10, mainAxisSpacing: 10);

    return CustomScrollView(slivers: [
      // chips: filters, wrapped (no sideways scrolling)
      SliverToBoxAdapter(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 96),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: Wrap(spacing: 8, runSpacing: 6, children: [
              _chip('الكل', cat.isEmpty, () => setState(() => cat = '')),
              for (final c in widget.cats)
                _chip(c.name, cat == c.id, () => setState(() => cat = c.id)),
            ]),
          ),
        ),
      ),
      if (sections.isEmpty)
        const SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: Text('مفيش محتوى هنا', style: TextStyle(color: cMute))),
        ),
      for (final sec in sections) ...[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(children: [
              Container(
                width: 4,
                height: 16,
                decoration: BoxDecoration(
                    color: cAccent, borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(sec.$1,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 8),
              Text('${sec.$2.length}', style: const TextStyle(fontSize: 12, color: cMute)),
            ]),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverGrid(
            gridDelegate: grid,
            delegate: SliverChildBuilderDelegate(
              (c, i) {
                final it = sec.$2[i];
                return widget.tiles
                    ? ChannelTile(item: it, onTap: () => widget.onTap(it))
                    : PosterCard(
                        item: it,
                        onTap: () => widget.onTap(it),
                        onDownload:
                            widget.onDownload == null ? null : () => widget.onDownload!(it),
                      );
              },
              childCount: sec.$2.length,
            ),
          ),
        ),
      ],
      const SliverToBoxAdapter(child: SizedBox(height: 20)),
    ]);
  }
}

// ───────────────────────── home ─────────────────────────

class HomeTab extends StatelessWidget {
  final Library lib;
  final void Function(int) go;
  final void Function(String, String, {bool live}) play;
  final void Function(Item) openSeries;
  const HomeTab({
    super.key,
    required this.lib,
    required this.go,
    required this.play,
    required this.openSeries,
  });

  Widget _title(String t, int tab) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Row(children: [
          Text(t, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          const Spacer(),
          TextButton(onPressed: () => go(tab), child: const Text('عرض الكل')),
        ]),
      );

  Widget _posters(List<Item> items, void Function(Item) onTap) {
    return SizedBox(
      height: 190,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: items.length,
        itemBuilder: (c, i) => Padding(
          padding: const EdgeInsetsDirectional.only(end: 10),
          child: SizedBox(width: 112, child: PosterCard(item: items[i], onTap: () => onTap(items[i]))),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final featured = lib.vod.isNotEmpty ? lib.vod.first : null;
    return ListView(padding: const EdgeInsets.only(bottom: 20), children: [
      Container(
        height: 150,
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [Color(0xFF35D0FF), Color(0xFF7C6BFF), Color(0xFF2A1B7A)],
          ),
        ),
        child: Row(children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(featured?.name ?? 'أهلاً بيك في سهرة IPTV',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(
                    '${lib.live.length} قناة · ${lib.vod.length} فيلم · ${lib.series.length} مسلسل',
                    style: const TextStyle(fontSize: 12, color: Color(0xCCFFFFFF))),
              ],
            ),
          ),
          if (featured != null)
            FilledButton(
              onPressed: () => play(featured.url, featured.name),
              style: FilledButton.styleFrom(
                  backgroundColor: cAccent, foregroundColor: Colors.white),
              child: const Text('تشغيل', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
        ]),
      ),
      if (lib.vod.isNotEmpty) ...[
        _title('أفلام', 2),
        _posters(lib.vod.take(20).toList(), (i) => play(i.url, i.name)),
      ],
      if (lib.series.isNotEmpty) ...[
        _title('مسلسلات', 3),
        _posters(lib.series.take(20).toList(), openSeries),
      ],
      if (lib.live.isNotEmpty) ...[
        _title('قنوات مباشرة', 1),
        SizedBox(
          height: 64,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: lib.live.take(15).length,
            itemBuilder: (c, i) {
              final it = lib.live[i];
              return Padding(
                padding: const EdgeInsetsDirectional.only(end: 10),
                child: SizedBox(
                  width: 240,
                  child: ChannelTile(item: it, onTap: () => play(it.url, it.name, live: true)),
                ),
              );
            },
          ),
        ),
      ],
    ]);
  }
}

// ───────────────────────── series detail ─────────────────────────

class SeriesDetail extends StatefulWidget {
  final Library lib;
  final Item item;
  final void Function(String, String, {bool live}) play;
  final void Function(String id, String title, String url, String image) download;
  const SeriesDetail(
      {super.key,
      required this.lib,
      required this.item,
      required this.play,
      required this.download});
  @override
  State<SeriesDetail> createState() => _SeriesDetailState();
}

class _SeriesDetailState extends State<SeriesDetail> {
  late final Future<List<Episode>> f = widget.lib.episodes(widget.item.id);
  int? season;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: cPanel,
        title: Text(widget.item.name, style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: FutureBuilder<List<Episode>>(
        future: f,
        builder: (c, s) {
          if (s.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (s.hasError) {
            return Center(
                child: Text(friendly(s.error!),
                    style: const TextStyle(color: Color(0xFFFF5D6C))));
          }
          final eps = s.data ?? <Episode>[];
          if (eps.isEmpty) {
            return const Center(child: Text('مفيش حلقات', style: TextStyle(color: cMute)));
          }
          final seasons = eps.map((e) => e.season).toSet().toList()..sort();
          final cur = season ?? seasons.first;
          final list = eps.where((e) => e.season == cur).toList()
            ..sort((a, b) => a.num.compareTo(b.num));
          return Row(children: [
            SizedBox(
              width: 190,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  AspectRatio(
                    aspectRatio: 0.67,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: artImage(widget.item.image, widget.item.name),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButton<int>(
                    value: cur,
                    isExpanded: true,
                    items: [
                      for (final n in seasons)
                        DropdownMenuItem<int>(value: n, child: Text('الموسم $n')),
                    ],
                    onChanged: (v) => setState(() => season = v),
                  ),
                ]),
              ),
            ),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(8, 12, 16, 16),
                itemCount: list.length,
                separatorBuilder: (c, i) => const SizedBox(height: 6),
                itemBuilder: (c, i) {
                  final e = list[i];
                  final title = e.title.isEmpty ? 'الحلقة ${e.num}' : e.title;
                  return ListTile(
                    tileColor: cPanel,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    leading: CircleAvatar(
                      backgroundColor: cPanel2,
                      child: Text('${e.num}', style: const TextStyle(fontSize: 12)),
                    ),
                    title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        tooltip: 'تنزيل',
                        icon: const Icon(Icons.download_rounded),
                        onPressed: () => widget.download('ep_${e.id}',
                            '${widget.item.name} - $title', e.url, widget.item.image),
                      ),
                      const Icon(Icons.play_arrow_rounded, color: cAccent),
                    ]),
                    onTap: () => widget.play(e.url, '${widget.item.name} - $title'),
                  );
                },
              ),
            ),
          ]);
        },
      ),
    );
  }
}

// ───────────────────────── settings ─────────────────────────

class SettingsTab extends StatelessWidget {
  final Account account;
  final Library lib;
  final VoidCallback onReset;
  const SettingsTab({super.key, required this.account, required this.lib, required this.onReset});

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          Text(k, style: const TextStyle(color: cMute)),
          const Spacer(),
          Flexible(
            child: Text(v,
                textDirection: TextDirection.ltr,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(16), children: [
      const Text('الإعداد', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cPanel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: cLine),
        ),
        child: Column(children: [
          _row('الاسم', account.name),
          _row('النوع', account.type == 'xtream' ? 'Xtream Codes' : 'M3U'),
          _row('العنوان', account.url),
          if (account.type == 'xtream') _row('المستخدم', account.user),
          _row('القنوات', '${lib.live.length}'),
          _row('الأفلام', '${lib.vod.length}'),
          _row('المسلسلات', '${lib.series.length}'),
        ]),
      ),
      const SizedBox(height: 16),
      Wrap(spacing: 10, runSpacing: 10, children: [
        FilledButton.tonal(
          onPressed: onReset,
          child: const Text('تغيير السيرفر'),
        ),
        FilledButton.tonal(
          onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const LegalScreen())),
          child: const Text('السياسات والشروط'),
        ),
      ]),
    ]);
  }
}


class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key});

  static const _privacy =
      'التطبيق مشغّل فيديو فقط. لا نجمع أي بيانات شخصية ولا نحتاج حسابًا. '
      'عنوان السيرفر واسم المستخدم وكلمة السر اللي بتدخلها وتنزيلاتك بتتحفظ على جهازك بس، ومبتتبعتش لأي جهة. '
      'التطبيق بيتصل مباشرة بسيرفرك اللي إنت ضفته، وصاحب السيرفر هو اللي بيتحكم في اللي بيسجّله. '
      'مفيش إعلانات ولا تحليلات ولا تتبّع. الصلاحية الوحيدة المطلوبة هي الإنترنت. التطبيق مش موجّه للأطفال.';
  static const _terms =
      'التطبيق مش بيقدّم أي قنوات أو أفلام أو مسلسلات أو اشتراكات، وكل المحتوى من سيرفر إنت اللي بتضيفه. '
      'إنت المسؤول عن إن السيرفر والمحتوى مرخّصين ليك قانونيًا. '
      'ممنوع استخدام التطبيق أو ميزة التنزيل لمشاهدة أو حفظ محتوى مالكش حق فيه. '
      'التنزيل للمشاهدة الشخصية بس، ومينفعش تنشره أو توزّعه. '
      'التطبيق بيتقدّم كما هو من غير ضمان، والمطوّر مش مسؤول عن أي محتوى أو انقطاع في أي سيرفر.';

  Widget _box(String title, String body) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cPanel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: cLine),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(body, style: const TextStyle(height: 1.9, fontSize: 13)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('السياسات والشروط')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        _box('سياسة الخصوصية', _privacy),
        _box('شروط الاستخدام', _terms),
        const Text('للتواصل: mohsennassar92@gmail.com · آخر تحديث: 18 ديسمبر 2026',
            style: TextStyle(color: cMute, fontSize: 12)),
      ]),
    );
  }
}


class DownloadsTab extends StatelessWidget {
  final void Function(String, String, {bool live}) play;
  const DownloadsTab({super.key, required this.play});

  String _mb(int b) => '${(b / 1048576).toStringAsFixed(b > 104857600 ? 0 : 1)} MB';

  @override
  Widget build(BuildContext context) {
    final dl = Downloads.i;
    return AnimatedBuilder(
      animation: dl,
      builder: (c, _) {
        final list = dl.items;
        return ListView(padding: const EdgeInsets.all(16), children: [
          Row(children: [
            const Text('التنزيلات',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const Spacer(),
            Text('المساحة المستخدمة: ${_mb(dl.usedBytes)}',
                style: const TextStyle(fontSize: 12, color: cMute)),
          ]),
          const SizedBox(height: 4),
          const Text('الفيديوهات المنزّلة بتتشغّل من غير إنترنت. القنوات المباشرة مينفعش تتنزّل.',
              style: TextStyle(fontSize: 12, color: cMute)),
          const SizedBox(height: 12),
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 60),
              child: Center(
                  child: Text('مفيش تنزيلات لسه. دوس على أيقونة التنزيل على أي فيلم أو حلقة.',
                      style: TextStyle(color: cMute))),
            ),
          for (final d in list)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cPanel,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: cLine),
              ),
              child: Row(children: [
                SizedBox(
                  width: 44,
                  height: 62,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: artImage(d.image, d.title),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(d.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    if (d.status == 'downloading') ...[
                      LinearProgressIndicator(
                          value: d.total > 0 ? d.progress : null, minHeight: 5),
                      const SizedBox(height: 4),
                      Text(
                          d.total > 0
                              ? '${(d.progress * 100).round()}% · ${_mb(d.received)} / ${_mb(d.total)}'
                              : _mb(d.received),
                          style: const TextStyle(fontSize: 11, color: cMute)),
                    ] else if (d.status == 'done')
                      Text('جاهز للمشاهدة بدون نت · ${_mb(d.total)}',
                          style: const TextStyle(fontSize: 11, color: cAccent2))
                    else
                      const Text('فشل التنزيل',
                          style: TextStyle(fontSize: 11, color: Color(0xFFFF5D6C))),
                  ]),
                ),
                if (d.status == 'done')
                  IconButton(
                    icon: const Icon(Icons.play_circle_fill_rounded, color: cAccent, size: 30),
                    onPressed: () => play(d.path, d.title),
                  ),
                if (d.status == 'error')
                  IconButton(
                    icon: const Icon(Icons.refresh_rounded),
                    onPressed: () => dl.start(d.id, d.title, d.url, image: d.image),
                  ),
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: () => dl.remove(d),
                ),
              ]),
            ),
        ]);
      },
    );
  }
}

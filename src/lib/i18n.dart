import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App language ('ar' or 'en') and theme (dark / light). Both are saved on the device.
final ValueNotifier<String> appLang = ValueNotifier<String>('ar');
final ValueNotifier<bool> appLight = ValueNotifier<bool>(false);

bool get isEn => appLang.value == 'en';

Future<void> loadPrefs() async {
  try {
    final p = await SharedPreferences.getInstance();
    appLang.value = p.getString('lang') == 'en' ? 'en' : 'ar';
    appLight.value = p.getBool('light') ?? false;
  } catch (_) {}
}

/// Marks every widget dirty so strings and colours read from the new settings.
void rebuildAll() {
  void visit(Element e) {
    e.markNeedsBuild();
    e.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
}

Future<void> setLang(String l) async {
  appLang.value = l;
  rebuildAll();
  try {
    final p = await SharedPreferences.getInstance();
    await p.setString('lang', l);
  } catch (_) {}
}

Future<void> setLight(bool v) async {
  appLight.value = v;
  rebuildAll();
  try {
    final p = await SharedPreferences.getInstance();
    await p.setBool('light', v);
  } catch (_) {}
}

/// Text that is translated when the app language is English.
/// Strings that are not in the table (server names, titles, categories) stay as they are.
class Tx extends StatelessWidget {
  final String data;
  final TextStyle? style;
  final TextAlign? textAlign;
  final TextDirection? textDirection;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool? softWrap;
  const Tx(
    this.data, {
    super.key,
    this.style,
    this.textAlign,
    this.textDirection,
    this.maxLines,
    this.overflow,
    this.softWrap,
  });

  @override
  Widget build(BuildContext context) => Text(
        tr(data),
        style: style,
        textAlign: textAlign,
        textDirection: textDirection,
        maxLines: maxLines,
        overflow: overflow,
        softWrap: softWrap,
      );
}

String tr(String s) {
  if (!isEn) return s;
  final hit = _en[s];
  if (hit != null) return hit;
  var out = s;
  for (final r in _rules) {
    out = out.replaceAllMapped(r.$1, r.$2);
  }
  return out;
}

final List<(RegExp, String Function(Match))> _rules = [
  (RegExp(r'الحلقة (\d+)'), (m) => 'Episode ${m[1]}'),
  (RegExp(r'الموسم (\d+)'), (m) => 'Season ${m[1]}'),
  (RegExp(r'بدأ تنزيل: '), (m) => 'Download started: '),
  (RegExp(r'رد السيرفر: '), (m) => 'Server replied: '),
  (RegExp(r'الاشتراك غير فعّال'), (m) => 'Subscription is not active'),
  (RegExp(r'السيرفر رفض التنزيل'), (m) => 'The server refused the download'),
  (RegExp(r'(\d+) قناة · (\d+) فيلم · (\d+) مسلسل'),
      (m) => '${m[1]} channels · ${m[2]} movies · ${m[3]} series'),
  (RegExp(r'المساحة المستخدمة: '), (m) => 'Storage used: '),
  (RegExp(r'جاهز للمشاهدة بدون نت · '), (m) => 'Ready to watch offline · '),
  (RegExp(r'تعذّر تحميل المكتبة'), (m) => 'Could not load the library'),
  (RegExp(r'تعذّر تشغيل الفيديو'), (m) => 'Could not play the video'),
  (RegExp(r'تعذّر الوصول للسيرفر\. اتأكد من العنوان ومن الإنترنت\.'),
      (m) => 'Could not reach the server. Check the address and your internet.'),
  (RegExp(r'السيرفر رد بشكل مش مفهوم\. اتأكد من العنوان والمنفذ\.'),
      (m) => 'The server replied in an unexpected way. Check the address and port.'),
];

const Map<String, String> _en = {
  'سهرة IPTV': 'Sahra IPTV',
  'سهرة': 'Sahra',
  'س': 'S',
  'أهلاً بيك في سهرة IPTV': 'Welcome to Sahra IPTV',
  'اربط سيرفرك من أول مرة، وكله من هنا.':
      'Connect your server the first time, everything happens here.',
  'إعداد السيرفر': 'Server setup',
  'رابط M3U': 'M3U link',
  'اسم السيرفر': 'Server name',
  'اسم المستخدم': 'Username',
  'كلمة السر': 'Password',
  'عنوان السيرفر مع المنفذ (http://host:8080)':
      'Server address with port (http://host:8080)',
  'رابط قائمة M3U': 'M3U playlist link',
  'فحص ودخول': 'Check & enter',
  'بالدخول إنت بتوافق على الشروط وسياسة الخصوصية':
      'By continuing you agree to the Terms and Privacy Policy',
  'العنوان لازم يبدأ بـ http:// أو https://':
      'The address must start with http:// or https://',
  'اكتب اسم المستخدم وكلمة السر': 'Enter the username and password',
  'اسم المستخدم أو كلمة السر غلط': 'Wrong username or password',
  'القائمة فاضية أو الرابط غلط': 'The playlist is empty or the link is wrong',
  'رابط القائمة لازم يبدأ بـ http أو https': 'The playlist link must start with http or https',
  'القائمة كبيرة جداً': 'The playlist is too large',
  'رابط التنزيل غير مدعوم': 'This download link is not supported',
  'حصل خطأ غير متوقع. جرّب تاني.': 'Something went wrong. Try again.',
  'تعذّر تشغيل الفيديو. اتأكد من الاشتراك والإنترنت.': 'Could not play the video. Check your subscription and internet.',
  'سيرفري': 'My server',
  'الرئيسية': 'Home',
  'بث مباشر': 'Live',
  'أفلام': 'Movies',
  'مسلسلات': 'Series',
  'التنزيلات': 'Downloads',
  'الإعداد': 'Settings',
  'جاري تحميل القنوات والأفلام والمسلسلات...': 'Loading channels, movies and series...',
  'حاول تاني': 'Try again',
  'ابحث في مكتبتك': 'Search your library',
  'مفيش أفلام في الاشتراك ده': 'No movies in this subscription',
  'مفيش مسلسلات في الاشتراك ده': 'No series in this subscription',
  'مفيش محتوى هنا': 'Nothing here',
  'مفيش حلقات': 'No episodes',
  'الكل': 'All',
  'أخرى': 'Other',
  'عام': 'General',
  'عرض الكل': 'See all',
  'تشغيل': 'Play',
  'قنوات مباشرة': 'Live channels',
  'تنزيل': 'Download',
  'تلقائي': 'Auto',
  'الجودة دي مش متاحة في المصدر ده': 'That quality is not available in this source',
  'الاسم': 'Name',
  'النوع': 'Type',
  'العنوان': 'Address',
  'المستخدم': 'User',
  'القنوات': 'Channels',
  'الأفلام': 'Movies',
  'المسلسلات': 'Series',
  'تغيير السيرفر': 'Change server',
  'السياسات والشروط': 'Policies & Terms',
  'سياسة الخصوصية': 'Privacy Policy',
  'شروط الاستخدام': 'Terms of Use',
  'اللغة': 'Language',
  'المظهر': 'Appearance',
  'داكن': 'Dark',
  'فاتح': 'Light',
  'الفيديوهات المنزّلة بتتشغّل من غير إنترنت. القنوات المباشرة مينفعش تتنزّل.':
      'Downloaded videos play without internet. Live channels cannot be downloaded.',
  'مفيش تنزيلات لسه. دوس على أيقونة التنزيل على أي فيلم أو حلقة.':
      'No downloads yet. Tap the download icon on any movie or episode.',
  'فشل التنزيل': 'Download failed',
};

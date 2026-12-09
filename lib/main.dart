import 'dart:async';
import 'dart:math' as math;
import 'package:flutter_compass/flutter_compass.dart';
import 'package:home_widget/home_widget.dart';
import 'package:adhan/adhan.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

final ValueNotifier<String> clockStyle = ValueNotifier<String>('digital');
String selectedAdhanSound = 'adhan_beautiful';
const Map<String, String> adhanSoundLabels = {
  'adhan_beautiful': 'أذان هادئ',
  'adhan_classic': 'أذان تقليدي',
};

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  clockStyle.value = prefs.getString('clock_style') ?? 'digital';
  selectedAdhanSound = prefs.getString('adhan_sound') ?? 'adhan_beautiful';
  await _refreshAdhkarHomeWidget();
  await PrayerNotificationManager.initialize();
  runApp(const AlsalawatApp());
}

const _homeAdhkar = <String>[
  'سبحان الله وبحمده، سبحان الله العظيم.',
  'أستغفر الله العظيم وأتوب إليه.',
  'اللهم صل وسلم على نبينا محمد.',
  'لا إله إلا الله وحده لا شريك له، له الملك وله الحمد.',
  'سبحان الله، والحمد لله، ولا إله إلا الله، والله أكبر.',
  'رضيت بالله رباً، وبالإسلام ديناً، وبمحمد صلى الله عليه وسلم نبياً.',
  'اللهم أعنّي على ذكرك وشكرك وحسن عبادتك.',
  'حسبي الله لا إله إلا هو عليه توكلت وهو رب العرش العظيم.',
];

Future<void> _refreshAdhkarHomeWidget() async {
  try {
    await HomeWidget.saveWidgetData<String>('adhkar_list', _homeAdhkar.join('||'));
    await HomeWidget.saveWidgetData<String>('widget_title', 'ذِكرٌ يطمئن القلب');
    await HomeWidget.updateWidget(
      name: 'AdhkarWidgetProvider',
    );
  } catch (_) {
    // The widget can be refreshed the next time the app opens.
  }
}
const MethodChannel _overlayChannel = MethodChannel('alsalawat/overlay');

class PrayerNotificationManager {
  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static bool ready = false;

  static Future<void> initialize() async {
    try {
      tzdata.initializeTimeZones();
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
      await _plugin.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
      );
      ready = true;
    } catch (_) {
      ready = false;
    }
  }

  static Future<bool> requestPermission() async {
    if (!ready) await initialize();
    if (!ready) return false;
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return await android?.requestNotificationsPermission() ?? true;
  }

  static Future<int> schedulePrayerReminders(double latitude, double longitude) async {
    if (!ready) await initialize();
    if (!ready) throw Exception('تعذر تهيئة خدمة التنبيهات أو المنطقة الزمنية.');
    await _plugin.cancelAll();
    final coords = Coordinates(latitude, longitude);
    final params = CalculationMethod.muslim_world_league.getParameters()..madhab = Madhab.shafi;
    const prayerNames = ['الفجر', 'الظهر', 'العصر', 'المغرب', 'العشاء'];
    final soundName = adhanSoundLabels[selectedAdhanSound] ?? 'أذان هادئ';
    var scheduled = 0;
    final now = DateTime.now();
    for (var day = 0; day < 7; day++) {
      final date = DateTime(now.year, now.month, now.day + day);
      final prayers = PrayerTimes(coords, DateComponents(date.year, date.month, date.day), params);
      final values = [prayers.fajr, prayers.dhuhr, prayers.asr, prayers.maghrib, prayers.isha];
      for (var i = 0; i < values.length; i++) {
        final when = values[i];
        if (!when.isAfter(now)) continue;
        await _plugin.zonedSchedule(
          41000 + day * 10 + i,
          'حان وقت صلاة ${prayerNames[i]}',
          'حيّ على الصلاة، واجعل صلاتك في وقتها.',
          tz.TZDateTime.from(when, tz.local),
          NotificationDetails(
            android: AndroidNotificationDetails(
              'prayer_times_$selectedAdhanSound',
              'الأذان - $soundName',
              channelDescription: 'صوت الأذان المختار عند دخول وقت الصلاة',
              sound: RawResourceAndroidNotificationSound(selectedAdhanSound),
              playSound: true,
              audioAttributesUsage: AudioAttributesUsage.alarm,
              importance: Importance.max,
              priority: Priority.high,
            ),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
        scheduled++;
      }
    }
    return scheduled;
  }

  static Future<void> previewSelectedAdhan() async {
    if (!ready) await initialize();
    if (!await requestPermission()) throw Exception('اسمح بالإشعارات لتجربة صوت الأذان.');
    final soundName = adhanSoundLabels[selectedAdhanSound] ?? 'أذان هادئ';
    await _plugin.show(
      41999,
      'تجربة صوت الأذان',
      'هذا نموذج للصوت المختار: $soundName',
      NotificationDetails(android: AndroidNotificationDetails(
        'adhan_preview_$selectedAdhanSound', 'تجربة $soundName',
        channelDescription: 'معاينة صوت الأذان المختار',
        sound: RawResourceAndroidNotificationSound(selectedAdhanSound),
        playSound: true, importance: Importance.max, priority: Priority.high,
        audioAttributesUsage: AudioAttributesUsage.alarm,
      )),
    );
  }

  static Future<void> cancelPrayerReminders() => _plugin.cancelAll();
}


const green = Color(0xFF075B4B), dark = Color(0xFF063F35), gold = Color(0xFFD8B66A), cream = Color(0xFFF7F5EF);

class AlsalawatApp extends StatelessWidget {
  const AlsalawatApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'الصلوات', debugShowCheckedModeBanner: false,
    theme: ThemeData(useMaterial3: true, scaffoldBackgroundColor: cream, colorScheme: ColorScheme.fromSeed(seedColor: green)),
    home: const MainScreen());
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});
  @override State<MainScreen> createState() => _MainScreenState();
}
class _MainScreenState extends State<MainScreen> {
  int tab = 0;
  static const _items = [
    (Icons.access_time_rounded, 'الصلاة'),
    (Icons.auto_awesome_rounded, 'الأذكار'),
    (Icons.explore_rounded, 'القبلة'),
    (Icons.settings_rounded, 'الإعدادات'),
  ];

  @override Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      body: SafeArea(child: IndexedStack(index: tab, children: const [PrayerPage(), AdhkarPage(), InfoPage(), SettingsPage()])),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.fromLTRB(14, 4, 14, 12),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          decoration: BoxDecoration(
            gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
              colors: [Color(0xFF0B6653), Color(0xFF032F29)]),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: gold.withValues(alpha: .8), width: 1.2),
            boxShadow: [BoxShadow(color: dark.withValues(alpha: .28), blurRadius: 20, offset: const Offset(0, 9)),
              const BoxShadow(color: Color(0x66FFFFFF), blurRadius: 1, offset: Offset(0, -2))],
          ),
          child: Row(children: List.generate(_items.length, (i) {
            final selected = tab == i;
            return Expanded(child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => tab = i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeOutBack,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                padding: EdgeInsets.symmetric(vertical: selected ? 10 : 8),
                decoration: BoxDecoration(
                  gradient: selected ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
                    colors: [Color(0xFFFFE9AE), Color(0xFFD2A94F)]) : null,
                  color: selected ? null : Colors.white.withValues(alpha: .035),
                  borderRadius: BorderRadius.circular(19),
                  border: Border.all(color: selected ? Colors.white.withValues(alpha: .8) : Colors.white.withValues(alpha: .10)),
                  boxShadow: selected ? [BoxShadow(color: gold.withValues(alpha: .38), blurRadius: 13, offset: const Offset(0, 5)),
                    const BoxShadow(color: Color(0x66FFFFFF), blurRadius: 2, offset: Offset(0, -2))] : [],
                ),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  AnimatedScale(scale: selected ? 1.18 : .96, duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutBack,
                    child: Transform.rotate(angle: selected ? -.07 : 0,
                      child: Icon(_items[i].$1, size: 23,
                        color: selected ? dark : const Color(0xFFF1D99C),
                        shadows: selected ? [const Shadow(color: Color(0x55704B12), blurRadius: 5, offset: Offset(1, 3))] : []))),
                  const SizedBox(height: 4),
                  AnimatedDefaultTextStyle(duration: const Duration(milliseconds: 220),
                    style: TextStyle(fontSize: selected ? 12 : 10.5, fontWeight: selected ? FontWeight.w900 : FontWeight.w500,
                      color: selected ? dark : Colors.white70), child: Text(_items[i].$2)),
                ]),
              ),
            ));
          })),
        ),
      ),
    ));
}

class PrayerPage extends StatefulWidget {
  const PrayerPage({super.key});
  @override State<PrayerPage> createState()=>_PrayerPageState();
}
class _PrayerPageState extends State<PrayerPage> with WidgetsBindingObserver {
  String city='لم يُحدد الموقع', message='نحتاج إذن الموقع لحساب المواقيت';
  List<MapEntry<String,DateTime>> times=[];
  bool busy=false;
  bool remindersEnabled=false;
  bool schedulingReminders=false;
  String reminderMessage='تنبيهات الصلاة متوقفة';
  Timer? ticker;
  StreamSubscription<Position>? locationSub;
  @override void initState(){super.initState(); _loadReminderPreference(); WidgetsBinding.instance.addObserver(this); ticker=Timer.periodic(const Duration(seconds:1),(_){if(mounted)setState((){});}); _locate();}
  @override void dispose(){WidgetsBinding.instance.removeObserver(this);ticker?.cancel();locationSub?.cancel();super.dispose();}
  @override void didChangeAppLifecycleState(AppLifecycleState s){if(s==AppLifecycleState.resumed)_locate();}
  Future<void> _locate() async {
    if (busy || !mounted) return;
    setState(() { busy = true; message = 'جارٍ فحص GPS...'; });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw Exception('GPS مطفأ. فعّله من الهاتف ثم اضغط تحديث الموقع.');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        throw Exception('إذن الموقع غير مفعّل. اسمح للتطبيق بالوصول للموقع من الإعدادات.');
      }

      // Apply a cached fix immediately; never leave the page waiting for GPS.
      Position? cached;
      try { cached = await Geolocator.getLastKnownPosition(); } catch (_) {}
      if (cached != null) {
        await _applyPosition(cached);
        if (mounted) setState(() => message = 'آخر موقع محفوظ — نتحقق من موقعك الحالي...');
      }

      Position? fresh;
      try {
        fresh = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 12),
          ),
        );
      } catch (_) {
        try {
          fresh = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.low,
              timeLimit: Duration(seconds: 8),
            ),
          );
        } catch (_) {}
      }
      if (fresh != null) {
        await _applyPosition(fresh);
        _watchLocation();
      } else if (cached != null) {
        if (mounted) setState(() => message = 'الموقع محفوظ وصالح مؤقتاً؛ تعذّر تحديث GPS الآن. اضغط تحديث لاحقاً.');
        _watchLocation();
      } else {
        throw Exception('لم يصل GPS للموقع خلال 20 ثانية. تأكد من تفعيل الموقع ودقة Google ثم أعد المحاولة.');
      }
    } catch (e) {
      if (mounted) setState(() => message = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
  Future<void> _applyPosition(Position pos) async {
    var label='موقعك الحالي';
    try { final marks=await placemarkFromCoordinates(pos.latitude,pos.longitude); if(marks.isNotEmpty){final x=marks.first; final a=[x.locality,x.administrativeArea,x.country].where((v)=>v!=null&&v.trim().isNotEmpty).toSet(); if(a.isNotEmpty)label=a.join('، ');} } catch(_){}
    final coords=Coordinates(pos.latitude,pos.longitude);
    final params=CalculationMethod.muslim_world_league.getParameters();
    params.madhab=Madhab.shafi;
    final t=PrayerTimes.today(coords,params);
    if(!mounted)return;
    setState((){
      city=label; message='تم تحديث الموقع والمواقيت تلقائياً';
      times=[
        MapEntry('الفجر',t.fajr),MapEntry('الشروق',t.sunrise),MapEntry('الظهر',t.dhuhr),
        MapEntry('العصر',t.asr),MapEntry('المغرب',t.maghrib),MapEntry('العشاء',t.isha)
      ];
    });
    if (remindersEnabled) {
      try { await PrayerNotificationManager.schedulePrayerReminders(pos.latitude, pos.longitude); }
      catch (_) { if (mounted) setState(() => reminderMessage='تعذر تحديث التنبيهات؛ افتح التطبيق وأعد المحاولة.'); }
    }
  }
  Future<void> _loadReminderPreference() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final enabled = prefs.getBool('prayer_reminders_enabled') ?? false;
    setState(() => remindersEnabled = enabled);
    if (enabled) _locate();
  }
  Future<void> _togglePrayerReminders() async {
    if (schedulingReminders) return;
    setState(() => schedulingReminders = true);
    try {
      if (remindersEnabled) {
        await PrayerNotificationManager.cancelPrayerReminders();
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('prayer_reminders_enabled', false);
        if (mounted) setState(() { remindersEnabled = false; reminderMessage = 'تم إيقاف تنبيهات الصلاة.'; });
      } else {
        if (times.isEmpty) throw Exception('حدد موقعك أولاً لتكون المواقيت صحيحة.');
        final granted = await PrayerNotificationManager.requestPermission();
        if (!granted) throw Exception('اسمح للتطبيق بإرسال الإشعارات من إعدادات الهاتف.');
        final position = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)));
        final count = await PrayerNotificationManager.schedulePrayerReminders(position.latitude, position.longitude);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('prayer_reminders_enabled', true);
        if (mounted) setState(() { remindersEnabled = true; reminderMessage = 'تم إعداد $count تنبيهاً للأيام السبعة القادمة. يتم تحديثها عند فتح التطبيق.'; });
      }
    } catch (e) {
      if (mounted) setState(() => reminderMessage = e.toString().replaceFirst('Exception: ', ''));
    } finally { if (mounted) setState(() => schedulingReminders = false); }
  }
  void _watchLocation() {
    locationSub?.cancel();
    locationSub=Geolocator.getPositionStream(
      locationSettings: const LocationSettings(accuracy:LocationAccuracy.high,distanceFilter:1000),
    ).listen((pos){_applyPosition(pos);},onError:(_){});
  }
  String fmt(DateTime d)=>"${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}";
  @override Widget build(BuildContext context) {
    final now = DateTime.now();
    final next = times.where((x) => x.key != 'الشروق' && x.value.isAfter(now)).firstOrNull;
    final countdown = next == null ? 'غداً بإذن الله' : _duration(next.value.difference(now));
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
      children: [
        Row(children: [
          Container(width: 46, height: 46, decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF0B725C), dark]),
            borderRadius: BorderRadius.circular(15),
            boxShadow: [BoxShadow(color: dark.withValues(alpha: .22), blurRadius: 12, offset: const Offset(0, 5))],
            border: Border.all(color: gold.withValues(alpha: .8))),
            child: const Icon(Icons.mosque_rounded, color: gold, size: 27)),
          const SizedBox(width: 12),
          const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('الصَّلَوَات', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900, color: dark, letterSpacing: .4)),
            Text('رفيقك إلى الصلاة والطمأنينة', style: TextStyle(fontSize: 12, color: Colors.black54)),
          ])),
          IconButton(onPressed: busy ? null : _locate, tooltip: 'تحديث الموقع',
            icon: Icon(Icons.my_location_rounded, color: busy ? Colors.grey : green)),
        ]),
        const SizedBox(height: 18),
        ValueListenableBuilder<String>(valueListenable: clockStyle,
          builder: (context, style, _) => ClockCard(style: style, now: now)),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
              colors: [Color(0xFF0B705B), Color(0xFF063F35), Color(0xFF032C26)]),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: gold.withValues(alpha: .75), width: 1.2),
            boxShadow: [BoxShadow(color: dark.withValues(alpha: .22), blurRadius: 22, offset: const Offset(0, 10)),
              const BoxShadow(color: Color(0x33FFFFFF), blurRadius: 1, offset: Offset(0, -2))],
          ),
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('موقعك الحالي', style: TextStyle(color: Color(0xFFD9E8E2), fontSize: 13)),
              const SizedBox(height: 5),
              Text(city, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text(message, style: const TextStyle(color: Color(0xFFD2E1DC), fontSize: 12, height: 1.5)),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: busy ? null : _locate,
                style: OutlinedButton.styleFrom(foregroundColor: gold, side: const BorderSide(color: gold)),
                icon: busy ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: gold))
                  : const Icon(Icons.gps_fixed_rounded, size: 17),
                label: Text(busy ? 'جارٍ التحديد...' : 'تحديث الموقع'),
              ),
            ])),
            const SizedBox(width: 8),
            Container(width: 86, height: 86,
              decoration: BoxDecoration(shape: BoxShape.circle,
                gradient: const RadialGradient(colors: [Color(0xFFFFE9AD), Color(0xFFD3A94F), Color(0xFF8C682B)]),
                border: Border.all(color: const Color(0xFFFFF0C8), width: 2),
                boxShadow: [BoxShadow(color: gold.withValues(alpha: .38), blurRadius: 20, spreadRadius: 2, offset: const Offset(0, 7)),
                  const BoxShadow(color: Color(0x55000000), blurRadius: 10, offset: Offset(0, 5))]),
              child: const Icon(Icons.location_on_rounded, color: dark, size: 45)),
          ]),
        ),
        const SizedBox(height: 18),
        if (next != null) Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFFFAE9BC), Color(0xFFE4C77D)],
              begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white, width: 1.5),
            boxShadow: [BoxShadow(color: gold.withValues(alpha: .25), blurRadius: 18, offset: const Offset(0, 8))],
          ),
          child: Row(children: [
            const Icon(Icons.auto_awesome_rounded, color: dark, size: 32),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('الصلاة القادمة', style: TextStyle(color: dark, fontSize: 13)),
              Text(next.key, style: const TextStyle(color: dark, fontSize: 23, fontWeight: FontWeight.w900)),
              Text(fmt(next.value), style: const TextStyle(color: dark, fontSize: 17, fontWeight: FontWeight.bold)),
            ])),
            Column(children: [
              const Text('المتبقي', style: TextStyle(color: dark, fontSize: 11)),
              Text(countdown, style: const TextStyle(color: dark, fontSize: 15, fontWeight: FontWeight.w900)),
            ]),
          ]),
        ),
        const SizedBox(height: 22),
        const Text('مواقيت الصلاة', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: dark)),
        const SizedBox(height: 10),
        if (times.isEmpty) Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: const Color(0xFFEAF1EC), borderRadius: BorderRadius.circular(18),
            border: Border.all(color: green.withValues(alpha: .12))),
          child: const Text('فعّل GPS واسمح بالوصول للموقع لعرض المواقيت الصحيحة.', textAlign: TextAlign.center,
            style: TextStyle(color: dark, height: 1.6)),
        ) else GridView.builder(
          shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
          itemCount: times.length, gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 2.35),
          itemBuilder: (context, i) {
            final t = times[i];
            final active = next?.key == t.key;
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: active ? dark : Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: active ? gold : const Color(0xFFE7E5DD), width: active ? 1.4 : 1),
                boxShadow: [BoxShadow(color: dark.withValues(alpha: .07), blurRadius: 10, offset: const Offset(0, 4))],
              ),
              child: Row(children: [
                Icon(Icons.access_time_filled_rounded, size: 19, color: active ? gold : green),
                const SizedBox(width: 8),
                Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.key, style: TextStyle(color: active ? Colors.white70 : Colors.black54, fontSize: 12)),
                    Text(fmt(t.value), style: TextStyle(color: active ? gold : dark, fontSize: 17, fontWeight: FontWeight.w900)),
                  ])),
              ]),
            );
          },
        ),
        const SizedBox(height: 18),
        Container(padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20),
            boxShadow: [BoxShadow(color: dark.withValues(alpha: .06), blurRadius: 12, offset: const Offset(0, 4))]),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('تنبيهات الصلاة', style: TextStyle(fontWeight: FontWeight.bold, color: dark, fontSize: 17)),
            const SizedBox(height: 6),
            Text(reminderMessage, style: const TextStyle(fontSize: 12, color: Colors.black54)),
            const SizedBox(height: 10),
            SizedBox(width: double.infinity, child: FilledButton.icon(
              onPressed: schedulingReminders ? null : _togglePrayerReminders,
              icon: schedulingReminders ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(remindersEnabled ? Icons.notifications_off : Icons.notifications_active),
              label: Text(schedulingReminders ? 'جارٍ الإعداد...' : (remindersEnabled ? 'إيقاف التنبيهات' : 'تفعيل تنبيهات الصلاة')),
            )),
            const Text('قد تتأخر التنبيهات قليلاً حسب إعدادات توفير الطاقة في الهاتف.',
              style: TextStyle(fontSize: 11, color: Colors.black45)),
          ]),
        ),
        const SizedBox(height: 12),
        const Text('طريقة الحساب: رابطة العالم الإسلامي. يمكنك مراجعة الإعدادات المحلية حسب بلدك.',
          style: TextStyle(fontSize: 11, color: Colors.black54, height: 1.5)),
      ],
    );
  }
  String _duration(Duration d) => "${d.inHours.toString().padLeft(2, '0')}:${(d.inMinutes % 60).toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}";
}

class AdhkarPage extends StatefulWidget { const AdhkarPage({super.key}); @override State<AdhkarPage> createState()=>_AdhkarPageState(); }
class _AdhkarPageState extends State<AdhkarPage>{
 int count=0;
 static const _counterKey='adhkar_tasbih_count';
 @override void initState(){super.initState(); _loadCount(); _refreshAdhkarHomeWidget();}
 Future<void> _loadCount() async {
   final prefs=await SharedPreferences.getInstance();
   if(!mounted)return;
   setState(()=>count=prefs.getInt(_counterKey)??0);
 }
 Future<void> _saveCount(int value) async {
   final prefs=await SharedPreferences.getInstance();
   await prefs.setInt(_counterKey,value);
 }
 Future<void> _incrementCount() async {
   final next=count+1;
   setState(()=>count=next);
   await _saveCount(next);
 }
 Future<void> _resetCount() async {
   setState(()=>count=0);
   await _saveCount(0);
 }
 final groups=<String,List<String>>{
  'أذكار الصباح':['أصبحنا وأصبح الملك لله، والحمد لله، لا إله إلا الله وحده لا شريك له.','اللهم بك أصبحنا وبك أمسينا وبك نحيا وبك نموت وإليك النشور.','رضيت بالله رباً، وبالإسلام ديناً، وبمحمد صلى الله عليه وسلم نبياً.'],
  'أذكار المساء':['أمسينا وأمسى الملك لله، والحمد لله، لا إله إلا الله وحده لا شريك له.','اللهم بك أمسينا وبك أصبحنا وبك نحيا وبك نموت وإليك المصير.','رضيت بالله رباً، وبالإسلام ديناً، وبمحمد صلى الله عليه وسلم نبياً.'],
  'أذكار بعد الصلاة':['أستغفر الله. (ثلاثاً)','اللهم أنت السلام ومنك السلام، تباركت يا ذا الجلال والإكرام.','سبحان الله (33)، والحمد لله (33)، والله أكبر (33).'],
  'أذكار النوم والاستيقاظ':['باسمك اللهم أموت وأحيا.','الحمد لله الذي أحيانا بعدما أماتنا وإليه النشور.']
 };
 @override Widget build(BuildContext context)=>ListView(padding:const EdgeInsets.all(18),children:[
  const Text('الأذكار والتسبيح',style:TextStyle(fontSize:24,fontWeight:FontWeight.bold,color:dark)),
  for(final entry in groups.entries) Card(
   color: Colors.white, elevation: 0, margin: const EdgeInsets.only(bottom: 12),
   child: Padding(padding: const EdgeInsets.all(16), child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
     Text(entry.key, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: dark)),
     const SizedBox(height: 10),
     for(final z in entry.value) Container(
      margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: cream, borderRadius: BorderRadius.circular(14)),
      child: Text(z, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, height: 1.9, color: dark)),
     ),
    ],
   )),
  ),
  const SizedBox(height:12),
  Container(padding:const EdgeInsets.all(22),decoration:BoxDecoration(color:green,borderRadius:BorderRadius.circular(22)),child:Column(children:[
   const Text('عداد التسبيح',style:TextStyle(color:Colors.white,fontSize:20)),
   Text('$count',style:const TextStyle(color:gold,fontSize:48,fontWeight:FontWeight.bold)),
   FilledButton(onPressed:_incrementCount,style:FilledButton.styleFrom(backgroundColor:gold,foregroundColor:dark),child:const Text('سبّح')),
   TextButton(onPressed:_resetCount,child:const Text('تصفير العداد',style:TextStyle(color:Colors.white))),
  ]))
 ]);
}

class InfoPage extends StatefulWidget {
  const InfoPage({super.key});
  @override State<InfoPage> createState() => _InfoPageState();
}
class _InfoPageState extends State<InfoPage> with WidgetsBindingObserver {
  double? bearing;
  double? heading;
  String status = 'جارٍ تحديد موقعك...';
  StreamSubscription<CompassEvent>? compassSub;
  static const double kaabaLat = 21.4225;
  static const double kaabaLon = 39.8262;

  @override void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startCompass();
    _loadLocation();
  }
  @override void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    compassSub?.cancel();
    super.dispose();
  }
  @override void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _loadLocation();
  }
  void _startCompass() {
    compassSub?.cancel();
    compassSub = FlutterCompass.events?.listen((event) {
      if (!mounted) return;
      setState(() => heading = event.heading);
    });
  }
  Future<void> _loadLocation() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw Exception('فعّل GPS لمعرفة اتجاه القبلة.');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        throw Exception('اسمح للتطبيق باستعمال الموقع.');
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 25)),
      );
      final lat1 = p.latitude * math.pi / 180;
      final lat2 = kaabaLat * math.pi / 180;
      final dLon = (kaabaLon - p.longitude) * math.pi / 180;
      final y = math.sin(dLon);
      final x = math.cos(lat1) * math.tan(lat2) - math.sin(lat1) * math.cos(dLon);
      final angle = (math.atan2(y, x) * 180 / math.pi + 360) % 360;
      if (mounted) setState(() { bearing = angle; status = 'وجّه السهم نحو القبلة'; });
    } catch (e) {
      if (mounted) setState(() => status = e.toString().replaceFirst('Exception: ', ''));
    }
  }
  @override Widget build(BuildContext context) {
    final ready = bearing != null && heading != null;
    final rotation = ready ? (bearing! - heading!) * math.pi / 180 : 0.0;
    return Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(
      mainAxisSize: MainAxisSize.min, children: [
        const Text('اتجاه القبلة', style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold, color: dark)),
        const SizedBox(height: 14),
        Text(status, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
        const SizedBox(height: 28),
        Container(width: 300, padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF063F35), Color(0xFF08745D)], begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(30), border: Border.all(color: gold, width: 1.5), boxShadow: [BoxShadow(color: dark.withValues(alpha: .18), blurRadius: 20, offset: const Offset(0, 8))]),
          child: Column(children: [
            const Text('بوصلة القبلة', style: TextStyle(color: Color(0xFFE8CB83), fontWeight: FontWeight.bold, fontSize: 17)),
            const SizedBox(height: 12),
            Container(width: 250, height: 250, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: .08), border: Border.all(color: gold, width: 3), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .16), blurRadius: 14)]),
              child: Stack(alignment: Alignment.center, children: [
                const Positioned(top: 16, child: Text('شمال', style: TextStyle(color: Color(0xFFE8CB83), fontWeight: FontWeight.bold))),
                const Positioned(bottom: 16, child: Text('جنوب', style: TextStyle(color: Color(0xFFE8CB83)))),
                const Positioned(left: 18, child: Text('غرب', style: TextStyle(color: Color(0xFFE8CB83)))),
                const Positioned(right: 18, child: Text('شرق', style: TextStyle(color: Color(0xFFE8CB83)))),
                if (ready) Transform.rotate(angle: rotation, child: const Icon(Icons.navigation_rounded, size: 126, color: Color(0xFFE8CB83))) else const Icon(Icons.explore_rounded, size: 105, color: Color(0xFFE8CB83)),
                Container(width: 48, height: 48, decoration: BoxDecoration(shape: BoxShape.circle, color: dark, border: Border.all(color: gold, width: 2)), child: const Icon(Icons.mosque_rounded, color: gold, size: 27)),
              ])),
            const SizedBox(height: 12),
            Text(ready ? 'اتجاه القبلة ' + bearing!.round().toString() + '°' : 'ننتظر إشارة البوصلة...', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
          ])),
        const SizedBox(height: 18),
        if (bearing != null) Text('زاوية القبلة: ${bearing!.round()}°', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        if (heading == null) const Text('حرّك الهاتف بشكل رقم 8 لمعايرة البوصلة.', textAlign: TextAlign.center),
        const SizedBox(height: 12),
        OutlinedButton.icon(onPressed: _loadLocation, icon: const Icon(Icons.my_location), label: const Text('تحديث الموقع')),
        const Text('أبعد الهاتف عن المغناطيس والأجهزة المعدنية للحصول على قراءة أدق.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.black54)),
      ],
    )));
  }
}
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override State<SettingsPage> createState() => _SettingsPageState();
}
class _SettingsPageState extends State<SettingsPage> {
  bool overlayEnabled = false;
  bool checking = false;
  String overlayMessage = 'يمكن عرض ذكر صغير فوق التطبيقات بعد منح الإذن يدوياً.';
  Future<void> _enableOverlay() async {
    setState(() { checking = true; overlayMessage = 'جارٍ التحقق من إذن الظهور فوق التطبيقات...'; });
    try {
      final granted = await _overlayChannel.invokeMethod<bool>('hasOverlayPermission') ?? false;
      if (!granted) {
        await _overlayChannel.invokeMethod('requestOverlayPermission');
        if (mounted) setState(() => overlayMessage = 'فعّل «السماح بالظهور فوق التطبيقات» ثم ارجع واضغط تشغيل الذكر العائم.');
        return;
      }
      await _overlayChannel.invokeMethod('startOverlay');
      if (mounted) setState(() { overlayEnabled = true; overlayMessage = 'الذكر العائم يعمل. يمكنك إيقافه من هنا.'; });
    } on PlatformException catch (e) {
      if (mounted) setState(() => overlayMessage = 'تعذر تشغيل الذكر العائم: ${e.message ?? "خطأ غير معروف"}');
    } finally {
      if (mounted) setState(() => checking = false);
    }
  }
  Future<void> _disableOverlay() async {
    try {
      await _overlayChannel.invokeMethod('stopOverlay');
      if (mounted) setState(() { overlayEnabled = false; overlayMessage = 'تم إيقاف الذكر العائم.'; });
    } on PlatformException catch (e) {
      if (mounted) setState(() => overlayMessage = 'تعذر الإيقاف: ${e.message ?? ""}');
    }
  }
  @override Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(20), children: [
      const Text('الإعدادات', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: dark)),
      const Card(child: ListTile(leading: Icon(Icons.gps_fixed, color: green), title: Text('الموقع التلقائي'),
        subtitle: Text('يتم تحديث الموقع عند فتح التطبيق أو العودة إليه. لا يُرسل موقعك إلى خادم خارجي.'))),
      Card(color: Colors.white, child: ListTile(leading: const Icon(Icons.widgets, color: green),
        title: const Text('أذكار على الشاشة الرئيسية'),
        subtitle: const Text('أضف ويدجت الصلوات من قائمة Widgets في هاتفك.'),
        trailing: const Icon(Icons.touch_app, color: gold),
        onTap: () => showDialog<void>(context: context, builder: (context) => AlertDialog(
          title: const Text('إضافة ويدجت الأذكار'),
          content: const Text('اضغط مطولاً على مكان فارغ في الشاشة الرئيسية، ثم اختر الأدوات أو Widgets، وابحث عن «الصلوات» وأضف بطاقة الأذكار.'),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('حسناً'))],
        )))),
      Card(color: Colors.white, child: Padding(padding: const EdgeInsets.all(16), child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Row(children: [Icon(Icons.auto_awesome, color: green), SizedBox(width: 10), Text('الذكر العائم فوق التطبيقات', style: TextStyle(fontWeight: FontWeight.bold))]),
          const SizedBox(height: 8), Text(overlayMessage, style: const TextStyle(height: 1.5)),
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: checking ? null : (overlayEnabled ? _disableOverlay : _enableOverlay),
            icon: checking ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(overlayEnabled ? Icons.stop_circle : Icons.play_circle),
            label: Text(checking ? 'يرجى الانتظار' : (overlayEnabled ? 'إيقاف الذكر العائم' : 'تفعيل الذكر العائم')),
          )),
          const Text('هذا الإذن اختياري، ويُستخدم فقط لإظهار بطاقة الذكر. يمكنك إيقافها متى شئت.', style: TextStyle(fontSize: 12, color: Colors.black54)),
        ]))),
      Card(color: Colors.white, child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [Icon(Icons.schedule, color: green), SizedBox(width: 10), Text('شكل الساعة', style: TextStyle(fontWeight: FontWeight.bold))]),
        const SizedBox(height: 10),
        ValueListenableBuilder<String>(valueListenable: clockStyle, builder: (context, style, _) => SegmentedButton<String>(
          segments: const [ButtonSegment(value: 'digital', label: Text('رقمية'), icon: Icon(Icons.av_timer)), ButtonSegment(value: 'analog', label: Text('عقارب'), icon: Icon(Icons.watch_later_outlined)), ButtonSegment(value: 'minimal', label: Text('بسيطة'), icon: Icon(Icons.more_time))],
          selected: {style}, onSelectionChanged: (value) async { clockStyle.value = value.first; final prefs = await SharedPreferences.getInstance(); await prefs.setString('clock_style', value.first); })),
      ]))),
      Card(color: Colors.white, child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [Icon(Icons.volume_up, color: green), SizedBox(width: 10), Text('اختيار صوت الأذان', style: TextStyle(fontWeight: FontWeight.bold))]),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(value: selectedAdhanSound, decoration: const InputDecoration(labelText: 'صوت المؤذن', border: OutlineInputBorder()),
          items: adhanSoundLabels.entries.map((e) => DropdownMenuItem<String>(value: e.key, child: Text(e.value))).toList(),
          onChanged: (value) async { if (value == null) return; selectedAdhanSound = value; final prefs = await SharedPreferences.getInstance(); await prefs.setString('adhan_sound', value); if (mounted) setState(() {}); if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ الصوت. أوقف التنبيهات ثم فعّلها مجدداً لتطبيقه.'))); }),
        const SizedBox(height: 10),
        SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: () async { try { await PrayerNotificationManager.previewSelectedAdhan(); } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')))); } }, icon: const Icon(Icons.play_arrow), label: const Text('استمع للصوت'))),
        const SizedBox(height: 6), const Text('الصوت المختار يُستعمل في تنبيهات الصلاة. بعد تغييره، أعد تفعيل التنبيهات لتحديث المواعيد.', style: TextStyle(fontSize: 12, color: Colors.black54)),
      ]))),
      const Card(child: ListTile(leading: Icon(Icons.volume_up), title: Text('تنبيهات الصلاة'), subtitle: Text('تُفعّل من صفحة الصلاة، ويمكنك تغيير صوت الأذان من الإعدادات.'))),
      const Card(child: ListTile(leading: Icon(Icons.calculate), title: Text('طريقة الحساب'),
        subtitle: Text('رابطة العالم الإسلامي - قابلة للتغيير.'))),
      const Card(child: ListTile(leading: Icon(Icons.shield_outlined, color: green), title: Text('الخصوصية'),
        subtitle: Text('لا يتطلب التطبيق حساباً، ولا يرسل إحداثيات GPS إلى خادم خارجي.'))),
    ]);
  }
}


class ClockCard extends StatelessWidget {
  final String style; final DateTime now;
  const ClockCard({super.key, required this.style, required this.now});
  String get time => now.hour.toString().padLeft(2, '0') + ':' + now.minute.toString().padLeft(2, '0');
  @override Widget build(BuildContext context) {
    final color = style == 'minimal' ? dark : Colors.white;
    return Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: style == 'minimal' ? const Color(0xFFF0EBDD) : dark, borderRadius: BorderRadius.circular(22), border: Border.all(color: gold, width: 1.2)),
      child: Row(children: [
        if (style == 'analog') SizedBox(width: 84, height: 84, child: CustomPaint(painter: MiniClockPainter(now: now)))
        else Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('الساعة الآن', style: TextStyle(color: color.withValues(alpha: .7), fontSize: 13)),
          Text(style == 'minimal' ? time : time + ':' + now.second.toString().padLeft(2, '0'), style: TextStyle(color: color, fontSize: 34, fontWeight: FontWeight.bold)),
          Text(now.year.toString() + '/' + now.month.toString().padLeft(2, '0') + '/' + now.day.toString().padLeft(2, '0'), style: TextStyle(color: color.withValues(alpha: .7), fontSize: 12)),
        ])),
        if (style == 'analog') Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [const Text('الوقت الآن', style: TextStyle(color: Colors.white70)), Text(time, style: const TextStyle(color: Colors.white, fontSize: 27, fontWeight: FontWeight.bold)), const Text('ساعة محلية', style: TextStyle(color: Colors.white70, fontSize: 12))]))
        else const Icon(Icons.access_time_filled, color: gold, size: 30),
      ]));
  }
}

class MiniClockPainter extends CustomPainter {
  final DateTime now; MiniClockPainter({required this.now});
  @override void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2); final r = size.width * .46;
    canvas.drawCircle(c, r, Paint()..color = Colors.white);
    canvas.drawCircle(c, r, Paint()..color = gold..style = PaintingStyle.stroke..strokeWidth = 3);
    for (var i = 0; i < 12; i++) { final a = i * math.pi / 6 - math.pi / 2; final p1 = c + Offset(math.cos(a) * r * .78, math.sin(a) * r * .78); final p2 = c + Offset(math.cos(a) * r * .9, math.sin(a) * r * .9); canvas.drawLine(p1, p2, Paint()..color = dark..strokeWidth = 2.2..strokeCap = StrokeCap.round); }
    void hand(double angle, double length, double width, Color color) { final end = c + Offset(math.cos(angle - math.pi / 2) * length, math.sin(angle - math.pi / 2) * length); canvas.drawLine(c, end, Paint()..color = color..strokeWidth = width..strokeCap = StrokeCap.round); }
    hand((now.hour % 12 + now.minute / 60) * math.pi / 6, r * .48, 4, dark); hand(now.minute * math.pi / 30, r * .68, 2.8, green); canvas.drawCircle(c, 4, Paint()..color = gold);
  }
  @override bool shouldRepaint(covariant MiniClockPainter oldDelegate) => oldDelegate.now.second != now.second;
}

import 'dart:async';
import 'dart:math' as math;
import 'package:flutter_compass/flutter_compass.dart';
import 'package:audioplayers/audioplayers.dart';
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
import 'package:vector_math/vector_math_64.dart' show Matrix4;

final ValueNotifier<String> clockStyle = ValueNotifier<String>('digital');
final ValueNotifier<ThemeMode> appThemeMode = ValueNotifier<ThemeMode>(ThemeMode.dark);
String selectedAdhanSound = 'adhan_beautiful';
const List<String> iqamaPrayerKeys = ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha'];
const List<String> iqamaPrayerNames = ['الفجر', 'الظهر', 'العصر', 'المغرب', 'العشاء'];
List<int> iqamaDelaysMinutes = [20, 10, 10, 5, 10];
const Map<String, String> adhanSoundLabels = {
  'adhan_beautiful': 'أذان هادئ',
  'adhan_classic': 'أذان تقليدي',
  'adhan_makkah': 'أذان مكة المكرمة',
  'adhan_madinah': 'أذان المدينة المنورة',
};

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  clockStyle.value = prefs.getString('clock_style') ?? 'digital';
  appThemeMode.value = (prefs.getBool('dark_mode') ?? true) ? ThemeMode.dark : ThemeMode.light;
  selectedAdhanSound = prefs.getString('adhan_sound') ?? 'adhan_beautiful';
  iqamaDelaysMinutes = List<int>.generate(5, (i) => prefs.getInt('iqama_delay_${iqamaPrayerKeys[i]}') ?? [20, 10, 10, 5, 10][i]);
  await _refreshAdhkarHomeWidget();
  await PrayerNotificationManager.initialize();
  runApp(const AlsalawatApp());
  // Enable daily adhkar notifications by default after Android's permission prompt.
  if (await PrayerNotificationManager.requestPermission()) {
    await PrayerNotificationManager.scheduleAdhkarReminders();
  }
}


const _hijriMonths = ['محرّم','صفر','ربيع الأول','ربيع الآخر','جمادى الأولى','جمادى الآخرة','رجب','شعبان','رمضان','شوّال','ذو القعدة','ذو الحجة'];
class _Hijri {
  final int year, month, day;
  const _Hijri(this.year,this.month,this.day);
  static int _jd(DateTime d) { final a=(14-d.month)~/12, y=d.year+4800-a, m=d.month+12*a-3; return d.day+(153*m+2)~/5+365*y+y~/4-y~/100+y~/400-32045; }
  static int _toJd(int y,int m,int d)=>d+(59*(m-1)+1)~/2+(y-1)*354+(3+11*y)~/30+1948440-1;
  factory _Hijri.from(DateTime date) {
    final jd=_jd(date); var y=(30*(jd-1948440)+10646)~/10631;
    var m=((jd-29-_toJd(y,1,1))/29.5).ceil()+1;
    if(m<1)m=1;if(m>12)m=12;
    while(m>1&&_toJd(y,m,1)>jd){m--;} while(m<12&&_toJd(y,m+1,1)<=jd){m++;}
    return _Hijri(y,m,jd-_toJd(y,m,1)+1);
  }
}
class HijriCalendarCard extends StatelessWidget {
  const HijriCalendarCard({super.key});
  @override Widget build(BuildContext context) {
    final h=_Hijri.from(DateTime.now());
    return Container(width:double.infinity,padding:const EdgeInsets.symmetric(horizontal:20,vertical:18),
      decoration:BoxDecoration(gradient:const LinearGradient(begin:Alignment.topRight,end:Alignment.bottomLeft,colors:[Color(0xFF123F83),Color(0xFF061B46),Color(0xFF03112F)]),
        borderRadius:BorderRadius.circular(24),border:Border.all(color:gold,width:1.2),
        boxShadow:[BoxShadow(color:dark.withValues(alpha:.2),blurRadius:18,offset:const Offset(0,8))]),
      child:Row(children:[
        Container(width:52,height:52,decoration:BoxDecoration(shape:BoxShape.circle,gradient:const LinearGradient(colors:[Color(0xFFFFE9AE),Color(0xFFD8B66A)])),child:const Icon(Icons.nightlight_round,color:dark,size:29)),
        const SizedBox(width:15),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          const Text('التاريخ الهجري',style:TextStyle(color:Color(0xFFD8E8E1),fontSize:12,fontWeight:FontWeight.w600)),
          const SizedBox(height:5),
          Text('${h.day} ${_hijriMonths[h.month-1]}',style:const TextStyle(color:Color(0xFFFFE7A7),fontSize:21,fontWeight:FontWeight.w900)),
          const SizedBox(height:2),
          Text('${h.year} هـ',style:const TextStyle(color:Colors.white,fontSize:17,fontWeight:FontWeight.bold)),
        ])),
        const Icon(Icons.auto_awesome,color:gold,size:22),
      ]));
  }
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
    // Replace only prayer and iqama alarms; do not cancel adhkar reminders.
    for (var day = 0; day < 7; day++) {
      for (var i = 0; i < 5; i++) {
        await _plugin.cancel(41000 + day * 10 + i);
        await _plugin.cancel(42000 + day * 10 + i);
      }
    }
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
        if (when.isAfter(now)) {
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
        final iqamaWhen = when.add(Duration(minutes: iqamaDelaysMinutes[i]));
        if (iqamaWhen.isAfter(now)) {
          await _plugin.zonedSchedule(
            42000 + day * 10 + i,
            'حان وقت إقامة صلاة ${prayerNames[i]}',
            'حان وقت الإقامة. استعد للصلاة.',
            tz.TZDateTime.from(iqamaWhen, tz.local),
            NotificationDetails(android: AndroidNotificationDetails(
              'iqama_channel_v2', 'الإقامة التلقائية',
              channelDescription: 'صوت الإقامة بعد المدة المحددة لكل صلاة',
              sound: const RawResourceAndroidNotificationSound('iqama'),
              playSound: true,
              audioAttributesUsage: AudioAttributesUsage.alarm,
              importance: Importance.max,
              priority: Priority.high,
            )),
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          );
          scheduled++;
        }
      }
    }
    return scheduled;
  }

  static Future<void> scheduleAdhkarReminders() async {
    if (!ready) await initialize();
    if (!ready) return;
    // Recurring local reminders display the dhikr itself, not just a prompt to open the app.
    final now = tz.TZDateTime.now(tz.local);
    final reminders = <({int id, int hour, int minute, String title, String body})>[
      (id: 43001, hour: 7, minute: 0, title: 'أذكار الصباح 🌅',
        body: 'أصبحنا وأصبح الملك لله، والحمد لله. سبحان الله وبحمده، سبحان الله العظيم.'),
      (id: 43002, hour: 9, minute: 0, title: 'ذِكر الصباح',
        body: 'لا إله إلا الله وحده لا شريك له، له الملك وله الحمد وهو على كل شيء قدير.'),
      (id: 43003, hour: 17, minute: 0, title: 'أذكار المساء 🌙',
        body: 'أمسينا وأمسى الملك لله، والحمد لله. أستغفر الله العظيم وأتوب إليه.'),
      (id: 43004, hour: 19, minute: 0, title: 'ذِكر المساء',
        body: 'سبحان الله، والحمد لله، ولا إله إلا الله، والله أكبر. اللهم صل وسلم على نبينا محمد.'),
    ];
    for (final reminder in reminders) {
      var first = tz.TZDateTime(tz.local, now.year, now.month, now.day,
          reminder.hour, reminder.minute);
      if (!first.isAfter(now)) {
        first = first.add(const Duration(days: 1));
      }
      await _plugin.zonedSchedule(
        reminder.id,
        reminder.title,
        reminder.body,
        first,
        NotificationDetails(
          android: AndroidNotificationDetails(
            'adhkar_reminders_v1',
            'تنبيهات الأذكار',
            channelDescription: 'أذكار الصباح والمساء تظهر في الإشعارات تلقائياً',
            importance: Importance.high,
            priority: Priority.high,
            playSound: true,
            styleInformation: BigTextStyleInformation(reminder.body),
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    }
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

  static Future<void> cancelPrayerReminders() async {
    // Cancel only prayer and iqama alarms; preserve recurring adhkar reminders.
    for (var day = 0; day < 7; day++) {
      for (var i = 0; i < 5; i++) {
        await _plugin.cancel(41000 + day * 10 + i);
        await _plugin.cancel(42000 + day * 10 + i);
      }
    }
  }
}


const green = Color(0xFF082B63), dark = Color(0xFF061B46), gold = Color(0xFFD8B66A), cream = Color(0xFFF7F5EF);

class AlsalawatApp extends StatelessWidget {
  const AlsalawatApp({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
    valueListenable: appThemeMode,
    builder: (context, mode, _) => MaterialApp(
      title: 'صلاتي', debugShowCheckedModeBanner: false,
      themeMode: mode,
      theme: ThemeData(useMaterial3: true, brightness: Brightness.light,
        scaffoldBackgroundColor: cream, colorScheme: ColorScheme.fromSeed(seedColor: green)),
      darkTheme: ThemeData(useMaterial3: true, brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF07152F),
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF6CA8F0), brightness: Brightness.dark),
        cardColor: const Color(0xFF101F3A), dividerColor: const Color(0xFF283B5C)),
      home: const MainScreen()));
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
      bottomNavigationBar: tab == 0 ? null : SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.fromLTRB(14, 4, 14, 12),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          decoration: BoxDecoration(
            gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
              colors: [Color(0xFF123B78), Color(0xFF041634)]),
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
    setState(() { busy = true; message = 'نفحص إعدادات الموقع...'; });
    try {
      final enabled = await Geolocator.isLocationServiceEnabled().timeout(const Duration(seconds: 4));
      if (!enabled) {
        if (mounted) setState(() => message = 'خدمة الموقع مطفأة');
        final enable = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('تفعيل GPS'),
            content: const Text('الموقع مطفأ. افتح إعدادات الموقع لتفعيله، وسيحدّث التطبيق المواقيت تلقائياً عند الرجوع.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('ليس الآن')),
              FilledButton.icon(
                onPressed: () => Navigator.pop(dialogContext, true),
                icon: const Icon(Icons.location_on_rounded),
                label: const Text('فتح إعدادات الموقع'),
              ),
            ],
          ),
        );
        if (enable == true) await Geolocator.openLocationSettings();
        return;
      }
      var permission = await Geolocator.checkPermission().timeout(const Duration(seconds: 4));
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission().timeout(const Duration(seconds: 20));
      }
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        throw Exception('إذن الموقع مرفوض. افتح إعدادات التطبيق واسمح بالموقع أثناء الاستخدام.');
      }

      Position? cached;
      try {
        cached = await Geolocator.getLastKnownPosition().timeout(const Duration(seconds: 3));
      } catch (_) {}
      if (cached != null) {
        await _applyPosition(cached);
        if (mounted) setState(() => message = 'نعرض آخر موقع محفوظ ونحاول تحديثه...');
      }

      // Give a cold GPS fix enough time; the first fix can take longer outdoors
      // or after Location has been disabled for a while.
      Position? fresh;
      try {
        fresh = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 35),
          ),
        ).timeout(const Duration(seconds: 38));
      } catch (_) {
        // Fall back to a quicker, less precise provider if a high-accuracy fix
        // is unavailable on this device.
        try {
          fresh = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.medium,
              timeLimit: Duration(seconds: 22),
            ),
          ).timeout(const Duration(seconds: 25));
        } catch (_) {}
      }
      if (fresh != null) {
        await _applyPosition(fresh);
        _watchLocation();
      } else if (cached != null) {
        if (mounted) setState(() => message = 'نعرض آخر موقع محفوظ. لم تصل إشارة GPS جديدة؛ فعّل دقة الموقع وجرّب في الخارج ثم اضغط تحديث الموقع.');
        _watchLocation();
      } else {
        throw Exception('ما قدرناش نجيبو الموقع. فعّل GPS ودقة الموقع من إعدادات Google، اسمح بصلاحية الموقع، وجرّب في الخارج ثم أعد المحاولة.');
      }
    } catch (e) {
      if (mounted) setState(() => message = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _applyPosition(Position pos) async {
    var label='موقعك الحالي';
    try { final marks=await placemarkFromCoordinates(pos.latitude,pos.longitude).timeout(const Duration(seconds: 4)); if(marks.isNotEmpty){final x=marks.first; final a=[x.locality,x.administrativeArea,x.country].where((v)=>v!=null&&v.trim().isNotEmpty).toSet(); if(a.isNotEmpty)label=a.join('، ');} } catch(_){}
    final coords=Coordinates(pos.latitude,pos.longitude);
    final params=CalculationMethod.muslim_world_league.getParameters();
    params.madhab=Madhab.shafi;
    final t=PrayerTimes.today(coords,params);
    if(!mounted)return;
    final savedLocation = await SharedPreferences.getInstance();
    await savedLocation.setDouble('last_latitude', pos.latitude);
    await savedLocation.setDouble('last_longitude', pos.longitude);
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
    // Prayer reminders are enabled by default; users can still turn them off.
    final enabled = prefs.getBool('prayer_reminders_enabled') ?? true;
    if (prefs.getBool('prayer_reminders_enabled') == null) {
      await prefs.setBool('prayer_reminders_enabled', true);
    }
    setState(() => remindersEnabled = enabled);
    // Location may have finished loading before this preference did.
    if (enabled && times.isNotEmpty) {
      final latitude = prefs.getDouble('last_latitude');
      final longitude = prefs.getDouble('last_longitude');
      if (latitude != null && longitude != null) {
        try {
          final count = await PrayerNotificationManager.schedulePrayerReminders(latitude, longitude);
          if (mounted) setState(() => reminderMessage = 'تم إعداد $count تنبيهاً للأيام السبعة القادمة.');
        } catch (_) {
          if (mounted) setState(() => reminderMessage = 'تعذر إعداد تنبيهات الصلاة؛ تحقق من إذن الإشعارات.');
        }
      }
    }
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
        final prefs = await SharedPreferences.getInstance();
        // Use the last confirmed coordinates first so scheduling works offline.
        var latitude = prefs.getDouble('last_latitude');
        var longitude = prefs.getDouble('last_longitude');
        if (latitude == null || longitude == null) {
          final position = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: 35),
            ),
          ).timeout(const Duration(seconds: 38));
          latitude = position.latitude;
          longitude = position.longitude;
          await prefs.setDouble('last_latitude', latitude);
          await prefs.setDouble('last_longitude', longitude);
        }
        final count = await PrayerNotificationManager.schedulePrayerReminders(latitude, longitude);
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
    final h = _Hijri.from(now);
    final hijriDate = h.day.toString() + ' ' + _hijriMonths[h.month - 1] + ' ' + h.year.toString() + ' هـ';
    final gregorianDate = now.day.toString() + '/' + now.month.toString() + '/' + now.year.toString();
    const navy = Color(0xFF061A3B);
    const goldLight = Color(0xFFFFD778);

    Widget tile(IconData icon, String label, VoidCallback action) => InkWell(
      onTap: action, borderRadius: BorderRadius.circular(19),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 5),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF174780), Color(0xFF06152F), Color(0xFF030D20)],
            begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFFD8B66A).withValues(alpha: .82), width: 1.15),
          boxShadow: [BoxShadow(color: gold.withValues(alpha: .13), blurRadius: 13, offset: const Offset(0, 5)),
            BoxShadow(color: Colors.black.withValues(alpha: .28), blurRadius: 10, offset: const Offset(0, 4))],
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, color: goldLight, size: 26), const SizedBox(height: 5),
          Text(label, textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
      ),
    );

    return Container(
      decoration: const BoxDecoration(gradient: LinearGradient(
        begin: Alignment.topCenter, end: Alignment.bottomCenter,
        colors: [Color(0xFF071B3B), Color(0xFF092B5A), Color(0xFF031329)])),
      child: ListView(padding: const EdgeInsets.fromLTRB(17, 12, 17, 28), children: [
        Row(children: [
          IconButton(onPressed: () => showDialog<void>(context: context, builder: (ctx) => AlertDialog(
            title: const Text('تنبيهات صلاتي'), content: Text(reminderMessage),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق'))],
          )), icon: const Icon(Icons.notifications_active_rounded, color: goldLight, size: 25)),
          const Spacer(),
          Column(children: [
            SizedBox(width: 82, height: 82, child: CustomPaint(painter: GoldenMosqueLogoPainter())),
            const SizedBox(height: 3),
            const Text('صلاتي', style: TextStyle(color: Color(0xFFFFD778), fontSize: 36, letterSpacing: 1.2, fontWeight: FontWeight.w900,
              shadows: [Shadow(color: Color(0xFFB87919), blurRadius: 12, offset: Offset(1, 4))])),
            const Text('رفيقك في كل صلاة', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
          ]),
          const Spacer(),
          IconButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsPage())),
            icon: const Icon(Icons.settings_rounded, color: Colors.white, size: 27)),
        ]),
        const SizedBox(height: 15),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          decoration: BoxDecoration(color: const Color(0xCC0B2A59),
            borderRadius: BorderRadius.circular(19), border: Border.all(color: gold.withValues(alpha: .55))),
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(hijriDate, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14)),
              const SizedBox(height: 4),
              const Text('التاريخ الهجري', style: TextStyle(color: Colors.white60, fontSize: 10)),
            ])),
            const Icon(Icons.calendar_month_rounded, color: goldLight, size: 29),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(gregorianDate, textAlign: TextAlign.end, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
              const SizedBox(height: 4),
              const Text('التاريخ الميلادي', style: TextStyle(color: Colors.white60, fontSize: 10)),
            ])),
          ]),
        ),
        const SizedBox(height: 17),
        Container(
          padding: const EdgeInsets.all(19),
          decoration: BoxDecoration(
            gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
              colors: [Color(0xFF173F78), Color(0xFF071A3A), Color(0xFF041329)]),
            borderRadius: BorderRadius.circular(25), border: Border.all(color: gold.withValues(alpha: .8), width: 1.2),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .28), blurRadius: 20, offset: const Offset(0, 8))]),
          child: Stack(children: [
            Positioned(left: 0, right: 0, bottom: 0, height: 132,
              child: Opacity(opacity: .78, child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.asset('assets/images/salaty_mosque_bg.png', fit: BoxFit.cover)))),
            Positioned(left: 0, right: 0, bottom: 0, height: 132,
              child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
                  colors: [navy.withValues(alpha: .05), navy.withValues(alpha: .76)]))))),
            Padding(padding: const EdgeInsets.all(1), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('مواقيت الصلاة القادمة', style: TextStyle(color: Colors.white70, fontSize: 14)),
            const SizedBox(height: 9),
            if (next != null) Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(next.key, style: const TextStyle(color: goldLight, fontSize: 24, fontWeight: FontWeight.w900)),
                Text(fmt(next.value), style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w900)),
              ])),
              Column(children: [
                const Icon(Icons.nightlight_round, color: goldLight, size: 34),
                const Text('المتبقي', style: TextStyle(color: Colors.white70, fontSize: 11)),
                Text(countdown, style: const TextStyle(color: goldLight, fontSize: 17, fontWeight: FontWeight.w900)),
              ]),
            ]) else const Text('حدّد موقعك لعرض الصلاة القادمة', style: TextStyle(color: Colors.white)),
            const SizedBox(height: 12),
            Row(children: [
              const Icon(Icons.location_on_rounded, color: goldLight, size: 16), const SizedBox(width: 5),
              Expanded(child: Text(city, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 12))),
              if (busy) const SizedBox(width: 14, height: 14,
                child: CircularProgressIndicator(strokeWidth: 2, color: goldLight)),
            ]),
            const SizedBox(height: 14),
            SizedBox(width: double.infinity, child: FilledButton.icon(
              onPressed: () => showModalBottomSheet<void>(
                context: context, backgroundColor: navy, isScrollControlled: true,
                shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
                builder: (ctx) => SafeArea(child: Padding(padding: const EdgeInsets.all(20),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text('مواقيت الصلاة', style: TextStyle(color: goldLight, fontSize: 21, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    ...times.map((t) => ListTile(
                      leading: const Icon(Icons.access_time_rounded, color: goldLight),
                      title: Text(t.key, style: const TextStyle(color: Colors.white)),
                      trailing: Text(fmt(t.value), style: const TextStyle(color: goldLight, fontWeight: FontWeight.bold)),
                    )),
                  ]))),
              ),
              icon: const Icon(Icons.calendar_month_rounded), label: const Text('عرض جميع المواقيت'),
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF08B85A),
                foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28))),
            )),
            ])),
          ]),
        ),
        const SizedBox(height: 19),
        const Text('خدمات صلاتي', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
        const SizedBox(height: 11),
        GridView.count(crossAxisCount: 3, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12, crossAxisSpacing: 10, childAspectRatio: 1.34,
          children: [
            tile(Icons.access_time_filled_rounded, 'مواقيت الصلاة', () => showModalBottomSheet<void>(
              context: context, backgroundColor: navy, isScrollControlled: true,
              shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
              builder: (ctx) => SafeArea(child: Padding(padding: const EdgeInsets.all(20),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('مواقيت الصلاة', style: TextStyle(color: goldLight, fontSize: 21, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  ...times.map((t) => ListTile(
                    leading: const Icon(Icons.access_time_rounded, color: goldLight),
                    title: Text(t.key, style: const TextStyle(color: Colors.white)),
                    trailing: Text(fmt(t.value), style: const TextStyle(color: goldLight, fontWeight: FontWeight.bold)),
                  )),
                ]))),
            )),
            tile(Icons.volume_up_rounded, 'الأذان والإقامة', () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SettingsPage()))),
            tile(Icons.explore_rounded, 'القبلة', () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const InfoPage()))),
            tile(Icons.auto_awesome_rounded, 'الأذكار', () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AdhkarPage()))),
            tile(Icons.calendar_month_rounded, 'التقويم الهجري', () => showDialog<void>(
              context: context, builder: (ctx) => AlertDialog(
                title: const Text('التاريخ الهجري'), content: Text(hijriDate),
                actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('حسناً'))],
              ))),
            tile(Icons.settings_rounded, 'الإعدادات', () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SettingsPage()))),
          ]),
        const SizedBox(height: 17),
        Container(padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0xCC0B2A59), borderRadius: BorderRadius.circular(18),
            border: Border.all(color: gold.withValues(alpha: .35))),
          child: Row(children: [
            const Icon(Icons.gps_fixed_rounded, color: goldLight), const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(message, style: const TextStyle(color: Colors.white, fontSize: 12)),
              const SizedBox(height: 4),
              const Text('تُحدّث المواقيت تلقائياً حسب موقعك', style: TextStyle(color: Colors.white60, fontSize: 11)),
            ])),
            IconButton(onPressed: busy ? null : _locate,
              icon: const Icon(Icons.refresh_rounded, color: goldLight)),
          ])),
        const SizedBox(height: 15),
        Container(padding: const EdgeInsets.symmetric(vertical: 17),
          decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF0D2B55), navy]),
            borderRadius: BorderRadius.circular(18), border: Border.all(color: gold.withValues(alpha: .3))),
          child: SizedBox(height: 62, child: Stack(alignment: Alignment.center, children: [
            const Positioned.fill(child: CustomPaint(painter: PrayerSkylinePainter())),
            const Text('☾  صلاتي نور الحياة  ☽',
              style: TextStyle(color: goldLight, fontSize: 17, fontWeight: FontWeight.w900,
                shadows: [Shadow(color: Colors.black, blurRadius: 8)])),
          ]))),
      ]),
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
   color: Theme.of(context).colorScheme.surface, elevation: 0, margin: const EdgeInsets.only(bottom: 12),
   child: Padding(padding: const EdgeInsets.all(16), child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
     Text(entry.key, style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.onSurface)), 
     const SizedBox(height: 10),
     for(final z in entry.value) Container(
      margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(14)),
      child: Text(z, textAlign: TextAlign.center, style: TextStyle(fontSize: 17, height: 1.9, color: Theme.of(context).colorScheme.onSurface)),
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
  double? bearing, heading, latitude, longitude, accuracy;
  String status = 'جارٍ تحديد موقعك...';
  bool locating = false;
  StreamSubscription<CompassEvent>? compassSub;
  static const double kaabaLat = 21.4225, kaabaLon = 39.8262;

  @override void initState() { super.initState(); WidgetsBinding.instance.addObserver(this); _startCompass(); _loadLocation(); }
  @override void dispose() { WidgetsBinding.instance.removeObserver(this); compassSub?.cancel(); super.dispose(); }
  @override void didChangeAppLifecycleState(AppLifecycleState state) { if (state == AppLifecycleState.resumed) _startCompass(); }
  void _startCompass() {
    compassSub?.cancel();
    compassSub = FlutterCompass.events?.listen((event) { if (mounted) setState(() => heading = event.heading); });
  }
  Future<void> _loadLocation() async {
    if (locating) return;
    setState(() { locating = true; status = 'جارٍ تحديد الإحداثيات...'; });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) throw Exception('فعّل GPS لمعرفة اتجاه القبلة.');
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) throw Exception('اسمح للتطبيق باستعمال الموقع.');
      Position? p;
      try { p = await Geolocator.getLastKnownPosition(); } catch (_) {}
      p ??= await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 15)));
      final lat1 = p.latitude * math.pi / 180, lat2 = kaabaLat * math.pi / 180;
      final dLon = (kaabaLon - p.longitude) * math.pi / 180;
      final angle = (math.atan2(math.sin(dLon), math.cos(lat1) * math.tan(lat2) - math.sin(lat1) * math.cos(dLon)) * 180 / math.pi + 360) % 360;
      if (mounted) setState(() { latitude = p!.latitude; longitude = p.longitude; accuracy = p.accuracy; bearing = angle; status = 'تم تحديد موقعك — وجّه البوصلة نحو القبلة'; });
      try {
        final fresh = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 8)));
        final la = fresh.latitude * math.pi / 180, dl = (kaabaLon - fresh.longitude) * math.pi / 180;
        final a = (math.atan2(math.sin(dl), math.cos(la) * math.tan(lat2) - math.sin(la) * math.cos(dl)) * 180 / math.pi + 360) % 360;
        if (mounted) setState(() { latitude = fresh.latitude; longitude = fresh.longitude; accuracy = fresh.accuracy; bearing = a; });
      } catch (_) {}
    } catch (e) {
      if (mounted) setState(() => status = e.toString().replaceFirst('Exception: ', ''));
    } finally { if (mounted) setState(() => locating = false); }
  }
  String _direction(double? d) {
    if (d == null) return '--';
    const names = ['شمال','شمال شرقي','شرق','جنوب شرقي','جنوب','جنوب غربي','غرب','شمال غربي'];
    return names[((d + 22.5) ~/ 45) % 8];
  }
  String _coord(double? v) => v == null ? '--' : v.toStringAsFixed(6);

  @override Widget build(BuildContext context) {
    final ready = bearing != null && heading != null;
    final rotation = ready ? (bearing! - heading!) * math.pi / 180 : 0.0;
    final dialSize = math.min(MediaQuery.sizeOf(context).width - 76, 310.0);
    return ListView(padding: const EdgeInsets.fromLTRB(18, 24, 18, 30), children: [
      const Text('بوصلة القبلة', textAlign: TextAlign.center, style: TextStyle(fontSize: 25, fontWeight: FontWeight.w900, color: dark)),
      const SizedBox(height: 7),
      Text(status, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: Colors.black54, height: 1.5)),
      const SizedBox(height: 20),
      Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF123F83), Color(0xFF061B46), Color(0xFF03112F)]),
        borderRadius: BorderRadius.circular(30), border: Border.all(color: gold, width: 1.5),
        boxShadow: [BoxShadow(color: dark.withValues(alpha: .22), blurRadius: 22, offset: const Offset(0, 10))]),
        child: Column(children: [
          const Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.explore_rounded, color: gold, size: 20), SizedBox(width: 8),
            Text('اتجاه مكة المكرمة', style: TextStyle(color: Color(0xFFFFE8AD), fontSize: 17, fontWeight: FontWeight.w900))]),
          const SizedBox(height: 18),
          Center(child: SizedBox(width: dialSize, height: dialSize, child: Stack(alignment: Alignment.center, children: [
            Container(decoration: BoxDecoration(shape: BoxShape.circle,
              gradient: const RadialGradient(colors: [Color(0xFF1C559C), Color(0xFF0A285D), Color(0xFF03112F)]),
              border: Border.all(color: const Color(0xFFFFE6A0), width: 5),
              boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 18, offset: Offset(0, 8)), BoxShadow(color: Color(0x66FFFFFF), blurRadius: 4, offset: Offset(0, -3))])),
            Container(margin: const EdgeInsets.all(13), decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: gold.withValues(alpha: .65), width: 1.2))),
            for (var i = 0; i < 36; i++) Transform.rotate(angle: i * math.pi / 18,
              child: Align(alignment: Alignment.topCenter, child: Container(margin: const EdgeInsets.only(top: 19),
                width: i % 3 == 0 ? 3 : 1.4, height: i % 3 == 0 ? 13 : 7,
                decoration: BoxDecoration(color: i % 3 == 0 ? gold : Colors.white70, borderRadius: BorderRadius.circular(3))))),
            const Positioned(top: 28, child: Text('N', style: TextStyle(color: Color(0xFFFFE8AD), fontSize: 19, fontWeight: FontWeight.w900))),
            const Positioned(right: 29, child: Text('E', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold))),
            const Positioned(bottom: 28, child: Text('S', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold))),
            const Positioned(left: 29, child: Text('W', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold))),
            const Positioned(top: 58, child: Text('0°', style: TextStyle(color: Color(0xFFE8D6A6), fontSize: 10))),
            const Positioned(right: 57, child: Text('90°', style: TextStyle(color: Color(0xFFE8D6A6), fontSize: 10))),
            const Positioned(bottom: 58, child: Text('180°', style: TextStyle(color: Color(0xFFE8D6A6), fontSize: 10))),
            const Positioned(left: 53, child: Text('270°', style: TextStyle(color: Color(0xFFE8D6A6), fontSize: 10))),
            if (ready) Transform.rotate(angle: rotation, child: const Icon(Icons.navigation_rounded, size: 112, color: Color(0xFFFFD36E),
              shadows: [Shadow(color: Colors.black54, blurRadius: 9, offset: Offset(0, 4))]))
            else const Icon(Icons.explore_outlined, size: 94, color: Color(0xFFFFE8AD)),
            Container(width: 42, height: 42, decoration: BoxDecoration(shape: BoxShape.circle,
              gradient: const LinearGradient(colors: [Color(0xFFFFE9AE), Color(0xFFD2A94F)]), border: Border.all(color: Colors.white, width: 2),
              boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 8)]), child: const Icon(Icons.mosque_rounded, color: dark, size: 23)),
          ]))),
          const SizedBox(height: 17),
          Text(ready ? 'اتجاه القبلة ' + bearing!.round().toString() + '° — ' + _direction(bearing) : 'ننتظر قراءة البوصلة...',
            textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFFFE8AD), fontWeight: FontWeight.w900, fontSize: 16)),
          const SizedBox(height: 7),
          Text(heading == null ? 'حرّك الهاتف بشكل رقم 8 لمعايرة الحساس' : 'اتجاه الهاتف: ' + heading!.round().toString() + '° — ' + _direction(heading),
            textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 12)),
        ])),
      const SizedBox(height: 16),
      Container(padding: const EdgeInsets.all(17), decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE8E1D1)), boxShadow: [BoxShadow(color: dark.withValues(alpha: .07), blurRadius: 14, offset: const Offset(0, 5))]),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Row(children: [Icon(Icons.my_location_rounded, color: green), SizedBox(width: 8),
            Text('موقعي وإحداثياتي', style: TextStyle(color: dark, fontSize: 17, fontWeight: FontWeight.w900))]),
          const SizedBox(height: 13),
          Row(children: [
            Expanded(child: _coordinateTile('خط العرض Latitude', _coord(latitude), Icons.north_rounded)),
            const SizedBox(width: 9),
            Expanded(child: _coordinateTile('خط الطول Longitude', _coord(longitude), Icons.east_rounded)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            const Icon(Icons.gps_fixed_rounded, size: 17, color: green), const SizedBox(width: 6),
            Expanded(child: Text(accuracy == null ? 'دقة GPS: غير متاحة' : 'دقة GPS التقريبية: ±' + accuracy!.round().toString() + ' متر',
              style: const TextStyle(fontSize: 12, color: Colors.black54))),
            TextButton.icon(onPressed: locating ? null : _loadLocation,
              icon: locating ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('تحديث')),
          ]),
        ])),
      const SizedBox(height: 12),
      const Text('أبعد الهاتف عن المغناطيس والغطاء المغناطيسي. دقة الاتجاه تعتمد على معايرة حساس البوصلة.',
        textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: Colors.black54, height: 1.5)),
    ]);
  }
  Widget _coordinateTile(String label, String value, IconData icon) => Container(padding: const EdgeInsets.all(11),
    decoration: BoxDecoration(color: const Color(0xFFF2F5F0), borderRadius: BorderRadius.circular(14)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Icon(icon, size: 15, color: green), const SizedBox(width: 5), Expanded(child: Text(label, maxLines: 1,
        overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Colors.black54)))]),
      const SizedBox(height: 5),
      FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight,
        child: Text(value, style: const TextStyle(fontSize: 16, color: dark, fontWeight: FontWeight.w900))),
    ]));
}
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override State<SettingsPage> createState() => _SettingsPageState();
}
class _SettingsPageState extends State<SettingsPage> {
  Future<void> _toggleDarkMode(bool enabled) async {
    appThemeMode.value = enabled ? ThemeMode.dark : ThemeMode.light;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('dark_mode', enabled);
    if (mounted) setState(() {});
  }
  final AudioPlayer _iqamaPlayer = AudioPlayer();
  StreamSubscription<PlayerState>? _iqamaStateSubscription;
  bool _iqamaPlaying = false;
  String _iqamaStatus = 'صوت الإقامة المحسّن جاهز، والإقامة التلقائية مضبوطة لكل صلاة.';
  bool overlayEnabled = false;
  bool checking = false;
  String overlayMessage = 'يمكن عرض ذكر صغير فوق التطبيقات بعد منح الإذن يدوياً.';
  @override
  void initState() {
    super.initState();
    _iqamaStateSubscription = _iqamaPlayer.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
      setState(() {
        _iqamaPlaying = state == PlayerState.playing;
        if (state == PlayerState.completed) _iqamaStatus = 'اكتمل صوت الإقامة.';
      });
    });
  }

  @override
  void dispose() {
    _iqamaStateSubscription?.cancel();
    _iqamaPlayer.dispose();
    super.dispose();
  }

  Future<void> _toggleIqamaPlayback() async {
    try {
      if (_iqamaPlaying) {
        await _iqamaPlayer.stop();
        if (mounted) setState(() => _iqamaStatus = 'تم إيقاف صوت الإقامة.');
      } else {
        await _iqamaPlayer.stop();
        await _iqamaPlayer.play(AssetSource('audio/iqama.ogg'));
        if (mounted) setState(() => _iqamaStatus = 'صوت الإقامة يعمل الآن.');
      }
    } catch (e) {
      if (mounted) setState(() => _iqamaStatus = 'تعذر تشغيل الإقامة: ${e.toString()}');
    }
  }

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
  Widget _panel({required IconData icon, required String title, required String subtitle, required Widget child}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(23),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        boxShadow: [BoxShadow(color: dark.withValues(alpha: .065), blurRadius: 16, offset: const Offset(0, 7))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 43, height: 43, decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF164A91), Color(0xFF061B46)], begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: gold.withValues(alpha: .8)),
            boxShadow: [BoxShadow(color: dark.withValues(alpha: .18), blurRadius: 9, offset: const Offset(0, 4))]),
            child: Icon(icon, color: gold, size: 22)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Theme.of(context).colorScheme.onSurface)), 
            const SizedBox(height: 2),
            Text(subtitle, style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)), 
          ])),
        ]),
        const SizedBox(height: 15),
        child,
      ]),
    );
  }

  @override Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.fromLTRB(18, 16, 18, 28), children: [
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
            colors: [Color(0xFF164A91), Color(0xFF061B46), Color(0xFF03112F)]),
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: gold, width: 1.2),
          boxShadow: [BoxShadow(color: dark.withValues(alpha: .22), blurRadius: 20, offset: const Offset(0, 9))],
        ),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('تخصيص تجربتك', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
            const SizedBox(height: 5),
            const Text('اضبط التطبيق بالطريقة التي تناسبك', style: TextStyle(color: Color(0xFFD5E6DF), fontSize: 12)),
          ])),
          Container(width: 70, height: 70, decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const RadialGradient(colors: [Color(0xFFFFE9AE), Color(0xFFD5AB58), Color(0xFF8B6528)]),
            border: Border.all(color: const Color(0xFFFFF0C9), width: 2),
            boxShadow: [BoxShadow(color: gold.withValues(alpha: .35), blurRadius: 16, offset: const Offset(0, 6))]),
            child: const Icon(Icons.tune_rounded, color: dark, size: 34)),
        ]),
      ),
      const SizedBox(height: 18),
      _panel(icon: Icons.dark_mode_rounded, title: 'الوضع الليلي',
        subtitle: 'مظهر مريح للعين في الليل',
        child: ValueListenableBuilder<ThemeMode>(
          valueListenable: appThemeMode,
          builder: (context, mode, _) => SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: mode == ThemeMode.dark,
            activeColor: gold,
            title: const Text('تفعيل الوضع الليلي'),
            subtitle: Text(mode == ThemeMode.dark ? 'الوضع الليلي مفعّل' : 'الوضع النهاري مفعّل'),
            secondary: Icon(mode == ThemeMode.dark ? Icons.nightlight_round : Icons.wb_sunny_rounded,
              color: mode == ThemeMode.dark ? gold : green),
            onChanged: _toggleDarkMode,
          ))),
      _panel(icon: Icons.my_location_rounded, title: 'الموقع والخصوصية',
        subtitle: 'تحديث المواقيت حسب مكانك الحالي',
        child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('يُحدّث التطبيق موقعك عند فتحه والعودة إليه. لا تُرسل إحداثيات GPS إلى خادم خارجي.',
            style: TextStyle(height: 1.6, fontSize: 13, color: Colors.black87)),
          SizedBox(height: 8),
          Row(children: [Icon(Icons.shield_rounded, color: green, size: 17), SizedBox(width: 7),
            Text('بيانات الموقع تبقى على جهازك', style: TextStyle(color: green, fontWeight: FontWeight.w700, fontSize: 12))]),
        ])),
      _panel(icon: Icons.watch_rounded, title: 'مظهر الساعة', subtitle: 'اختر التصميم الذي يظهر في الصفحة الرئيسية',
        child: ValueListenableBuilder<String>(valueListenable: clockStyle, builder: (context, style, _) =>
          Wrap(spacing: 9, runSpacing: 9, children: [
            for (final option in [
              ('digital', 'رقمية', Icons.av_timer_rounded),
              ('analog', 'عقارب', Icons.watch_later_rounded),
              ('minimal', 'هادئة', Icons.more_time_rounded),
              ('neon', 'نيون', Icons.bolt_rounded),
              ('classic', 'كلاسيكية', Icons.watch_rounded),
              ('large', 'كبيرة', Icons.timer_rounded),
            ])
              ChoiceChip(
                selected: style == option.$1,
                avatar: Icon(option.$3, size: 18, color: style == option.$1 ? gold : green),
                label: Text(option.$2),
                selectedColor: dark,
                backgroundColor: const Color(0xFFF3F1E9),
                labelStyle: TextStyle(color: style == option.$1 ? Colors.white : dark, fontWeight: FontWeight.w700),
                side: BorderSide(color: style == option.$1 ? gold : const Color(0xFFE2DED2)),
                onSelected: (_) async {
                  clockStyle.value = option.$1;
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setString('clock_style', option.$1);
                },
              ),
          ]))),
      _panel(icon: Icons.notifications_active_rounded, title: 'صوت الأذان',
        subtitle: 'اختر صوت المؤذن المفضل لديك',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          DropdownButtonFormField<String>(
            value: selectedAdhanSound,
            decoration: InputDecoration(filled: true, fillColor: const Color(0xFFF7F6F1),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none)),
            items: adhanSoundLabels.entries.map((e) => DropdownMenuItem<String>(value: e.key, child: Text(e.value))).toList(),
            onChanged: (value) async {
              if (value == null) return;
              selectedAdhanSound = value;
              final prefs = await SharedPreferences.getInstance();
              await prefs.setString('adhan_sound', value);
              if (mounted) setState(() {});
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ الصوت. أعد تفعيل التنبيهات لتطبيقه.')));
            }),
          const SizedBox(height: 10),
          SizedBox(width: double.infinity, child: OutlinedButton.icon(
            onPressed: () async {
              try { await PrayerNotificationManager.previewSelectedAdhan(); }
              catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')))); }
            },
            icon: const Icon(Icons.play_circle_outline_rounded), label: const Text('تجربة صوت الأذان'),
            style: OutlinedButton.styleFrom(foregroundColor: green, side: const BorderSide(color: green),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), padding: const EdgeInsets.all(13)))),
          const SizedBox(height: 8),
          const Text('تسجيل مكة: Seyfula Islam (CC BY 3.0) • تسجيل المدينة: ejaz215 (CC BY 3.0). تم تحويل التسجيلين وضبطهما للتطبيق.',
            style: TextStyle(fontSize: 10, height: 1.5, color: Colors.black54)),
        ])),
      _panel(icon: Icons.record_voice_over_rounded, title: 'صوت الإقامة',
        subtitle: 'حدد وقت الإقامة بعد الأذان لكل صلاة على حدة',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_iqamaStatus, style: const TextStyle(height: 1.5, fontSize: 13, color: Colors.black87)),
          const SizedBox(height: 10),
          ...List.generate(5, (i) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              Expanded(child: Text('إقامة ${iqamaPrayerNames[i]}', style: const TextStyle(fontWeight: FontWeight.w700))),
              SizedBox(width: 132, child: DropdownButtonFormField<int>(
                value: iqamaDelaysMinutes[i], isExpanded: true,
                decoration: InputDecoration(filled: true, fillColor: const Color(0xFFF7F6F1),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none)),
                items: [0, 5, 10, 15, 20, 25, 30, 35, 40].map((v) => DropdownMenuItem<int>(value: v, child: Text(v == 0 ? 'مباشرة' : 'بعد $v د'))).toList(),
                onChanged: (value) async {
                  if (value == null) return;
                  iqamaDelaysMinutes[i] = value;
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setInt('iqama_delay_${iqamaPrayerKeys[i]}', value);
                  final lat = prefs.getDouble('last_latitude'), lon = prefs.getDouble('last_longitude');
                  if (lat != null && lon != null && (prefs.getBool('prayer_reminders_enabled') ?? false)) {
                    try { await PrayerNotificationManager.schedulePrayerReminders(lat, lon); }
                    catch (_) {}
                  }
                  if (mounted) setState(() => _iqamaStatus = 'تم حفظ وقت إقامة ${iqamaPrayerNames[i]} وتحديث التنبيهات.');
                },
              )),
            ]),
          )),
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: _toggleIqamaPlayback,
            icon: Icon(_iqamaPlaying ? Icons.stop_circle_rounded : Icons.play_circle_fill_rounded),
            label: Text(_iqamaPlaying ? 'إيقاف الإقامة' : 'تشغيل الإقامة'),
            style: FilledButton.styleFrom(backgroundColor: green, foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
          )),
          const SizedBox(height: 6),
          const Text('تعمل الإقامة تلقائياً حسب المدة التي تحددها هنا. اضبطها حسب توقيت مسجدك؛ فقد يختلف وقت إقامة الإمام الفعلي.',
            style: TextStyle(fontSize: 11, color: Colors.black54, height: 1.5)),
        ])),
      _panel(icon: Icons.auto_awesome_rounded, title: 'الذكر العائم',
        subtitle: 'ذكر يظهر فوق التطبيقات الأخرى',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(overlayMessage, style: const TextStyle(height: 1.5, fontSize: 13, color: Colors.black87)),
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: checking ? null : (overlayEnabled ? _disableOverlay : _enableOverlay),
            icon: checking ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Icon(overlayEnabled ? Icons.stop_circle_rounded : Icons.play_circle_fill_rounded),
            label: Text(checking ? 'يرجى الانتظار...' : (overlayEnabled ? 'إيقاف الذكر العائم' : 'تفعيل الذكر العائم')),
            style: FilledButton.styleFrom(backgroundColor: green, foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
          )),
          const SizedBox(height: 7),
          const Text('هذا الإذن اختياري ويمكنك إيقافه في أي وقت.', style: TextStyle(fontSize: 11, color: Colors.black54)),
        ])),
      _panel(icon: Icons.widgets_rounded, title: 'ويدجت الشاشة الرئيسية',
        subtitle: 'شاهد الذكر دون فتح التطبيق',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('أضف ويدجت صلاتي من قائمة الأدوات في هاتفك.', style: TextStyle(fontSize: 13, height: 1.5)),
          const SizedBox(height: 9),
          OutlinedButton.icon(
            onPressed: () => showDialog<void>(context: context, builder: (context) => AlertDialog(
              title: const Text('إضافة ويدجت الأذكار'),
              content: const Text('اضغط مطولاً على مكان فارغ في الشاشة الرئيسية، ثم اختر الأدوات أو Widgets، وابحث عن «صلاتي» وأضف البطاقة.'),
              actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('حسناً'))],
            )),
            icon: const Icon(Icons.add_to_home_screen_rounded), label: const Text('طريقة الإضافة'),
          ),
        ])),
      Container(padding: const EdgeInsets.all(15), decoration: BoxDecoration(
        color: const Color(0xFFEAF1EC), borderRadius: BorderRadius.circular(18), border: Border.all(color: green.withValues(alpha: .12))),
        child: const Row(children: [
          Icon(Icons.verified_user_rounded, color: green),
          SizedBox(width: 10),
          Expanded(child: Text('تطبيق صلاتي — خصوصيتك وراحتك أولويتنا.', style: TextStyle(color: dark, fontSize: 12, fontWeight: FontWeight.w600))),
        ])),
    ]);
  }
}


class ThreeDShowcase extends StatelessWidget {
  const ThreeDShowcase({super.key});

  static const _items = <(IconData, String, Color, Color)>[
    (Icons.mosque_rounded, 'روحانية', Color(0xFFFFE8A8), Color(0xFFB98232)),
    (Icons.nightlight_round, 'هلال ذهبي', Color(0xFFFFF0C2), Color(0xFFD6A84E)),
    (Icons.circle_rounded, 'تسبيح', Color(0xFFBDE8D6), Color(0xFF1C559C)),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('لمسات ثلاثية الأبعاد',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: dark)),
        const SizedBox(height: 12),
        SizedBox(
          height: 148,
          child: Row(
            children: [
              for (var i = 0; i < _items.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(
                  child: _ThreeDReliefTile(
                    icon: _items[i].$1,
                    label: _items[i].$2,
                    light: _items[i].$3,
                    deep: _items[i].$4,
                    tilt: (i - 1) * 0.075,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ThreeDReliefTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color light;
  final Color deep;
  final double tilt;

  const _ThreeDReliefTile({
    required this.icon,
    required this.label,
    required this.light,
    required this.deep,
    required this.tilt,
  });

  @override
  Widget build(BuildContext context) {
    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..setEntry(3, 2, 0.0018)
        ..rotateX(-0.10)
        ..rotateY(tilt),
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [light, deep, dark],
            stops: const [0, .42, 1],
          ),
          borderRadius: BorderRadius.circular(23),
          border: Border.all(color: const Color(0xFFFFE9B0), width: 1.3),
          boxShadow: [
            BoxShadow(color: dark.withValues(alpha: .24), blurRadius: 17, offset: const Offset(0, 10)),
            BoxShadow(color: light.withValues(alpha: .38), blurRadius: 7, offset: const Offset(-2, -3)),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned(
              top: -20,
              right: -16,
              child: Container(
                width: 82,
                height: 82,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withValues(alpha: .22), width: 7),
                ),
              ),
            ),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 67,
                  height: 67,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      center: const Alignment(-.35, -.45),
                      colors: [Colors.white, light, deep],
                    ),
                    border: Border.all(color: Colors.white.withValues(alpha: .85), width: 2),
                    boxShadow: [
                      BoxShadow(color: Colors.black.withValues(alpha: .26), blurRadius: 12, offset: const Offset(0, 7)),
                      BoxShadow(color: light.withValues(alpha: .55), blurRadius: 10, spreadRadius: 1),
                    ],
                  ),
                  child: Icon(icon, size: 35, color: dark,
                      shadows: const [Shadow(color: Colors.white70, blurRadius: 5, offset: Offset(-1, -2))]),
                ),
                const SizedBox(height: 9),
                Text(label, maxLines: 1, style: const TextStyle(
                  color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900,
                  shadows: [Shadow(color: Colors.black54, blurRadius: 5, offset: Offset(0, 2))],
                )),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class ClockCard extends StatelessWidget {
  final String style; final DateTime now;
  const ClockCard({super.key, required this.style, required this.now});
  String get time => now.hour.toString().padLeft(2, '0') + ':' + now.minute.toString().padLeft(2, '0');
  @override Widget build(BuildContext context) {
    final seconds=now.second.toString().padLeft(2,'0');
    if(style=='analog') return Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(gradient:const LinearGradient(colors:[Color(0xFF123F83),dark]),borderRadius:BorderRadius.circular(24),border:Border.all(color:gold,width:1.2)),
      child:Row(children:[SizedBox(width:92,height:92,child:CustomPaint(painter:MiniClockPainter(now:now))),const SizedBox(width:18),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('الساعة الآن',style:TextStyle(color:Colors.white70,fontSize:13)),
          Text(time,style:const TextStyle(color:Colors.white,fontSize:32,fontWeight:FontWeight.w900)),Text(seconds+' ثانية',style:const TextStyle(color:Color(0xFFFFE7A7),fontSize:12))]))]));
    final neon=style=='neon', classic=style=='classic', large=style=='large', minimal=style=='minimal';
    final bg=neon?const Color(0xFF101B2C):(classic||minimal?const Color(0xFFF0EBDD):dark);
    final fg=(classic||minimal)?dark:Colors.white;
    return Container(width:double.infinity,padding:EdgeInsets.symmetric(horizontal:20,vertical:large?25:18),
      decoration:BoxDecoration(gradient:neon?const LinearGradient(colors:[Color(0xFF111827),Color(0xFF172554)]):null,color:neon?null:bg,
        borderRadius:BorderRadius.circular(23),border:Border.all(color:neon?const Color(0xFF60A5FA):gold,width:1.2),
        boxShadow:neon?[BoxShadow(color:const Color(0xFF60A5FA).withValues(alpha:.22),blurRadius:18,spreadRadius:1)]:[]),
      child:Column(crossAxisAlignment:large?CrossAxisAlignment.center:CrossAxisAlignment.start,children:[
        Row(children:[Icon(neon?Icons.bolt_rounded:Icons.access_time_filled,color:neon?const Color(0xFF93C5FD):gold,size:20),const SizedBox(width:8),
          Text('الساعة الآن',style:TextStyle(color:fg.withValues(alpha:.75),fontSize:13,fontWeight:FontWeight.w600)),const Spacer(),
          Text('التوقيت المحلي',style:TextStyle(color:fg.withValues(alpha:.6),fontSize:10))]),
        const SizedBox(height:8),
        Text(large?time+' : '+seconds:(minimal?time:time+':'+seconds),textAlign:large?TextAlign.center:TextAlign.start,
          style:TextStyle(color:neon?const Color(0xFF93C5FD):fg,fontSize:large?43:(neon?39:35),fontWeight:FontWeight.w900,letterSpacing:large?2:1,
            shadows:neon?[const Shadow(color:Color(0xFF60A5FA),blurRadius:16)]:null)),
        const SizedBox(height:5),
        Text('${now.year}/${now.month.toString().padLeft(2,'0')}/${now.day.toString().padLeft(2,'0')}',style:TextStyle(color:fg.withValues(alpha:.65),fontSize:12)),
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


class PrayerMosquePainter extends CustomPainter {
  const PrayerMosquePainter();
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..shader = const LinearGradient(
      begin: Alignment.topRight, end: Alignment.bottomLeft,
      colors: [Color(0x443C6EA8), Color(0x00202C59), Color(0xAA020B1D)],
    ).createShader(rect));
    final glow = Paint()..shader = RadialGradient(colors: [
      const Color(0x66F2B85C), const Color(0x003D5D92)
    ]).createShader(Rect.fromCircle(center: Offset(size.width * .78, size.height * .72), radius: size.width * .52));
    canvas.drawRect(rect, glow);
    final silhouette = Paint()..color = const Color(0xCC07152E);
    final goldLine = Paint()..color = const Color(0x99E6B95C)..style = PaintingStyle.stroke..strokeWidth = 1.1;
    final baseY = size.height * .88;
    canvas.drawRect(Rect.fromLTWH(0, baseY, size.width, size.height - baseY), silhouette);
    void dome(double x, double w, double h) {
      final p = Path()..moveTo(x - w / 2, baseY)..quadraticBezierTo(x - w * .42, baseY - h * .82, x, baseY - h)
        ..quadraticBezierTo(x + w * .42, baseY - h * .82, x + w / 2, baseY)..close();
      canvas.drawPath(p, silhouette);
      canvas.drawPath(p, goldLine);
      canvas.drawLine(Offset(x, baseY - h), Offset(x, baseY - h - 7), goldLine);
      canvas.drawCircle(Offset(x, baseY - h - 8), 2, Paint()..color = const Color(0xFFE8BE69));
    }
    dome(size.width * .72, size.width * .27, size.height * .34);
    dome(size.width * .31, size.width * .17, size.height * .22);
    for (final x in [size.width * .12, size.width * .9]) {
      canvas.drawRect(Rect.fromLTWH(x - 4, baseY - size.height * .37, 8, size.height * .37), silhouette);
      canvas.drawRect(Rect.fromLTWH(x - 6, baseY - size.height * .29, 12, 4), goldLine);
      canvas.drawRect(Rect.fromLTWH(x - 6, baseY - size.height * .37, 12, 4), goldLine);
      final cap = Path()..moveTo(x - 6, baseY - size.height * .37)..lineTo(x, baseY - size.height * .43)..lineTo(x + 6, baseY - size.height * .37)..close();
      canvas.drawPath(cap, silhouette);
      canvas.drawLine(Offset(x, baseY - size.height * .43), Offset(x, baseY - size.height * .48), goldLine);
    }
    for (var i = 0; i < 24; i++) {
      final x = (i * 37 % 101) / 101 * size.width;
      final y = (i * 19 % 67) / 100 * size.height * .58;
      canvas.drawCircle(Offset(x, y), i % 4 == 0 ? 1.5 : .8, Paint()..color = const Color(0x99FFFFFF));
    }
    final crescent = Offset(size.width * .83, size.height * .19);
    canvas.drawCircle(crescent, 13, Paint()..color = const Color(0xFFFFD778));
    canvas.drawCircle(crescent + const Offset(6, -4), 12, Paint()..color = const Color(0xFF10284D));
  }
  @override
  bool shouldRepaint(covariant PrayerMosquePainter oldDelegate) => false;
}

class GoldenMosqueLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final goldPaint = Paint()..shader = const LinearGradient(
      begin: Alignment.topLeft, end: Alignment.bottomRight,
      colors: [Color(0xFFFFF0BD), Color(0xFFE6B95D), Color(0xFF9B6926)],
    ).createShader(Offset.zero & size);
    final glow = Paint()..color = const Color(0x55E6B95D)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
    final cx = size.width / 2, base = size.height * .88;
    final dome = Path()
      ..moveTo(size.width * .24, base)
      ..quadraticBezierTo(size.width * .27, size.height * .45, cx, size.height * .40)
      ..quadraticBezierTo(size.width * .73, size.height * .45, size.width * .76, base)
      ..close();
    canvas.drawPath(dome, glow);
    canvas.drawPath(dome, goldPaint);
    final minaret = Paint()..shader = goldPaint.shader;
    for (final x in [size.width * .15, size.width * .85]) {
      canvas.drawRRect(RRect.fromRectAndRadius(
        Rect.fromLTWH(x - 3, size.height * .40, 6, size.height * .48), const Radius.circular(2)), minaret);
      canvas.drawRect(Rect.fromLTWH(x - 6, size.height * .49, 12, 3), minaret);
      final cap = Path()..moveTo(x - 5, size.height * .40)..lineTo(x, size.height * .29)..lineTo(x + 5, size.height * .40)..close();
      canvas.drawPath(cap, minaret);
    }
    final arch = Path()
      ..moveTo(size.width * .39, base)
      ..lineTo(size.width * .39, size.height * .69)
      ..quadraticBezierTo(cx, size.height * .49, size.width * .61, size.height * .69)
      ..lineTo(size.width * .61, base)..close();
    canvas.drawPath(arch, Paint()..color = const Color(0xFF061B46));
    canvas.drawPath(arch, Paint()..color = const Color(0xFFFFE7A2)..style = PaintingStyle.stroke..strokeWidth = 1.5);
    canvas.drawLine(Offset(cx, size.height * .40), Offset(cx, size.height * .27), minaret);
    canvas.drawCircle(Offset(cx, size.height * .245), size.width * .035, minaret);
    final crescentCenter = Offset(size.width * .73, size.height * .20);
    canvas.drawCircle(crescentCenter, size.width * .105, goldPaint);
    canvas.drawCircle(crescentCenter + Offset(size.width * .055, -size.height * .025), size.width * .095,
      Paint()..color = const Color(0xFF071B3B));
  }
  @override
  bool shouldRepaint(covariant GoldenMosqueLogoPainter oldDelegate) => false;
}

class PrayerSkylinePainter extends CustomPainter {
  const PrayerSkylinePainter();
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = const Color(0xFF020D20);
    final y = size.height * .78;
    canvas.drawRect(Rect.fromLTWH(0, y, size.width, size.height - y), p);
    for (var i = 0; i < 13; i++) {
      final x = size.width * i / 12;
      final w = size.width / 18;
      canvas.drawRect(Rect.fromLTWH(x, y - (i % 3) * 5, w, size.height - y + 5), p);
      if (i % 2 == 0) {
        final dome = Path()..moveTo(x - 2, y)..quadraticBezierTo(x + w / 2, y - 15 - (i % 3) * 3, x + w + 2, y)..close();
        canvas.drawPath(dome, p);
        canvas.drawLine(Offset(x + w / 2, y - 17 - (i % 3) * 3), Offset(x + w / 2, y - 23 - (i % 3) * 3),
          Paint()..color = const Color(0xFFD8B66A)..strokeWidth = 1);
      }
    }
    final stars = Paint()..color = const Color(0xFFFFD778);
    for (var i = 0; i < 16; i++) {
      canvas.drawCircle(Offset((i * 47 % 97) / 97 * size.width, (i * 13 % 45) / 100 * size.height), 1, stars);
    }
  }
  @override
  bool shouldRepaint(covariant PrayerSkylinePainter oldDelegate) => false;
}

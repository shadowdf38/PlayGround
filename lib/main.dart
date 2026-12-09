import 'package:flutter/material.dart';

void main() => runApp(const AlsalawatApp());

const emerald = Color(0xFF075B4B);
const deepEmerald = Color(0xFF063F35);
const gold = Color(0xFFD8B66A);
const cream = Color(0xFFF7F5EF);

class AlsalawatApp extends StatelessWidget {
  const AlsalawatApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'الصلوات',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          scaffoldBackgroundColor: cream,
          colorScheme: ColorScheme.fromSeed(seedColor: emerald),
          fontFamily: 'Arial',
        ),
        home: const MainScreen(),
      );
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});
  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int tab = 0;
  final pages = const [PrayerPage(), AdhkarPage(), QiblaPage(), SettingsPage()];

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: SafeArea(child: IndexedStack(index: tab, children: pages)),
          bottomNavigationBar: NavigationBar(
            selectedIndex: tab,
            onDestinationSelected: (v) => setState(() => tab = v),
            backgroundColor: Colors.white,
            indicatorColor: gold.withOpacity(.22),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.access_time), label: 'الصلاة'),
              NavigationDestination(icon: Icon(Icons.auto_awesome), label: 'الأذكار'),
              NavigationDestination(icon: Icon(Icons.explore_outlined), label: 'القبلة'),
              NavigationDestination(icon: Icon(Icons.settings_outlined), label: 'الإعدادات'),
            ],
          ),
        ),
      );
}

class PrayerPage extends StatelessWidget {
  const PrayerPage({super.key});
  static const prayerNames = ['الفجر', 'الشروق', 'الظهر', 'العصر', 'المغرب', 'العشاء'];
  static const prayerTimes = ['05:00', '06:25', '12:30', '15:45', '18:20', '19:40'];
  static const prayerIcons = [
    Icons.nightlight_round, Icons.wb_twilight, Icons.wb_sunny_outlined,
    Icons.sunny, Icons.wb_twilight, Icons.nights_stay_outlined,
  ];

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Row(children: [
            const CircleAvatar(backgroundColor: emerald, child: Icon(Icons.mosque, color: gold)),
            const SizedBox(width: 12),
            const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('السلام عليكم', style: TextStyle(color: Colors.black54)),
              Text('تطبيق الصلوات', style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold, color: deepEmerald)),
            ])),
            IconButton(onPressed: () {}, icon: const Icon(Icons.notifications_none, color: emerald)),
          ]),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [emerald, deepEmerald]),
              borderRadius: BorderRadius.circular(26),
            ),
            child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('الصلاة القادمة', style: TextStyle(color: Colors.white70)),
              SizedBox(height: 8),
              Text('صلاة الظهر', style: TextStyle(color: Colors.white, fontSize: 27, fontWeight: FontWeight.bold)),
              SizedBox(height: 4),
              Text('12:30', style: TextStyle(color: gold, fontSize: 34, fontWeight: FontWeight.w700)),
              SizedBox(height: 8),
              Text('سيظهر العد التنازلي بعد تفعيل مواقيت الصلاة', style: TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
          const SizedBox(height: 20),
          const Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('مواقيت اليوم', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: deepEmerald)),
            Text('عرض تجريبي', style: TextStyle(color: Colors.black45, fontSize: 12)),
          ]),
          const SizedBox(height: 10),
          for (var i = 0; i < prayerNames.length; i++)
            Card(
              elevation: 0,
              color: Colors.white,
              margin: const EdgeInsets.only(bottom: 9),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: ListTile(
                leading: CircleAvatar(backgroundColor: gold.withOpacity(.18), child: Icon(prayerIcons[i], color: emerald)),
                title: Text(prayerNames[i], style: const TextStyle(fontWeight: FontWeight.w600)),
                trailing: Text(prayerTimes[i], style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: emerald)),
              ),
            ),
          const Text('تنبيه: هذه أوقات تجريبية وليست مواقيت صلاة معتمدة.', style: TextStyle(color: Colors.black54, fontSize: 12)),
        ],
      );
}

class AdhkarPage extends StatefulWidget {
  const AdhkarPage({super.key});
  @override
  State<AdhkarPage> createState() => _AdhkarPageState();
}

class _AdhkarPageState extends State<AdhkarPage> {
  int count = 0;
  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('الأذكار والتسبيح', style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold, color: deepEmerald)),
          const SizedBox(height: 14),
          for (final title in ['أذكار الصباح', 'أذكار المساء', 'أذكار بعد الصلاة', 'أذكار النوم والاستيقاظ'])
            Card(
              elevation: 0,
              color: Colors.white,
              child: ListTile(
                leading: const Icon(Icons.auto_awesome, color: gold),
                title: Text(title),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('سيتم إضافة $title في المرحلة القادمة')),
                ),
              ),
            ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(color: emerald, borderRadius: BorderRadius.circular(24)),
            child: Column(children: [
              const Text('عداد التسبيح', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              Text('$count', style: const TextStyle(color: gold, fontSize: 48, fontWeight: FontWeight.bold)),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: deepEmerald),
                onPressed: () => setState(() => count++),
                child: const Text('سبّح'),
              ),
              TextButton(
                onPressed: () => setState(() => count = 0),
                child: const Text('تصفير العداد', style: TextStyle(color: Colors.white70)),
              ),
            ]),
          ),
        ],
      );
}

class QiblaPage extends StatelessWidget {
  const QiblaPage({super.key});
  @override
  Widget build(BuildContext context) => const Center(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.explore, size: 90, color: emerald),
            SizedBox(height: 18),
            Text('اتجاه القبلة', style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold, color: deepEmerald)),
            SizedBox(height: 8),
            Text('سيتم تفعيل البوصلة وتحديد الاتجاه بعد إضافة صلاحيات الموقع ومستشعرات الهاتف.', textAlign: TextAlign.center),
          ]),
        ),
      );
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});
  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('الإعدادات', style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold, color: deepEmerald)),
          const SizedBox(height: 14),
          const Card(child: ListTile(leading: Icon(Icons.location_on_outlined), title: Text('المدينة والموقع'), subtitle: Text('تحديد الموقع لحساب المواقيت'))),
          const Card(child: ListTile(leading: Icon(Icons.volume_up_outlined), title: Text('صوت الأذان'), subtitle: Text('اختيار المؤذن ومعاينة الصوت'))),
          const Card(child: ListTile(leading: Icon(Icons.notifications_active_outlined), title: Text('تنبيهات الصلاة'), subtitle: Text('التحكم بتنبيه كل صلاة'))),
          const Card(child: ListTile(leading: Icon(Icons.calculate_outlined), title: Text('طريقة حساب المواقيت'))),
          const Card(child: ListTile(leading: Icon(Icons.language), title: Text('اللغة'), subtitle: Text('العربية'))),
        ],
      );
}

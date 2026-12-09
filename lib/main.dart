import 'dart:async';
import 'package:adhan/adhan.dart';
import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

void main() => runApp(const AlsalawatApp());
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
  @override Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      body: SafeArea(child: IndexedStack(index: tab, children: const [PrayerPage(), AdhkarPage(), InfoPage(), SettingsPage()])),
      bottomNavigationBar: NavigationBar(selectedIndex: tab, onDestinationSelected: (v)=>setState(()=>tab=v),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.access_time), label: 'الصلاة'),
          NavigationDestination(icon: Icon(Icons.auto_awesome), label: 'الأذكار'),
          NavigationDestination(icon: Icon(Icons.explore), label: 'القبلة'),
          NavigationDestination(icon: Icon(Icons.settings), label: 'الإعدادات'),
        ]),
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
  Timer? ticker;
  @override void initState(){super.initState(); WidgetsBinding.instance.addObserver(this); ticker=Timer.periodic(const Duration(seconds:1),(_){if(mounted)setState((){});}); _locate();}
  @override void dispose(){WidgetsBinding.instance.removeObserver(this);ticker?.cancel();super.dispose();}
  @override void didChangeAppLifecycleState(AppLifecycleState s){if(s==AppLifecycleState.resumed)_locate();}
  Future<void> _locate() async {
    if(busy)return; setState(()=>busy=true);
    try {
      if(!await Geolocator.isLocationServiceEnabled()) throw Exception('فعّل خدمة الموقع GPS في هاتفك.');
      var permission=await Geolocator.checkPermission();
      if(permission==LocationPermission.denied) permission=await Geolocator.requestPermission();
      if(permission==LocationPermission.denied || permission==LocationPermission.deniedForever) throw Exception('اسمح للتطبيق بالوصول إلى موقعك من إعدادات الهاتف.');
      final pos=await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy:LocationAccuracy.high,timeLimit:Duration(seconds:25)));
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
    } catch(e){if(mounted)setState(()=>message=e.toString().replaceFirst('Exception: ',''));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  String fmt(DateTime d)=>"${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}";
  @override Widget build(BuildContext context){
    final now=DateTime.now();
    final next=times.where((x)=>x.key!='الشروق'&&x.value.isAfter(now)).firstOrNull;
    final countdown=next==null?'سيتم تحديث الصلاة القادمة غداً':_duration(next.value.difference(now));
    return ListView(padding:const EdgeInsets.all(18),children:[
      const Text('تطبيق الصلوات',style:TextStyle(fontSize:24,fontWeight:FontWeight.bold,color:dark)),
      const SizedBox(height:12),
      Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(color:green,borderRadius:BorderRadius.circular(22)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('موقعك الحالي',style:TextStyle(color:Colors.white70)),
        Text(city,style:const TextStyle(color:Colors.white,fontSize:19,fontWeight:FontWeight.bold)),
        const SizedBox(height:8),Text(message,style:const TextStyle(color:Colors.white70)),
        Align(alignment:Alignment.centerLeft,child:IconButton(onPressed:busy?null:_locate,icon:busy?const CircularProgressIndicator(color:gold):const Icon(Icons.my_location,color:gold),tooltip:'تحديث الموقع')),
      ])),
      const SizedBox(height:18),
      if(next!=null) Container(padding:const EdgeInsets.all(18),decoration:BoxDecoration(color:dark,borderRadius:BorderRadius.circular(20)),child:Column(children:[
        const Text('الصلاة القادمة',style:TextStyle(color:Colors.white70)),
        Text(next.key,style:const TextStyle(color:Colors.white,fontSize:25,fontWeight:FontWeight.bold)),
        Text(fmt(next.value),style:const TextStyle(color:gold,fontSize:30,fontWeight:FontWeight.bold)),
        Text('المتبقي: $countdown',style:const TextStyle(color:Colors.white70)),
      ])),
      const SizedBox(height:18),
      const Text('مواقيت الصلاة اليوم',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold,color:dark)),
      const SizedBox(height:8),
      if(times.isEmpty) const Card(child:Padding(padding:EdgeInsets.all(16),child:Text('فعّل GPS واسمح بالموقع لعرض المواقيت الصحيحة.'))),
      for(final t in times) Card(elevation:0,color:Colors.white,child:ListTile(leading:const Icon(Icons.access_time,color:green),title:Text(t.key),trailing:Text(fmt(t.value),style:const TextStyle(color:green,fontWeight:FontWeight.bold,fontSize:17)))),
      const Text('الحساب مضبوط مبدئياً على طريقة رابطة العالم الإسلامي؛ راجع طريقة الحساب حسب بلدك أو الجهة الدينية المحلية.',style:TextStyle(fontSize:12,color:Colors.black54)),
    ]);
  }
  String _duration(Duration d)=>"${d.inHours.toString().padLeft(2, '0')}:${(d.inMinutes%60).toString().padLeft(2, '0')}:${(d.inSeconds%60).toString().padLeft(2, '0')}";
}

class AdhkarPage extends StatefulWidget { const AdhkarPage({super.key}); @override State<AdhkarPage> createState()=>_AdhkarPageState(); }
class _AdhkarPageState extends State<AdhkarPage>{
 int count=0;
 final groups=<String,List<String>>{
  'أذكار الصباح':['أصبحنا وأصبح الملك لله، والحمد لله، لا إله إلا الله وحده لا شريك له.','اللهم بك أصبحنا وبك أمسينا وبك نحيا وبك نموت وإليك النشور.','رضيت بالله رباً، وبالإسلام ديناً، وبمحمد صلى الله عليه وسلم نبياً.'],
  'أذكار المساء':['أمسينا وأمسى الملك لله، والحمد لله، لا إله إلا الله وحده لا شريك له.','اللهم بك أمسينا وبك أصبحنا وبك نحيا وبك نموت وإليك المصير.','رضيت بالله رباً، وبالإسلام ديناً، وبمحمد صلى الله عليه وسلم نبياً.'],
  'أذكار بعد الصلاة':['أستغفر الله. (ثلاثاً)','اللهم أنت السلام ومنك السلام، تباركت يا ذا الجلال والإكرام.','سبحان الله (33)، والحمد لله (33)، والله أكبر (33).'],
  'أذكار النوم والاستيقاظ':['باسمك اللهم أموت وأحيا.','الحمد لله الذي أحيانا بعدما أماتنا وإليه النشور.']
 };
 @override Widget build(BuildContext context)=>ListView(padding:const EdgeInsets.all(18),children:[
  const Text('الأذكار والتسبيح',style:TextStyle(fontSize:24,fontWeight:FontWeight.bold,color:dark)),
  for(final entry in groups.entries) Card(color:Colors.white,elevation:0,child:ExpansionTile(title:Text(entry.key,style:const TextStyle(fontWeight:FontWeight.bold)),children:[for(final z in entry.value) Padding(padding:const EdgeInsets.fromLTRB(16,4,16,14),child:Text(z,style:const TextStyle(fontSize:17,height:1.8)))])),
  const SizedBox(height:12),
  Container(padding:const EdgeInsets.all(22),decoration:BoxDecoration(color:green,borderRadius:BorderRadius.circular(22)),child:Column(children:[
   const Text('عداد التسبيح',style:TextStyle(color:Colors.white,fontSize:20)),
   Text('$count',style:const TextStyle(color:gold,fontSize:48,fontWeight:FontWeight.bold)),
   FilledButton(onPressed:()=>setState(()=>count++),style:FilledButton.styleFrom(backgroundColor:gold,foregroundColor:dark),child:const Text('سبّح')),
   TextButton(onPressed:()=>setState(()=>count=0),child:const Text('تصفير العداد',style:TextStyle(color:Colors.white))),
  ]))
 ]);
}

class InfoPage extends StatelessWidget {const InfoPage({super.key}); @override Widget build(BuildContext context)=>const Center(child:Padding(padding:EdgeInsets.all(25),child:Column(mainAxisSize:MainAxisSize.min,children:[Icon(Icons.explore,size:85,color:green),Text('اتجاه القبلة',style:TextStyle(fontSize:24,fontWeight:FontWeight.bold)),Text('سيتم تفعيل البوصلة بعد إضافة مستشعر الاتجاه واختبارها على الهاتف.',textAlign:TextAlign.center)])));}
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'الإعدادات',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: dark),
        ),
        const Card(
          child: ListTile(
            leading: Icon(Icons.gps_fixed),
            title: Text('الموقع التلقائي'),
            subtitle: Text('يتم تحديث الموقع عند فتح التطبيق أو العودة إليه'),
          ),
        ),
        const Card(
          child: ListTile(
            leading: Icon(Icons.volume_up),
            title: Text('الأذان'),
            subtitle: Text('إعداد اختيار صوت المؤذن قيد التطوير'),
          ),
        ),
        const Card(
          child: ListTile(
            leading: Icon(Icons.notifications),
            title: Text('التنبيهات'),
            subtitle: Text('سيتم تفعيل التنبيهات بعد اختبارها على الهاتف'),
          ),
        ),
        const Card(
          child: ListTile(
            leading: Icon(Icons.calculate),
            title: Text('طريقة الحساب'),
            subtitle: Text('رابطة العالم الإسلامي - قابلة للتغيير'),
          ),
        ),
      ],
    );
  }
}

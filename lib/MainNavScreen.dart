import 'package:flutter/material.dart';
import 'friends_screen.dart'; // افترض وجود هذا الملف
import 'results_screen.dart';
// import 'challenge_screen.dart';


class MainNavScreen extends StatefulWidget {
  const MainNavScreen({super.key});

  @override
  State<MainNavScreen> createState() => _MainNavScreenState();
}

class _MainNavScreenState extends State<MainNavScreen> {
  int _selectedIndex = 0;

  // قائمة الواجهات التي سيتم التنقل بينها
  // تم إضافة شاشة التحدي هنا
  static const List<Widget> _widgetOptions = <Widget>[
    ResultsScreen(),
    FriendsScreen(),
    // CreateChallengeScreen()
  ];

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: _widgetOptions,
      ),
      bottomNavigationBar: BottomNavigationBar(
        items: const <BottomNavigationBarItem>[
          BottomNavigationBarItem(
            icon: Icon(Icons.emoji_events_outlined),
            activeIcon: Icon(Icons.emoji_events),
            label: 'النتائج',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.people_outline),
            activeIcon: Icon(Icons.people),
            label: 'الأصدقاء',
          ),
          // [تعديل] تم إضافة أيقونة التحدي هنا
          // BottomNavigationBarItem(
          //   icon: Icon(Icons.flag_outlined),
          //   activeIcon: Icon(Icons.flag),
          //   label: 'التحدي',
          // ),
        ],
        currentIndex: _selectedIndex,
        onTap: _onItemTapped,
        backgroundColor: const Color(0xFF1F1F1F),
        selectedItemColor: Theme.of(context).colorScheme.secondary,
        unselectedItemColor: Colors.grey,
        type: BottomNavigationBarType.fixed,
        selectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold),
      ),
    );
  }
}

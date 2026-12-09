import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../events/events_screen.dart';
import '../search/search_screen.dart';
import '../settings/settings_screen.dart';
import '../subscriptions/my_subs_screen.dart';

/// 하단 탭 순서. [HomeShell.initialTab]에 이 값의 index를 넘긴다.
enum HomeTab { events, search, subscriptions, settings }

/// 하단 탭: 일정(03) · 검색(06) · 내 구독(07) · 설정(08)
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late int _tabIndex = widget.initialTab;

  void _selectTab(int index) => setState(() => _tabIndex = index);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tabIndex,
        children: [
          const EventsScreen(),
          const SearchScreen(),
          MySubsScreen(
              onFindFighters: () => _selectTab(HomeTab.search.index)),
          const SettingsScreen(),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.line)),
        ),
        child: BottomNavigationBar(
          currentIndex: _tabIndex,
          onTap: _selectTab,
          type: BottomNavigationBarType.fixed,
          backgroundColor: Colors.white,
          elevation: 0,
          selectedItemColor: AppColors.ink,
          unselectedItemColor: AppColors.sub,
          selectedFontSize: 12,
          unselectedFontSize: 12,
          selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w700),
          items: const [
            BottomNavigationBarItem(
                icon: Icon(Icons.event_note_outlined),
                activeIcon: Icon(Icons.event_note),
                label: '일정'),
            BottomNavigationBarItem(icon: Icon(Icons.search), label: '검색'),
            BottomNavigationBarItem(
                icon: Icon(Icons.bookmark_border),
                activeIcon: Icon(Icons.bookmark),
                label: '내 구독'),
            BottomNavigationBarItem(
                icon: Icon(Icons.settings_outlined),
                activeIcon: Icon(Icons.settings),
                label: '설정'),
          ],
        ),
      ),
    );
  }
}

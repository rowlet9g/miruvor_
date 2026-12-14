import 'dart:io';

import 'package:flutter/material.dart';
import 'package:miruvor/features/cellar/presentation/add_wine_page.dart';
import 'package:miruvor/features/cellar/presentation/add_stock_flow.dart';
import 'package:miruvor/features/cellar/presentation/cellar_inventory_page.dart';
import 'package:miruvor/features/cellar/presentation/label_settings.dart';
import 'package:miruvor/features/home/presentation/home_page.dart';
import 'package:miruvor/features/price_check/presentation/price_check_page.dart';
import 'package:miruvor/features/tasting_notes/presentation/tasting_notes_page.dart';
import 'package:miruvor/features/updates/update_page.dart';
import 'package:miruvor/features/wine_search/presentation/wine_search_page.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;

  static const _titles = [
    'Miruvor',
    '내 셀러',
    'Tasting Notes',
    'Price Check',
    'Wine Search',
  ];

  static const _pages = [
    HomePage(),
    CellarInventoryPage(),
    TastingNotesPage(),
    PriceCheckPage(),
    WineSearchPage(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_selectedIndex]),
        actions: [
          if (_selectedIndex == 0 && Platform.isAndroid)
            IconButton(
              tooltip: '앱 업데이트',
              icon: const Icon(Icons.system_update_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const UpdatePage()),
              ),
            ),
          if (_selectedIndex == 0)
            IconButton(
              tooltip: 'AI 라벨 설정',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => showLabelSettings(context),
            ),
          IconButton(
            tooltip: _selectedIndex == 1 ? '보유 와인 추가' : '와인 추가',
            icon: const Icon(Icons.add),
            onPressed: () {
              if (_selectedIndex == 1) {
                addCellarStock(context);
                return;
              }
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (context) => const AddWinePage(),
                ),
              );
            },
          ),
        ],
      ),
      body: IndexedStack(index: _selectedIndex, children: _pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          setState(() => _selectedIndex = index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.wine_bar_outlined),
            selectedIcon: Icon(Icons.wine_bar),
            label: '내 셀러',
          ),
          NavigationDestination(
            icon: Icon(Icons.edit_note_outlined),
            selectedIcon: Icon(Icons.edit_note),
            label: 'Notes',
          ),
          NavigationDestination(
            icon: Icon(Icons.price_check_outlined),
            selectedIcon: Icon(Icons.price_check),
            label: 'Prices',
          ),
          NavigationDestination(
            icon: Icon(Icons.search_outlined),
            selectedIcon: Icon(Icons.search),
            label: 'Search',
          ),
        ],
      ),
    );
  }
}

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:miruvor/app/pixels.dart';
import 'package:miruvor/app/theme.dart';
import 'package:miruvor/features/cellar/presentation/label_settings.dart';
import 'package:miruvor/features/cellar/presentation/rack_page.dart';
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
  int _tab = 1;
  String? _focus;
  static const titles = ['와인 찾기', '내 셀러', '핫딜', '시음 노트'];
  static const glyphs = [Glyph.find, Glyph.bottles, Glyph.deal, Glyph.journal];

  void focus(String id) => setState(() {
        _focus = id;
        _tab = 1;
      });

  Future<void> _settings() async {
    final action = await showModalBottomSheet<int>(
        context: context,
        builder: (ctx) => SafeArea(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              ListTile(
                  leading: const PixelIcon(Glyph.lens),
                  title: const Text('AI 라벨 설정'),
                  onTap: () => Navigator.pop(ctx, 1)),
              if (Platform.isAndroid)
                ListTile(
                    leading: const Icon(Icons.system_update_outlined),
                    title: const Text('앱 업데이트'),
                    onTap: () => Navigator.pop(ctx, 2)),
              ListTile(
                  leading: const PixelIcon(Glyph.journal),
                  title: const Text('오픈소스 라이선스'),
                  onTap: () => Navigator.pop(ctx, 3))
            ])));
    if (!mounted) return;
    switch (action) {
      case 1:
        await showLabelSettings(context);
      case 2:
        await Navigator.push<void>(
            context, MaterialPageRoute(builder: (_) => const UpdatePage()));
      case 3:
        showLicensePage(context: context, applicationName: 'Miruvor');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          titleSpacing: 20,
          toolbarHeight: 64,
          title: Text(titles[_tab]),
          actions: [
            IconButton(
                tooltip: '설정',
                onPressed: _settings,
                icon: const PixelIcon(Glyph.gear, color: muted)),
            const SizedBox(width: 8)
          ]),
      body: Center(
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: IndexedStack(index: _tab, children: [
                WineSearchPage(onStock: focus),
                RackPage(focusId: _focus),
                PriceCheckPage(onStock: focus),
                const TastingNotesPage()
              ]))),
      bottomNavigationBar: DecoratedBox(
          decoration:
              const BoxDecoration(border: Border(top: BorderSide(color: rule))),
          child: Padding(
              padding: const EdgeInsets.only(top: 1),
              child: NavigationBar(
                  selectedIndex: _tab,
                  onDestinationSelected: (i) => setState(() => _tab = i),
                  labelTextStyle: WidgetStateProperty.resolveWith((states) {
                    final on = states.contains(WidgetState.selected);
                    return TextStyle(
                        color: on ? burgundy : muted,
                        fontSize: 13,
                        fontWeight: on ? FontWeight.w700 : FontWeight.w500);
                  }),
                  destinations: [
                    for (int i = 0; i < 4; i++)
                      NavigationDestination(
                          icon: PixelIcon(glyphs[i], color: muted),
                          selectedIcon: PixelIcon(glyphs[i], color: burgundy),
                          label: titles[i])
                  ]))));
}

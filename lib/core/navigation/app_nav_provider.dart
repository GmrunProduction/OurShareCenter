import 'package:flutter_riverpod/flutter_riverpod.dart';

enum AppNavTab { home, image, document, video }

class AppNavTabNotifier extends Notifier<AppNavTab> {
  @override
  AppNavTab build() => AppNavTab.home;

  void select(AppNavTab tab) => state = tab;
}

final appNavTabProvider = NotifierProvider<AppNavTabNotifier, AppNavTab>(
  AppNavTabNotifier.new,
);

class SidebarExpandedNotifier extends Notifier<bool> {
  @override
  bool build() => false; // ค่าเริ่มต้นย่อเป็น Icon Rail ตามรูปที่ 1

  void toggle() => state = !state;

  void setExpanded(bool expanded) => state = expanded;
}

final sidebarExpandedProvider = NotifierProvider<SidebarExpandedNotifier, bool>(
  SidebarExpandedNotifier.new,
);

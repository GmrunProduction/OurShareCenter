import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/profile/data/profile_repository.dart';
import '../../features/profile/presentation/edit_profile_popup.dart';
import '../config/app_info.dart';
import '../navigation/app_nav_provider.dart';
import '../supabase/supabase_provider.dart';
import 'gm_logo.dart';
import 'mobile_account_panel.dart';
import 'settings_menu_button.dart';

/// อ่าน Path จริงของหน้าที่แสดงอยู่บนสุด รองรับทั้ง context.go และ context.push ภายใน ShellRoute
String _currentRouterLocation(GoRouter router) {
  final RouteMatchList configuration =
      router.routerDelegate.currentConfiguration;
  if (configuration.isEmpty) return '/feed';
  final RouteMatch lastMatch = configuration.last;
  final RouteMatchList matchList = lastMatch is ImperativeRouteMatch
      ? lastMatch.matches
      : configuration;
  final path = matchList.uri.path;
  return path.isEmpty ? '/feed' : path;
}

class AppShell extends ConsumerWidget {
  final Widget child;

  const AppShell({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = GoRouter.of(context);
    final isDesktop = MediaQuery.sizeOf(context).width >= 700;
    final activeTab = ref.watch(appNavTabProvider);
    final profile = ref.watch(myProfileProvider).value;

    return ListenableBuilder(
      listenable: router.routerDelegate,
      builder: (context, _) {
        final location = _currentRouterLocation(router);
        final canPop = router.canPop();

        void onTapNav(AppNavTab tab) {
          ref.read(appNavTabProvider.notifier).select(tab);
          if (location != '/feed') router.go('/feed');
        }

        void openMyProfile() {
          if (profile != null) {
            router.go('/user/${profile.id}');
          }
        }

        if (isDesktop) {
          return _DesktopShell(
            activeTab: activeTab,
            location: location,
            onTapNav: onTapNav,
            onOpenMyProfile: openMyProfile,
            child: child,
          );
        }

        return _MobileShell(
          activeTab: activeTab,
          location: location,
          canPop: canPop,
          onTapNav: onTapNav,
          onOpenMyProfile: openMyProfile,
          child: child,
        );
      },
    );
  }
}

// ============================================================================
// MOBILE SHELL (ตามแบบร่างมือถือรูปที่ 1 และ 2 + ปุ่ม ← และ X อัปเดตจริงทุกหน้า!)
// ============================================================================
class _MobileShell extends ConsumerStatefulWidget {
  final AppNavTab activeTab;
  final String location;
  final bool canPop;
  final ValueChanged<AppNavTab> onTapNav;
  final VoidCallback onOpenMyProfile;
  final Widget child;

  const _MobileShell({
    required this.activeTab,
    required this.location,
    required this.canPop,
    required this.onTapNav,
    required this.onOpenMyProfile,
    required this.child,
  });

  @override
  ConsumerState<_MobileShell> createState() => _MobileShellState();
}

class _MobileShellState extends ConsumerState<_MobileShell>
    with SingleTickerProviderStateMixin {
  late final AnimationController _panelController;
  late final Animation<double> _fadeAnim;
  late final Animation<Offset> _slideAnim;
  bool _panelOpen = false;

  @override
  void initState() {
    super.initState();
    _panelController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    final curved = CurvedAnimation(
      parent: _panelController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _fadeAnim = curved;
    _slideAnim = Tween<Offset>(
      begin: const Offset(0.0, 0.25),
      end: Offset.zero,
    ).animate(curved);
  }

  @override
  void dispose() {
    _panelController.dispose();
    super.dispose();
  }

  void _togglePanel() {
    setState(() => _panelOpen = !_panelOpen);
    if (_panelOpen) {
      _panelController.forward();
    } else {
      _panelController.reverse();
    }
  }

  void _closePanel() {
    if (!_panelOpen) return;
    setState(() => _panelOpen = false);
    _panelController.reverse();
  }

  String _headerTitle() {
    final loc = widget.location;
    if (loc == '/feed') {
      return switch (widget.activeTab) {
        AppNavTab.home => 'Home',
        AppNavTab.image => 'Image',
        AppNavTab.document => 'Document',
        AppNavTab.video => 'Video',
      };
    }
    if (loc == '/about') return 'About';
    if (loc == '/edit-profile') return 'Edit Profile';
    if (loc.startsWith('/user/')) return 'Profile';
    if (loc.startsWith('/post/')) return '';
    return AppInfo.shortName;
  }

  bool get _isSubRoute => widget.location != '/feed';

  @override
  Widget build(BuildContext context) {
    final router = GoRouter.of(context);
    final profile = ref.watch(myProfileProvider).value;
    final email = ref.watch(supabaseClientProvider).auth.currentUser?.email;
    final colors = Theme.of(context).colorScheme;
    final dividerColor = Theme.of(context).dividerColor.withValues(alpha: 0.2);
    final isFeed = widget.location == '/feed';
    final isPostRoute = widget.location.startsWith('/post/');
    final isMyProfile =
        profile != null && widget.location == '/user/${profile.id}';
    final showBackButton =
        isPostRoute || (widget.location.startsWith('/user/') && widget.canPop);
    final title = _headerTitle();

    void handleTab(AppNavTab tab) {
      _closePanel();
      widget.onTapNav(tab);
    }

    void goBack() {
      _closePanel();
      if (router.canPop()) {
        router.pop();
      } else {
        router.go('/feed');
      }
    }

    return Scaffold(
      body: Column(
        children: [
          // Header บน: (← ย้อนกลับ) + GM Logo + ชื่อหน้า + (X ออกหน้าย่อย)
          Container(
            color: colors.surfaceContainerLow,
            child: SafeArea(
              bottom: false,
              child: Container(
                height: 54,
                padding: EdgeInsets.only(
                  left: showBackButton ? 4 : 14,
                  right: _isSubRoute ? 4 : 14,
                ),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: dividerColor)),
                ),
                child: Row(
                  children: [
                    if (showBackButton)
                      IconButton(
                        tooltip: 'ย้อนกลับ',
                        onPressed: goBack,
                        icon: const Icon(Icons.arrow_back_rounded, size: 24),
                      ),
                    GestureDetector(
                      onTap: () => handleTab(AppNavTab.home),
                      child: const GmLogo(width: 52, height: 24),
                    ),
                    if (title.isNotEmpty) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ] else
                      const Spacer(),
                    if (_isSubRoute)
                      IconButton(
                        tooltip: isPostRoute ? 'ปิดกลับหน้าหลัก' : 'ปิด',
                        onPressed: () {
                          _closePanel();
                          if (isPostRoute) {
                            router.go('/feed');
                          } else {
                            goBack();
                          }
                        },
                        icon: const Icon(Icons.close_rounded, size: 26),
                      ),
                  ],
                ),
              ),
            ),
          ),

          // เนื้อหาหลัก + Account Setting Panel ลอยขึ้นเหนือ Bottom Bar
          Expanded(
            child: Stack(
              children: [
                widget.child,
                AnimatedBuilder(
                  animation: _panelController,
                  builder: (context, _) {
                    if (_panelController.isDismissed) {
                      return const SizedBox.shrink();
                    }
                    return Positioned.fill(
                      child: Stack(
                        children: [
                          GestureDetector(
                            onTap: _closePanel,
                            child: FadeTransition(
                              opacity: _fadeAnim,
                              child: Container(
                                color: Colors.black.withValues(alpha: 0.35),
                              ),
                            ),
                          ),
                          Align(
                            alignment: Alignment.bottomCenter,
                            child: FadeTransition(
                              opacity: _fadeAnim,
                              child: SlideTransition(
                                position: _slideAnim,
                                child: MobileAccountPanel(
                                  profile: profile,
                                  email: email,
                                  onClose: _closePanel,
                                  onOpenProfile: widget.onOpenMyProfile,
                                  onCustomize: () {
                                    if (profile != null) {
                                      EditProfilePopup.show(context, profile);
                                    }
                                  },
                                  onOpenAbout: () => router.go('/about'),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),

          // Bottom Bar 5 ไอคอน ไม่มีข้อความกำกับ (ตรงกลาง = Avatar!)
          Container(
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              border: Border(top: BorderSide(color: dividerColor)),
            ),
            child: SafeArea(
              top: false,
              child: SizedBox(
                height: 60,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _MobileBottomIcon(
                      icon: Icons.home_outlined,
                      selectedIcon: Icons.home_rounded,
                      selected:
                          isFeed &&
                          !_panelOpen &&
                          widget.activeTab == AppNavTab.home,
                      onTap: () => handleTab(AppNavTab.home),
                    ),
                    _MobileBottomIcon(
                      icon: Icons.image_outlined,
                      selectedIcon: Icons.image_rounded,
                      selected:
                          isFeed &&
                          !_panelOpen &&
                          widget.activeTab == AppNavTab.image,
                      onTap: () => handleTab(AppNavTab.image),
                    ),
                    InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _togglePanel,
                      child: Container(
                        padding: const EdgeInsets.all(2.5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: (_panelOpen || isMyProfile)
                              ? Border.all(color: colors.primary, width: 2.2)
                              : Border.all(
                                  color: colors.outlineVariant.withValues(
                                    alpha: 0.6,
                                  ),
                                  width: 1.2,
                                ),
                        ),
                        child: _AvatarIcon(
                          avatarUrl: profile?.avatarUrl,
                          radius: 19,
                        ),
                      ),
                    ),
                    _MobileBottomIcon(
                      icon: Icons.description_outlined,
                      selectedIcon: Icons.description_rounded,
                      selected:
                          isFeed &&
                          !_panelOpen &&
                          widget.activeTab == AppNavTab.document,
                      onTap: () => handleTab(AppNavTab.document),
                    ),
                    _MobileBottomIcon(
                      icon: Icons.videocam_outlined,
                      selectedIcon: Icons.videocam_rounded,
                      selected:
                          isFeed &&
                          !_panelOpen &&
                          widget.activeTab == AppNavTab.video,
                      onTap: () => handleTab(AppNavTab.video),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MobileBottomIcon extends StatelessWidget {
  final IconData icon;
  final IconData selectedIcon;
  final bool selected;
  final VoidCallback onTap;

  const _MobileBottomIcon({
    required this.icon,
    required this.selectedIcon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return IconButton(
      onPressed: onTap,
      icon: Icon(
        selected ? selectedIcon : icon,
        size: 27,
        color: selected ? colors.primary : colors.onSurfaceVariant,
      ),
    );
  }
}

// ============================================================================
// DESKTOP SHELL (คงเดิม 100% ตามแบบร่าง Desktop รูปที่ 1, 2, 3)
// ============================================================================
class _DesktopShell extends ConsumerStatefulWidget {
  final AppNavTab activeTab;
  final String location;
  final ValueChanged<AppNavTab> onTapNav;
  final VoidCallback onOpenMyProfile;
  final Widget child;

  const _DesktopShell({
    required this.activeTab,
    required this.location,
    required this.onTapNav,
    required this.onOpenMyProfile,
    required this.child,
  });

  @override
  ConsumerState<_DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends ConsumerState<_DesktopShell>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeAnim;
  late final Animation<Offset> _slideAnim;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      value: ref.read(sidebarExpandedProvider) ? 1.0 : 0.0,
    );
    final curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _fadeAnim = curved;
    _slideAnim = Tween<Offset>(
      begin: const Offset(-1.0, 0.0),
      end: Offset.zero,
    ).animate(curved);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _closeSidebar() {
    ref.read(sidebarExpandedProvider.notifier).setExpanded(false);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(sidebarExpandedProvider, (_, expanded) {
      if (expanded) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    });

    final profile = ref.watch(myProfileProvider).value;
    final colors = Theme.of(context).colorScheme;
    final dividerColor = Theme.of(context).dividerColor.withValues(alpha: 0.2);

    return Scaffold(
      body: Stack(
        children: [
          Row(
            children: [
              RepaintBoundary(
                child: _CollapsedRail(
                  activeTab: widget.activeTab,
                  location: widget.location,
                  avatarUrl: profile?.avatarUrl,
                  displayName: profile?.displayName,
                  myProfileId: profile?.id,
                  onTapNav: widget.onTapNav,
                  onOpenMyProfile: widget.onOpenMyProfile,
                  onExpand: () => ref
                      .read(sidebarExpandedProvider.notifier)
                      .setExpanded(true),
                ),
              ),
              VerticalDivider(width: 1, thickness: 1, color: dividerColor),
              Expanded(child: RepaintBoundary(child: widget.child)),
            ],
          ),
          AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              if (_controller.isDismissed) return const SizedBox.shrink();
              return Positioned.fill(
                child: IgnorePointer(
                  ignoring: _controller.isDismissed,
                  child: Stack(
                    children: [
                      GestureDetector(
                        onTap: _closeSidebar,
                        child: FadeTransition(
                          opacity: _fadeAnim,
                          child: Container(
                            color: Colors.black.withValues(alpha: 0.35),
                          ),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: SlideTransition(
                          position: _slideAnim,
                          child: RepaintBoundary(
                            child: Material(
                              elevation: 12,
                              color: colors.surfaceContainerLow,
                              child: SizedBox(
                                width: 248,
                                height: double.infinity,
                                child: _ExpandedSidebarPanel(
                                  activeTab: widget.activeTab,
                                  location: widget.location,
                                  avatarUrl: profile?.avatarUrl,
                                  displayName: profile?.displayName,
                                  myProfileId: profile?.id,
                                  onCollapse: _closeSidebar,
                                  onTapNav: (tab) {
                                    widget.onTapNav(tab);
                                    _closeSidebar();
                                  },
                                  onOpenMyProfile: () {
                                    widget.onOpenMyProfile();
                                    _closeSidebar();
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _CollapsedRail extends StatelessWidget {
  final AppNavTab activeTab;
  final String location;
  final String? avatarUrl;
  final String? displayName;
  final String? myProfileId;
  final ValueChanged<AppNavTab> onTapNav;
  final VoidCallback onOpenMyProfile;
  final VoidCallback onExpand;

  const _CollapsedRail({
    required this.activeTab,
    required this.location,
    required this.avatarUrl,
    required this.displayName,
    required this.myProfileId,
    required this.onTapNav,
    required this.onOpenMyProfile,
    required this.onExpand,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isFeedRoute = location == '/feed';
    final isMyProfileRoute =
        myProfileId != null && location == '/user/$myProfileId';

    return Container(
      width: 72,
      color: colors.surfaceContainerLow,
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 16),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => onTapNav(AppNavTab.home),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: GmLogo(width: 52, height: 24),
              ),
            ),
            const SizedBox(height: 10),
            IconButton(
              tooltip: 'ขยายแถบเมนู',
              onPressed: onExpand,
              icon: const Icon(Icons.menu_rounded, size: 26),
            ),
            const SizedBox(height: 8),
            _RailIconItem(
              icon: Icons.home_outlined,
              selectedIcon: Icons.home_rounded,
              label: 'Home',
              selected: isFeedRoute && activeTab == AppNavTab.home,
              onTap: () => onTapNav(AppNavTab.home),
            ),
            _RailIconItem(
              icon: Icons.image_outlined,
              selectedIcon: Icons.image_rounded,
              label: 'Image',
              selected: isFeedRoute && activeTab == AppNavTab.image,
              onTap: () => onTapNav(AppNavTab.image),
            ),
            _RailIconItem(
              icon: Icons.description_outlined,
              selectedIcon: Icons.description_rounded,
              label: 'Document',
              selected: isFeedRoute && activeTab == AppNavTab.document,
              onTap: () => onTapNav(AppNavTab.document),
            ),
            _RailIconItem(
              icon: Icons.videocam_outlined,
              selectedIcon: Icons.videocam_rounded,
              label: 'Video',
              selected: isFeedRoute && activeTab == AppNavTab.video,
              onTap: () => onTapNav(AppNavTab.video),
            ),
            const Spacer(),
            const SettingsMenuButton(
              alignmentOffset: Offset(58, -180),
              icon: Icon(Icons.more_horiz_rounded, size: 22),
            ),
            const SizedBox(height: 4),
            Tooltip(
              message: displayName ?? 'โปรไฟล์ของฉัน',
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onOpenMyProfile,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: isMyProfileRoute
                        ? Border.all(color: colors.primary, width: 2)
                        : null,
                  ),
                  child: _AvatarIcon(avatarUrl: avatarUrl, radius: 18),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

class _ExpandedSidebarPanel extends StatelessWidget {
  final AppNavTab activeTab;
  final String location;
  final String? avatarUrl;
  final String? displayName;
  final String? myProfileId;
  final VoidCallback onCollapse;
  final ValueChanged<AppNavTab> onTapNav;
  final VoidCallback onOpenMyProfile;

  const _ExpandedSidebarPanel({
    required this.activeTab,
    required this.location,
    required this.avatarUrl,
    required this.displayName,
    required this.myProfileId,
    required this.onCollapse,
    required this.onTapNav,
    required this.onOpenMyProfile,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isFeedRoute = location == '/feed';
    final isMyProfileRoute =
        myProfileId != null && location == '/user/$myProfileId';

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => onTapNav(AppNavTab.home),
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    GmLogo(height: 30),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        AppInfo.shortName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Align(
              alignment: Alignment.centerLeft,
              child: IconButton(
                tooltip: 'ย่อแถบเมนู',
                onPressed: onCollapse,
                icon: const Icon(Icons.chevron_left_rounded, size: 28),
              ),
            ),
          ),
          const SizedBox(height: 8),
          _ExpandedMenuItem(
            icon: Icons.home_outlined,
            selectedIcon: Icons.home_rounded,
            label: 'Home',
            selected: isFeedRoute && activeTab == AppNavTab.home,
            onTap: () => onTapNav(AppNavTab.home),
          ),
          _ExpandedMenuItem(
            icon: Icons.image_outlined,
            selectedIcon: Icons.image_rounded,
            label: 'Image',
            selected: isFeedRoute && activeTab == AppNavTab.image,
            onTap: () => onTapNav(AppNavTab.image),
          ),
          _ExpandedMenuItem(
            icon: Icons.description_outlined,
            selectedIcon: Icons.description_rounded,
            label: 'Document',
            selected: isFeedRoute && activeTab == AppNavTab.document,
            onTap: () => onTapNav(AppNavTab.document),
          ),
          _ExpandedMenuItem(
            icon: Icons.videocam_outlined,
            selectedIcon: Icons.videocam_rounded,
            label: 'Video',
            selected: isFeedRoute && activeTab == AppNavTab.video,
            onTap: () => onTapNav(AppNavTab.video),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 6, 12),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: onOpenMyProfile,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      decoration: isMyProfileRoute
                          ? BoxDecoration(
                              color: colors.primaryContainer.withValues(
                                alpha: 0.6,
                              ),
                              borderRadius: BorderRadius.circular(12),
                            )
                          : null,
                      child: Row(
                        children: [
                          _AvatarIcon(avatarUrl: avatarUrl, radius: 17),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              displayName ?? 'Me',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SettingsMenuButton(alignmentOffset: Offset(44, -180)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RailIconItem extends StatelessWidget {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _RailIconItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Tooltip(
        message: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: selected
                  ? colors.primaryContainer.withValues(alpha: 0.75)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              selected ? selectedIcon : icon,
              color: selected
                  ? colors.onPrimaryContainer
                  : colors.onSurfaceVariant,
              size: 24,
            ),
          ),
        ),
      ),
    );
  }
}

class _ExpandedMenuItem extends StatelessWidget {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ExpandedMenuItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final fgColor = selected
        ? colors.onPrimaryContainer
        : colors.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            color: selected
                ? colors.primaryContainer.withValues(alpha: 0.75)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(selected ? selectedIcon : icon, color: fgColor, size: 23),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: fgColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AvatarIcon extends StatelessWidget {
  final String? avatarUrl;
  final double radius;

  const _AvatarIcon({this.avatarUrl, required this.radius});

  @override
  Widget build(BuildContext context) {
    final size = radius * 2;
    return CircleAvatar(
      radius: radius,
      child: avatarUrl != null
          ? ClipOval(
              child: CachedNetworkImage(
                imageUrl: avatarUrl!,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorWidget: (_, _, _) => Icon(Icons.person, size: radius),
              ),
            )
          : Icon(Icons.person, size: radius * 1.15),
    );
  }
}

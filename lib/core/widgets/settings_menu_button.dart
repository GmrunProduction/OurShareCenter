import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/data/auth_repository.dart';
import '../../features/profile/data/profile_repository.dart';
import '../../features/profile/presentation/edit_profile_popup.dart';
import '../theme/theme_provider.dart';

class SettingsMenuButton extends ConsumerWidget {
  final Widget? icon;
  final Offset alignmentOffset;

  const SettingsMenuButton({
    super.key,
    this.icon,
    this.alignmentOffset = const Offset(36, -180),
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentTheme = ref.watch(themeModeProvider);
    final colors = Theme.of(context).colorScheme;

    return MenuAnchor(
      alignmentOffset: alignmentOffset,
      style: MenuStyle(
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(vertical: 8),
        ),
      ),
      builder: (context, controller, child) {
        return IconButton(
          tooltip: 'ตั้งค่าบัญชี',
          onPressed: () {
            if (controller.isOpen) {
              controller.close();
            } else {
              controller.open();
            }
          },
          icon: icon ?? const Icon(Icons.more_horiz_rounded),
        );
      },
      menuChildren: [
        SubmenuButton(
          leadingIcon: const Icon(Icons.contrast_rounded, size: 20),
          menuChildren: [
            MenuItemButton(
              leadingIcon: Icon(
                currentTheme == ThemeMode.dark
                    ? Icons.check_rounded
                    : Icons.dark_mode_outlined,
                size: 18,
              ),
              onPressed: () =>
                  ref.read(themeModeProvider.notifier).setTheme(ThemeMode.dark),
              child: const Text('Dark'),
            ),
            MenuItemButton(
              leadingIcon: Icon(
                currentTheme == ThemeMode.light
                    ? Icons.check_rounded
                    : Icons.light_mode_outlined,
                size: 18,
              ),
              onPressed: () => ref
                  .read(themeModeProvider.notifier)
                  .setTheme(ThemeMode.light),
              child: const Text('Light'),
            ),
            MenuItemButton(
              leadingIcon: Icon(
                currentTheme == ThemeMode.system
                    ? Icons.check_rounded
                    : Icons.settings_suggest_outlined,
                size: 18,
              ),
              onPressed: () => ref
                  .read(themeModeProvider.notifier)
                  .setTheme(ThemeMode.system),
              child: const Text('System'),
            ),
          ],
          child: const Text('Theme'),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.edit_outlined, size: 20),
          onPressed: () {
            final profile = ref.read(myProfileProvider).value;
            if (profile != null) {
              EditProfilePopup.show(context, profile);
            }
          },
          child: const Text('Customize'),
        ),
        const Divider(height: 12),
        MenuItemButton(
          leadingIcon: const Icon(Icons.help_outline_rounded, size: 20),
          onPressed: () => context.go('/about'),
          child: const Text('About'),
        ),
        MenuItemButton(
          leadingIcon: Icon(
            Icons.logout_rounded,
            size: 20,
            color: colors.error,
          ),
          onPressed: () => ref.read(authRepositoryProvider).signOut(),
          child: Text('Log Out', style: TextStyle(color: colors.error)),
        ),
      ],
    );
  }
}

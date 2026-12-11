import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/app_state.dart';
import '../onboarding/name_field.dart';
import '../studio/studio_providers.dart' show speakerProvider;

/// One tab of the shell (ARCHITECTURE 2). New mini-games are added by appending a spec.
class TabSpec {
  const TabSpec({required this.id, required this.icon, required this.label, this.comingSoon = false});
  final String id;
  final IconData icon;
  final String label;
  final bool comingSoon;
}

const tabs = [
  TabSpec(id: 'studio', icon: Icons.checkroom_rounded, label: 'Studio'),
  TabSpec(id: 'challenge', icon: Icons.emoji_events_rounded, label: 'Challenge'),
  TabSpec(id: 'looks', icon: Icons.photo_library_rounded, label: 'My Looks'),
];

/// Persistent frame: name badge (top left, tap to rename), sound toggle (top right), tab bar (bottom).
class ShellScreen extends ConsumerWidget {
  const ShellScreen({super.key, required this.child, this.location = '/studio'});

  final Widget child;

  /// The current route ('/studio', '/looks'): picks the highlighted tab.
  final String location;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Palette.cloudCream, Palette.blushMist],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              const _TopBar(),
              Expanded(child: child),
              _TabBar(
                active: location.split('/').where((p) => p.isNotEmpty).firstOrNull ?? 'studio',
                // the tab being left must go quiet before the next one greets the child
                onLeave: () => ref.read(speakerProvider).value?.stop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopBar extends ConsumerWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(profileProvider)?.name ?? '';
    final soundOn = ref.watch(settingsProvider).soundOn;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Row(
        children: [
          Flexible(
            child: Semantics(
              button: true,
              label: 'Your name: $name. Tap to change it.',
              child: GestureDetector(
                key: const Key('name_badge'),
                onTap: () => showRenameSheet(context, ref),
                child: Container(
                  height: Sizes.minTap,
                  padding: const EdgeInsets.only(left: 6, right: 18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Colors.white, Palette.blushMist]),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: const Color(0xFFF6B8CD), width: 2),
                    boxShadow: [
                      BoxShadow(
                        color: Palette.amethyst.withValues(alpha: 0.18),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(colors: [Color(0xFFFFE7A3), Palette.topazGold]),
                        ),
                        child: const Icon(Icons.star_rounded, color: Colors.white, size: 30),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          name,
                          key: const Key('name_badge_text'),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Palette.plumInk),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const Spacer(),
          Semantics(
            button: true,
            toggled: soundOn,
            label: soundOn ? 'Sound on' : 'Sound off',
            child: GestureDetector(
              key: const Key('sound_toggle'),
              onTap: () => ref.read(settingsProvider.notifier).toggleSound(),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    center: const Alignment(-0.3, -0.35),
                    colors: soundOn
                        ? [const Color(0xFF9FB0FF), Palette.sapphire]
                        : [Colors.white, const Color(0xFFD9CCE8)],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Palette.amethyst.withValues(alpha: 0.25),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Icon(
                  soundOn ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                  color: soundOn ? Colors.white : Palette.plumInk.withValues(alpha: 0.6),
                  size: 32,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Rename from the name badge: deliberately not behind the grown-up gate (ARCHITECTURE 2).
Future<void> showRenameSheet(BuildContext context, WidgetRef ref) async {
  final ctrl = TextEditingController(text: ref.read(profileProvider)?.name ?? '');
  Future<void> save(String v) async {
    await ref.read(profileProvider.notifier).setName(v);
    if (context.mounted) Navigator.of(context).pop();
  }

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Palette.cloudCream,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + MediaQuery.viewInsetsOf(ctx).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'What should I call you?',
            style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Palette.plumInk),
          ),
          const SizedBox(height: 20),
          NameField(controller: ctrl, onSubmitted: save),
          const SizedBox(height: 20),
          CandyButton(
            key: const Key('rename_save'),
            label: 'Save',
            icon: Icons.check_rounded,
            onPressed: () => save(ctrl.text),
          ),
        ],
      ),
    ),
  );
  ctrl.dispose();
}

class _TabBar extends StatelessWidget {
  const _TabBar({required this.active, required this.onLeave});

  final String active;
  final VoidCallback onLeave;

  void _soon(BuildContext context, TabSpec t) {
    final m = ScaffoldMessenger.of(context);
    m.hideCurrentSnackBar();
    m.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Palette.plumInk,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        duration: const Duration(seconds: 2),
        content: Row(
          children: [
            const Icon(Icons.auto_awesome_rounded, color: Palette.topazGold),
            const SizedBox(width: 10),
            Text('${t.label} is coming soon!', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(8, 6, 8, 6 + bottom),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(color: Palette.amethyst.withValues(alpha: 0.15), blurRadius: 12, offset: const Offset(0, -3)),
        ],
      ),
      child: Row(
        children: [
          for (final t in tabs)
            Expanded(
              child: Semantics(
                button: true,
                selected: t.id == active,
                label: t.comingSoon ? '${t.label}, coming soon' : t.label,
                child: GestureDetector(
                  key: Key('tab_${t.id}'),
                  behavior: HitTestBehavior.opaque,
                  onTap: t.comingSoon
                      ? () => _soon(context, t)
                      : (t.id == active
                            ? null
                            : () {
                                onLeave();
                                context.go('/${t.id}');
                              }),
                  child: SizedBox(
                    height: 68,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Opacity(
                          opacity: t.comingSoon ? 0.45 : 1,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: 56,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: t.id == active ? Palette.blushMist : Colors.transparent,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Icon(
                                  t.icon,
                                  size: 32,
                                  color: t.id == active ? Palette.rubyPink : Palette.plumInk,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                t.label,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: t.id == active ? Palette.rubyPink : Palette.plumInk,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (t.comingSoon)
                          Positioned(
                            top: 2,
                            right: 12,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: Palette.topazGold,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Text(
                                'Soon',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Colors.white),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

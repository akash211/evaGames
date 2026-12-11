import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/app_state.dart';
import '../../data/local_store.dart';
import 'name_field.dart';

/// First launch: asks the child's name (ARCHITECTURE 2). Skipping uses "Superstar".
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _name = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _done(String raw) async {
    if (_saving) return;
    setState(() => _saving = true);
    await ref.read(profileProvider.notifier).setName(raw);
    if (mounted) context.go('/studio');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Palette.cloudCream, Palette.blushMist, Palette.lilacMilk],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const _SparkleBadge(),
                  const SizedBox(height: 20),
                  const Text(
                    'Hello!\nWhat’s your name?',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 36, height: 1.15, fontWeight: FontWeight.w900, color: Palette.plumInk),
                  ),
                  const SizedBox(height: 28),
                  NameField(controller: _name, onSubmitted: _done),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.family_restroom_rounded, color: Palette.amethyst, size: 28),
                        SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            'A grown-up can help you type it',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Palette.plumInk),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 32),
                  CandyButton(
                    key: const Key('onboarding_go'),
                    label: 'Let’s go!',
                    icon: Icons.auto_awesome_rounded,
                    onPressed: () => _done(_name.text),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 56,
                    child: TextButton(
                      key: const Key('onboarding_skip'),
                      onPressed: () => _done(''),
                      child: Text(
                        'Skip – call me ${Profile.defaultName}',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Palette.amethyst),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SparkleBadge extends StatelessWidget {
  const _SparkleBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 112,
      height: 112,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const RadialGradient(
          center: Alignment(-0.3, -0.35),
          colors: [Colors.white, Color(0xFFFFD6E5), Palette.rubyPink],
          stops: [0, 0.45, 1],
        ),
        boxShadow: [
          BoxShadow(color: Palette.rubyPink.withValues(alpha: 0.35), blurRadius: 24, offset: const Offset(0, 8)),
        ],
      ),
      child: const Icon(Icons.auto_awesome_rounded, size: 60, color: Colors.white),
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_log.dart';
import '../../core/theme.dart';
import '../../data/app_state.dart';
import '../../data/catalog.dart';
import '../makeme/grown_up_gate.dart';
import 'studio_providers.dart';

const _modelIcons = {
  'face': Icons.face_rounded,
  'face_3': Icons.face_3_rounded,
  'face_6': Icons.face_6_rounded,
  'face_4': Icons.face_4_rounded,
  'man': Icons.man_rounded,
  'woman': Icons.woman_rounded,
  'cruelty_free': Icons.cruelty_free_rounded,
};

/// The round "who am I dressing?" button next to Done.
class ModelButton extends ConsumerWidget {
  const ModelButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(activeModelProvider).value;
    return Semantics(
      button: true,
      label: 'Choose who to dress up${m == null ? '' : ', now ${m.name}'}',
      child: GestureDetector(
        key: const Key('model_button'),
        onTap: () => showModelPicker(context, ref),
        child: Container(
          width: Sizes.minTap,
          height: Sizes.minTap,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
            border: Border.all(color: Palette.amethyst, width: 3),
          ),
          child: Icon(_modelIcons[m?.icon] ?? Icons.face_rounded, color: Palette.amethyst, size: 32),
        ),
      ),
    );
  }
}

/// Model picker (0.3): every model in models.json; ones whose art is not made yet say "Soon".
Future<void> showModelPicker(BuildContext context, WidgetRef ref) async {
  final models = await ref.read(modelsProvider.future);
  if (!context.mounted) return;
  // read now: the studio (and its ref) may be rebuilt under the open sheet when the model changes
  final current = ref.read(avatarStyleProvider).body;
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true, // above the bottom tab bar (it hid the Make me button)
    useSafeArea: true,
    backgroundColor: Palette.cloudCream,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(16, 20, 16, 24 + MediaQuery.paddingOf(ctx).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Who shall we dress up?',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Palette.plumInk),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.center,
            children: [
              for (final m in models)
                _ModelCard(
                  model: m,
                  selected: m.id == current,
                  onTap: !m.ready
                      ? null
                      : () async {
                          await chooseModel(ref, m);
                          if (ctx.mounted) Navigator.of(ctx).pop();
                        },
                ),
            ],
          ),
          const SizedBox(height: 18),
          Semantics(
            button: true,
            label: 'Make me from a photo, for grown-ups',
            child: GestureDetector(
              key: const Key('makeme_open'),
              onTap: () async {
                final router = GoRouter.of(context); // the studio may reload (and unmount us) when Eva comes back
                if (!await showGrownUpGate(ctx) || !ctx.mounted) return;
                // "Make me" styles Eva (skin, hair colour, hairstyle): switch back to her first
                final eva = models.where((m) => m.id == kDefaultBody).firstOrNull;
                if (eva != null) await chooseModel(ref, eva);
                if (!ctx.mounted) return;
                Navigator.of(ctx).pop();
                router.push('/makeme');
              },
              child: Container(
                height: Sizes.minTap,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                decoration: BoxDecoration(color: Palette.amethyst, borderRadius: BorderRadius.circular(28)),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_a_photo_rounded, color: Colors.white),
                    SizedBox(width: 8),
                    Text(
                      'Make me from a photo (grown-ups)',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Switches to [m]: saves the choice and dresses the model in her or his starter clothes.
Future<void> chooseModel(WidgetRef ref, ModelSpec m) async {
  if (ref.read(avatarStyleProvider).body == m.id) return;
  AppLog.log('studio', 'model ${m.id}');
  // take the notifiers before awaiting: switching the body reloads the studio, which unmounts the widget that
  // owns [ref] (the model button), and a ref used after that throws, so the starter clothes were never put on
  final style = ref.read(avatarStyleProvider.notifier);
  final look = ref.read(lookProvider.notifier);
  final makeup = ref.read(makeupProvider.notifier);
  final stickers = ref.read(stickersProvider.notifier);
  final pack = await ref.read(packCatalogProvider.future);
  look.startModel(m, pack.forModel(m));
  makeup.clear();
  stickers.clear();
  await style.setBody(m.id);
}

class _ModelCard extends StatelessWidget {
  const _ModelCard({required this.model, required this.selected, required this.onTap});
  final ModelSpec model;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    selected: selected,
    label: onTap == null ? '${model.name}, coming soon' : model.name,
    child: GestureDetector(
      key: Key('model_${model.id}'),
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? 0.5 : 1,
        child: Container(
          width: 108,
          height: 128,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: selected ? Palette.rubyPink : const Color(0xFFE9E0F2), width: selected ? 4 : 2),
          ),
          child: Stack(
            children: [
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(_modelIcons[model.icon] ?? Icons.face_rounded, size: 56, color: Palette.amethyst),
                    const SizedBox(height: 6),
                    Text(
                      model.name,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Palette.plumInk),
                    ),
                  ],
                ),
              ),
              if (onTap == null)
                Positioned(
                  top: 6,
                  right: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: Palette.topazGold, borderRadius: BorderRadius.circular(10)),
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
  );
}

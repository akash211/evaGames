import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_log.dart';
import '../../core/theme.dart';
import '../../data/looks_store.dart';
import 'looks_providers.dart';

/// My Looks tab (0.3): every Photo Shoot picture, newest first. Tap one to see it big, save it to the phone's
/// gallery or throw it away (with a "Are you sure?" step, so a stray tap never loses a picture).
class MyLooksScreen extends ConsumerWidget {
  const MyLooksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final looks = ref.watch(looksListProvider);
    return switch (looks) {
      AsyncData(value: final files) when files.isEmpty => const _Empty(),
      AsyncData(value: final files) => LayoutBuilder(
        builder: (context, box) {
          final cols = (box.maxWidth / 170).floor().clamp(2, 6);
          return GridView.builder(
            key: const Key('looks_grid'),
            padding: const EdgeInsets.all(16),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: cols,
              mainAxisSpacing: 14,
              crossAxisSpacing: 14,
              childAspectRatio: 9 / 16,
            ),
            itemCount: files.length,
            itemBuilder: (context, i) => Semantics(
              button: true,
              label: 'Photo ${i + 1}',
              child: GestureDetector(
                key: Key('look_$i'),
                onTap: () => _open(context, ref, files[i]),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: Palette.amethyst.withValues(alpha: 0.2),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    // decode at tile size: a 1080 x 1920 picture per tile would waste memory
                    child: Image.file(files[i], fit: BoxFit.cover, cacheWidth: 360),
                  ),
                ),
              ),
            ),
          );
        },
      ),
      AsyncError() => const _Empty(),
      _ => const Center(child: CircularProgressIndicator(color: Palette.rubyPink)),
    };
  }

  Future<void> _open(BuildContext context, WidgetRef ref, File f) async {
    await showDialog<void>(
      context: context,
      barrierColor: Palette.plumInk.withValues(alpha: 0.85),
      builder: (ctx) => _Viewer(
        file: f,
        onDelete: () async {
          await ref.read(looksStoreProvider).remove(f);
          AppLog.log('looks', 'deleted a photo');
          ref.invalidate(looksListProvider);
        },
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.photo_camera_rounded, size: 96, color: Palette.rubyPink),
          const SizedBox(height: 16),
          const Text(
            'No photos yet!',
            style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Palette.plumInk),
          ),
          const SizedBox(height: 8),
          const Text(
            'Dress up in the Studio, then tap Done for a Photo Shoot.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Palette.plumInk),
          ),
          const SizedBox(height: 20),
          Semantics(
            button: true,
            label: 'Go to the Studio',
            child: GestureDetector(
              key: const Key('looks_to_studio'),
              onTap: () => context.go('/studio'),
              child: Container(
                height: 60,
                padding: const EdgeInsets.symmetric(horizontal: 28),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: Palette.rubyPink, borderRadius: BorderRadius.circular(30)),
                child: const Text(
                  'Go to the Studio',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _Viewer extends StatefulWidget {
  const _Viewer({required this.file, required this.onDelete});
  final File file;
  final Future<void> Function() onDelete;

  @override
  State<_Viewer> createState() => _ViewerState();
}

class _ViewerState extends State<_Viewer> {
  bool _confirm = false;
  bool? _saved;

  Future<void> _save() async {
    final bytes = await widget.file.readAsBytes();
    final name = 'EvaGames_${widget.file.uri.pathSegments.last.replaceAll('.png', '')}';
    final ok = await const GallerySaver().save(bytes, name);
    if (mounted) setState(() => _saved = ok);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Image.file(widget.file, key: const Key('look_big')),
            ),
          ),
          const SizedBox(height: 14),
          if (_confirm)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _Pill(
                  key: const Key('look_delete_yes'),
                  icon: Icons.delete_rounded,
                  label: 'Yes, throw away',
                  color: Palette.deepRuby,
                  onTap: () async {
                    await widget.onDelete();
                    if (context.mounted) Navigator.of(context).pop();
                  },
                ),
                const SizedBox(width: 12),
                _Pill(
                  key: const Key('look_delete_no'),
                  icon: Icons.favorite_rounded,
                  label: 'Keep it',
                  color: Palette.emerald,
                  onTap: () => setState(() => _confirm = false),
                ),
              ],
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _Pill(
                  key: const Key('look_close'),
                  icon: Icons.close_rounded,
                  label: 'Close',
                  color: Palette.sapphire,
                  onTap: () => Navigator.of(context).pop(),
                ),
                const SizedBox(width: 10),
                _Pill(
                  key: const Key('look_save'),
                  icon: _saved == true ? Icons.check_circle_rounded : Icons.download_rounded,
                  label: _saved == true ? 'Saved!' : (_saved == false ? 'Could not save' : 'Save'),
                  color: Palette.emerald,
                  onTap: _saved == true ? null : _save,
                ),
                const SizedBox(width: 10),
                _Pill(
                  key: const Key('look_delete'),
                  icon: Icons.delete_outline_rounded,
                  label: 'Delete',
                  color: Palette.rubyPink,
                  onTap: () => setState(() => _confirm = true),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({super.key, required this.icon, required this.label, required this.color, required this.onTap});
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        height: Sizes.minTap,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(28)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 26),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Colors.white),
            ),
          ],
        ),
      ),
    ),
  );
}

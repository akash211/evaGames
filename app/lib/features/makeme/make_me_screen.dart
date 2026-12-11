import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart' show MethodChannel, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_log.dart';
import '../../core/theme.dart';
import '../../data/app_state.dart';
import '../../data/catalog.dart';
import '../../data/local_store.dart' show AvatarStyle;
import '../../engine/avatar/avatar_painter.dart';
import '../../engine/avatar/layer_stack.dart';
import '../../engine/avatar/slot.dart';
import '../../engine/avatar/slot_rules.dart';
import '../../engine/makeme/avatar_match.dart';
import '../studio/studio_providers.dart';
import '../studio/studio_screen.dart' show fullViewRect;
import '../studio/view_images.dart';

const _channel = MethodChannel('evagames/makeme');

/// "Make me" (ARCHITECTURE 9): a grown-up picks a photo with the system photo picker; the phone measures skin
/// colour, hair colour and hair length (MediaPipe, offline, the photo only in memory), and the doll gets the
/// nearest skin tone, hair colour and a hairstyle of about that length. "Inspired by you", not a likeness.
/// Everything can be changed before saving. Reached only through the grown-up gate.
class MakeMeScreen extends ConsumerStatefulWidget {
  const MakeMeScreen({super.key});

  @override
  ConsumerState<MakeMeScreen> createState() => _MakeMeScreenState();
}

enum _Stage { intro, working, result, problem }

class _MakeMeScreenState extends ConsumerState<MakeMeScreen> with SingleTickerProviderStateMixin {
  final _clock = ValueNotifier<double>(0);
  final _views = ViewImageCache(rootBundle);
  late final Ticker _ticker;
  _Stage _stage = _Stage.intro;
  String _problem = '';
  AvatarStyle? _style;
  String? _hair;
  Map<String, ui.Image> _base = const {};

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((e) => _clock.value = e.inMicroseconds / 1e6)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clock.dispose();
    _views.clear();
    super.dispose();
  }

  Future<void> _pick() async {
    setState(() => _stage = _Stage.working);
    Map<Object?, Object?>? r;
    try {
      r = await _channel.invokeMapMethod<Object?, Object?>('pickAndAnalyse');
    } catch (e) {
      r = {'error': 'failed', 'reason': '$e'};
    }
    if (!mounted) return;
    final error = r?['error'] as String?;
    AppLog.log('makeme', error == null ? 'analysed a photo' : 'no result ($error${r?['reason'] != null ? ': ${r!['reason']}' : ''})'); // never the colours
    if (error == 'cancelled') return setState(() => _stage = _Stage.intro);
    if (error != null || r == null) {
      return setState(() {
        _stage = _Stage.problem;
        _problem = switch (error) {
          'no_face' => "I couldn't find a face. Try a photo where the face is big, bright and looking at the camera!",
          'many_faces' => 'I can see more than one face. Try a photo with just one person!',
          _ => "That photo didn't work. Let's try another one!",
        };
      });
    }
    final c = await ref.read(catalogProvider.future);
    final rc = c.recolor;
    if (rc == null) {
      // never leave the child on the spinner
      AppLog.log('makeme', 'no recolour palette for the active model');
      return setState(() {
        _stage = _Stage.problem;
        _problem = "That photo didn't work. Let's try another one!";
      });
    }
    final traits = PhotoTraits.fromMap(r);
    final m = matchTraits(traits, rc);
    await _show(
      c,
      ref.read(avatarStyleProvider).copyWith(skin: m.skin, hairColor: m.hairColor),
      hairstyleFor(c, traits.hairLength),
    );
  }

  Future<void> _show(Catalog c, AvatarStyle style, String? hair) async {
    final assets = await ref.read(studioAssetsProvider.future);
    final recolorer = await ref.read(recolorerProvider.future);
    final base = await styledBaseImages(c, assets, style, recolorer);
    await _views.ensure(c, _look(hair), 'f', style, assets.layers, recolorer);
    if (!mounted) return;
    setState(() {
      _stage = _Stage.result;
      _style = style;
      _hair = hair;
      _base = base;
    });
  }

  Look _look(String? hair) => Look({Slot.hair: hair ?? ref.read(lookProvider).equipped[Slot.hair] ?? defaultHairId});

  Future<void> _save() async {
    final s = _style;
    if (s == null) return;
    await ref.read(avatarStyleProvider.notifier).setSkin(s.skin);
    await ref.read(avatarStyleProvider.notifier).setHairColor(s.hairColor);
    final c = ref.read(catalogProvider).value;
    final hair = _hair == null ? null : c?.byId(_hair!);
    if (hair != null && !ref.read(lookProvider).isWearing(hair.id)) {
      ref.read(lookProvider.notifier).tap(hair.id, hair.slot);
    }
    AppLog.log('makeme', 'saved');
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(catalogProvider).value;
    return Scaffold(
      backgroundColor: Palette.cloudCream,
      appBar: AppBar(
        backgroundColor: Palette.cloudCream,
        title: const Text(
          'Make me!',
          style: TextStyle(fontWeight: FontWeight.w900, color: Palette.plumInk),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: switch (_stage) {
            _Stage.intro => _message(
              Icons.add_a_photo_rounded,
              'Make a doll inspired by you!',
              'Pick a photo with one face, big and bright. It stays on this phone and is not saved: '
                  'only the skin tone, hair colour and hair length are used.',
              'Choose a photo',
              _pick,
            ),
            _Stage.working => const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: Palette.rubyPink),
                  SizedBox(height: 16),
                  Text(
                    'Looking closely…',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Palette.plumInk),
                  ),
                ],
              ),
            ),
            _Stage.problem => _message(
              Icons.sentiment_satisfied_rounded,
              'Oops!',
              _problem,
              'Try another photo',
              _pick,
            ),
            _Stage.result => c == null ? const SizedBox.shrink() : _result(c),
          },
        ),
      ),
    );
  }

  Widget _message(IconData icon, String title, String text, String button, VoidCallback onTap) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 96, color: Palette.rubyPink),
        const SizedBox(height: 12),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Palette.plumInk),
        ),
        const SizedBox(height: 8),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 17, color: Palette.plumInk),
        ),
        const SizedBox(height: 20),
        _Pill(key: const Key('makeme_pick'), label: button, color: Palette.rubyPink, onTap: onTap),
      ],
    ),
  );

  Widget _result(Catalog c) {
    final rc = c.recolor!;
    final s = _style!;
    return Column(
      children: [
        const Text(
          'Is this you?',
          style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Palette.plumInk),
        ),
        Expanded(
          child: CustomPaint(
            key: const Key('makeme_preview'),
            size: Size.infinite,
            painter: AvatarPainter(
              layers: buildLayers(c, _look(_hair)),
              images: {..._base, ..._views.images},
              clock: _clock,
              face: c.face,
              view: fullViewRect(c),
            ),
          ),
        ),
        _swatches(rc.skin, s.skin, (id) => _show(c, s.copyWith(skin: id), _hair)),
        const SizedBox(height: 8),
        _swatches(rc.hair, s.hairColor, (id) => _show(c, s.copyWith(hairColor: id), _hair)),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _Pill(label: 'Try again', color: Palette.sapphire, onTap: _pick),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _Pill(key: const Key('makeme_save'), label: 'Yes, save!', color: Palette.emerald, onTap: _save),
            ),
          ],
        ),
      ],
    );
  }

  Widget _swatches(List<PaletteSpec> ps, String selected, void Function(String) onTap) => SizedBox(
    height: 52,
    child: ListView(
      scrollDirection: Axis.horizontal,
      children: [
        for (final p in ps)
          GestureDetector(
            onTap: () => onTap(p.id),
            child: Container(
              width: 48,
              height: 48,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: p.swatch[p.swatch.length ~/ 2],
                border: Border.all(
                  color: p.id == selected ? Palette.rubyPink : Colors.white,
                  width: p.id == selected ? 4 : 2,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _Pill extends StatelessWidget {
  const _Pill({super.key, required this.label, required this.color, required this.onTap});
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        height: 60,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(30)),
        child: Text(
          label,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Colors.white),
        ),
      ),
    ),
  );
}

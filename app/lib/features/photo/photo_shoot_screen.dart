import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_log.dart';
import '../../core/theme.dart';
import '../../data/app_state.dart';
import '../../data/catalog.dart';
import '../../data/looks_store.dart';
import '../../engine/avatar/avatar_painter.dart';
import '../../engine/avatar/layer_stack.dart';
import '../../engine/fx/sparkle_burst.dart';
import '../../engine/idle/face_animator.dart';
import '../../engine/makeup/makeup_painter.dart';
import '../../engine/photo/backdrops.dart';
import '../../engine/stickers/stickers.dart';
import '../looks/looks_providers.dart';
import '../studio/studio_providers.dart';
import '../studio/studio_screen.dart' show fullViewRect;

/// Size of a saved picture (portrait, phone-wallpaper shaped).
const photoSize = Size(1080, 1920);

/// What the stage shows: the scene, the frame and whether the camera is close up.
@immutable
class PhotoSpec {
  const PhotoSpec({this.backdrop = 'studio', this.frame = 'none', this.closeUp = false});
  final String backdrop;
  final String frame;
  final bool closeUp;

  PhotoSpec copyWith({String? backdrop, String? frame, bool? closeUp}) =>
      PhotoSpec(backdrop: backdrop ?? this.backdrop, frame: frame ?? this.frame, closeUp: closeUp ?? this.closeUp);
}

/// Paints the whole picture: scene, floor shadow, the doll (any [doll] painter, fitted into her box) and frame.
/// Used for the live stage and, at [photoSize], for the clean capture, so both match.
void paintPhoto(Canvas canvas, Size size, PhotoSpec spec, CustomPainter doll, {double t = 0}) {
  final area = photoArea(size, spec.frame);
  canvas.save();
  canvas.clipRect(area);
  canvas.translate(area.left, area.top);
  paintBackdrop(canvas, area.size, spec.backdrop, t: t);
  final box = dollBox(area.size, closeUp: spec.closeUp);
  if (!spec.closeUp) paintFloorShadow(canvas, box);
  canvas.save();
  canvas.translate(box.left, box.top);
  doll.paint(canvas, box.size);
  canvas.restore();
  canvas.restore();
  paintFrame(canvas, size, spec.frame);
}

/// Renders [spec] off screen at [size] (no buttons, no sparkles, eyes open): PNG bytes.
Future<Uint8List> capturePhoto(PhotoSpec spec, CustomPainter doll, {Size size = photoSize, double t = 0}) async {
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec, Offset.zero & size);
  paintPhoto(canvas, size, spec, doll, t: t);
  final img = await rec.endRecording().toImage(size.width.round(), size.height.round());
  try {
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    img.dispose();
  }
}

/// Photo Shoot (0.3): the finished look on a painted stage. Pick a scene and a frame, tap the big shutter:
/// flash + sparkles, the picture is kept in My Looks, and "Save to phone" copies it to the gallery.
class PhotoShootScreen extends ConsumerStatefulWidget {
  const PhotoShootScreen({super.key, this.itemImages = const {}});

  /// Worn items' decoded layers, handed over by the studio (it decodes them lazily for the current look).
  final Map<String, ui.Image> itemImages;

  @override
  ConsumerState<PhotoShootScreen> createState() => _PhotoShootScreenState();
}

class _PhotoShootScreenState extends ConsumerState<PhotoShootScreen> with SingleTickerProviderStateMixin {
  final _clock = ValueNotifier<double>(0);
  final _fx = SparkleBurst();
  final _face = FaceAnimator(startAt: 1.0);
  late final Ticker _ticker;
  PhotoSpec _spec = const PhotoSpec();
  bool _framesTab = false;
  bool _busy = false;
  double _flashAt = -10;
  bool _greeted = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((e) => _clock.value = e.inMicroseconds / 1e6)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clock.dispose();
    super.dispose();
  }

  String get _name => ref.read(profileProvider)?.name ?? 'Superstar';

  void _say(String event) {
    final line = ref.read(phraseBankProvider).value?.pickLine(event, _name);
    if (line == null || !ref.read(settingsProvider).soundOn) return;
    ref.read(speakerProvider).value?.say(line, _name);
  }

  /// The doll painter: live (blinks, sparkles) or for the capture (resting face, no FX).
  AvatarPainter _doll(Catalog c, Map<String, ui.Image> imgs, {required bool live, ValueNotifier<double>? clock}) {
    final full = fullViewRect(c);
    final geo = ref.read(makeupAssetsProvider).value?.geometry;
    final close = geo == null
        ? Rect.fromLTWH(full.left, full.top, full.width, full.height * 0.42)
        : Rect.fromCenter(
            center: geo.faceBox.center.translate(0, geo.faceBox.height * 0.75),
            width: geo.faceBox.width * 2.6,
            height: geo.faceBox.width * 2.6 * 16 / 9 * 0.88,
          );
    final look = ref.read(lookProvider);
    final a = ref.read(studioAssetsProvider).value;
    return AvatarPainter(
      layers: buildLayers(c, look, overlays: kFrontOverlays),
      images: imgs,
      clock: clock ?? _clock,
      fx: live ? _fx : null,
      sparkle: a?.sparkle,
      face: c.face,
      faceAnimator: live ? _face : null,
      view: _spec.closeUp ? close : full,
      overlayPainter: _paintOverlay,
    );
  }

  void _paintOverlay(Canvas canvas, String overlay, FaceFrame frame, double t) {
    if (overlay == 'stickers') {
      final set = ref.read(stickersProvider);
      if (set.items.isEmpty) return;
      final defs = {for (final d in ref.read(stickerDefsProvider).value ?? const <StickerDef>[]) d.id: d};
      paintStickers(canvas, set, defs, ref.read(stickerImagesProvider).value ?? const {});
      return;
    }
    if (overlay != 'makeup') return;
    final m = ref.read(makeupAssetsProvider).value;
    final state = ref.read(makeupProvider);
    if (m == null || state.isEmpty) return;
    final eyeAlpha = switch (frame.eyes) {
      EyeState.open => 1.0,
      EyeState.half => 1 - AvatarPainter.halfBlinkOpacity,
      _ => 0.0,
    };
    paintMakeup(canvas, m.geometry, state, m.masks, t: t, eyeAlpha: eyeAlpha);
  }

  Future<void> _shoot(Catalog c, Map<String, ui.Image> imgs) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _flashAt = _clock.value;
    });
    _fx.burst(const Rect.fromLTWH(150, 250, 724, 1500), _clock.value, count: 70);
    _face.react(Reaction.smile, _clock.value);
    AppLog.log('photo', 'shoot ${_spec.backdrop}/${_spec.frame}${_spec.closeUp ? ' close-up' : ''}');
    try {
      final still = ValueNotifier<double>(_clock.value);
      final png = await capturePhoto(_spec, _doll(c, imgs, live: false, clock: still), t: _clock.value);
      still.dispose();
      final file = await ref.read(looksStoreProvider).add(png);
      ref.invalidate(looksListProvider);
      _say('photo');
      if (!mounted) return;
      await _showResult(png, file.uri.pathSegments.last);
    } catch (e) {
      AppLog.log('error', 'photo: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showResult(Uint8List png, String name) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Palette.cloudCream,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
      builder: (ctx) => _ResultSheet(png: png, name: name, onSaved: () => _say('photo_saved')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider).value;
    final base = ref.watch(avatarImagesProvider).value;
    ref.watch(makeupAssetsProvider);
    ref.watch(stickerImagesProvider);
    if (!_greeted && ref.watch(phraseBankProvider).hasValue && ref.watch(speakerProvider).hasValue) {
      _greeted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _say('photo_open'));
    }
    final ready = catalog != null && base != null;
    final imgs = ready ? {...base, ...widget.itemImages} : const <String, ui.Image>{};
    return Scaffold(
      backgroundColor: Palette.plumInk,
      body: SafeArea(
        child: Column(
          children: [
            _topBar(),
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: photoSize.width / photoSize.height,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: !ready
                        ? const ColoredBox(color: Palette.blushMist)
                        : Stack(
                            fit: StackFit.expand,
                            children: [
                              RepaintBoundary(
                                child: CustomPaint(
                                  key: const Key('photo_stage'),
                                  painter: _StagePainter(_spec, _doll(catalog, imgs, live: true), _clock),
                                ),
                              ),
                              IgnorePointer(
                                child: _Flash(clock: _clock, at: _flashAt),
                              ),
                            ],
                          ),
                  ),
                ),
              ),
            ),
            _picker(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: _Shutter(busy: _busy || !ready, onTap: ready ? () => _shoot(catalog, imgs) : null),
            ),
          ],
        ),
      ),
    );
  }

  Widget _topBar() => Padding(
    padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
    child: Row(
      children: [
        _RoundButton(
          key: const Key('photo_back'),
          icon: Icons.arrow_back_rounded,
          label: 'Back to the studio',
          onTap: () => context.pop(),
        ),
        const Expanded(
          child: Text(
            'Photo Shoot',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Colors.white),
          ),
        ),
        _RoundButton(
          key: const Key('photo_zoom'),
          icon: _spec.closeUp ? Icons.zoom_out_map_rounded : Icons.face_retouching_natural_rounded,
          label: _spec.closeUp ? 'Whole outfit' : 'Close up',
          selected: _spec.closeUp,
          onTap: () => setState(() => _spec = _spec.copyWith(closeUp: !_spec.closeUp)),
        ),
      ],
    ),
  );

  Widget _picker() {
    final list = _framesTab ? photoFrames : backdrops;
    final selected = _framesTab ? _spec.frame : _spec.backdrop;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _TabChip(
                key: const Key('photo_tab_scenes'),
                label: 'Scenes',
                selected: !_framesTab,
                onTap: () => setState(() => _framesTab = false),
              ),
              const SizedBox(width: 12),
              _TabChip(
                key: const Key('photo_tab_frames'),
                label: 'Frames',
                selected: _framesTab,
                onTap: () => setState(() => _framesTab = true),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 96,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, i) {
              final b = list[i];
              return Semantics(
                button: true,
                selected: b.id == selected,
                label: b.label,
                child: GestureDetector(
                  key: Key('photo_${_framesTab ? 'frame' : 'scene'}_${b.id}'),
                  onTap: () =>
                      setState(() => _spec = _framesTab ? _spec.copyWith(frame: b.id) : _spec.copyWith(backdrop: b.id)),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 64,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: b.id == selected ? Palette.topazGold : Colors.white24,
                        width: b.id == selected ? 4 : 2,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: CustomPaint(painter: _ChipPainter(b.id, frame: _framesTab)),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _StagePainter extends CustomPainter {
  _StagePainter(this.spec, this.doll, this.clock) : super(repaint: clock);
  final PhotoSpec spec;
  final CustomPainter doll;
  final ValueNotifier<double> clock;

  @override
  void paint(Canvas canvas, Size size) => paintPhoto(canvas, size, spec, doll, t: clock.value);

  @override
  bool shouldRepaint(_StagePainter old) => true;
}

/// A tiny preview of a scene, or of a frame over the pink studio.
class _ChipPainter extends CustomPainter {
  _ChipPainter(this.id, {required this.frame});
  final String id;
  final bool frame;

  @override
  void paint(Canvas canvas, Size size) {
    // paint at a phone-like size and scale down, so the details keep their proportions
    const ref = Size(216, 384);
    final s = size.width / ref.width;
    canvas.save();
    canvas.scale(s);
    final dy = (size.height / s - ref.height) / 2;
    canvas.translate(0, dy);
    paintBackdrop(canvas, ref, frame ? 'studio' : id);
    if (frame) paintFrame(canvas, ref, id);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ChipPainter old) => old.id != id || old.frame != frame;
}

/// The white camera flash after the shutter.
class _Flash extends StatelessWidget {
  const _Flash({required this.clock, required this.at});
  final ValueNotifier<double> clock;
  final double at;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
    valueListenable: clock,
    builder: (context, t, _) {
      final a = (1 - (t - at) / 0.35).clamp(0.0, 1.0);
      return a <= 0 ? const SizedBox.shrink() : ColoredBox(color: Colors.white.withValues(alpha: a * 0.9));
    },
  );
}

class _Shutter extends StatelessWidget {
  const _Shutter({required this.busy, required this.onTap});
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Take the photo',
    child: GestureDetector(
      key: const Key('photo_shutter'),
      onTap: busy ? null : onTap,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 150),
        opacity: busy ? 0.5 : 1,
        child: Container(
          width: 88,
          height: 88,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
            border: Border.all(color: Palette.topazGold, width: 6),
            boxShadow: [BoxShadow(color: Palette.rubyPink.withValues(alpha: 0.5), blurRadius: 18)],
          ),
          child: const Icon(Icons.photo_camera_rounded, size: 44, color: Palette.rubyPink),
        ),
      ),
    ),
  );
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({super.key, required this.icon, required this.label, required this.onTap, this.selected = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: Sizes.minTap,
        height: Sizes.minTap,
        decoration: BoxDecoration(shape: BoxShape.circle, color: selected ? Palette.topazGold : Colors.white),
        child: Icon(icon, size: 32, color: Palette.plumInk),
      ),
    ),
  );
}

class _TabChip extends StatelessWidget {
  const _TabChip({super.key, required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? Palette.rubyPink : Colors.white12,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Text(
          label,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Colors.white),
        ),
      ),
    ),
  );
}

/// After the shutter: the picture, "Save to phone" and "Take another".
class _ResultSheet extends StatefulWidget {
  const _ResultSheet({required this.png, required this.name, required this.onSaved});
  final Uint8List png;
  final String name;
  final VoidCallback onSaved;

  @override
  State<_ResultSheet> createState() => _ResultSheetState();
}

class _ResultSheetState extends State<_ResultSheet> {
  bool? _saved;

  Future<void> _save() async {
    final ok = await const GallerySaver().save(widget.png, 'EvaGames_${widget.name.replaceAll('.png', '')}');
    AppLog.log('photo', ok ? 'saved to gallery' : 'gallery save failed');
    if (ok) widget.onSaved();
    if (mounted) setState(() => _saved = ok);
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Your photo is in My Looks!',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Palette.plumInk),
          ),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: h * 0.5),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.memory(widget.png, key: const Key('photo_result')),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _SheetButton(
                  key: const Key('photo_save'),
                  icon: _saved == true ? Icons.check_circle_rounded : Icons.download_rounded,
                  label: switch (_saved) {
                    true => 'Saved!',
                    false => 'Could not save',
                    null => 'Save to phone',
                  },
                  color: Palette.emerald,
                  onTap: _saved == true ? null : _save,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SheetButton(
                  key: const Key('photo_again'),
                  icon: Icons.photo_camera_rounded,
                  label: 'Take another',
                  color: Palette.rubyPink,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SheetButton extends StatelessWidget {
  const _SheetButton({super.key, required this.icon, required this.label, required this.color, required this.onTap});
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
        height: 64,
        decoration: BoxDecoration(
          color: onTap == null ? color.withValues(alpha: 0.6) : color,
          borderRadius: BorderRadius.circular(32),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white, size: 28),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

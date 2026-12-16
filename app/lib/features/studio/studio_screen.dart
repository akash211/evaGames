import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_log.dart';
import '../../core/theme.dart';
import '../../data/app_state.dart';
import '../../data/catalog.dart';
import '../../engine/avatar/avatar_painter.dart';
import '../../engine/avatar/layer_stack.dart';
import '../../engine/avatar/slot.dart';
import '../../engine/avatar/slot_rules.dart';
import '../../engine/fx/sparkle_burst.dart';
import '../../engine/idle/face_animator.dart';
import '../../engine/makeup/makeup_painter.dart';
import '../../engine/makeup/makeup_state.dart';
import '../../engine/stickers/stickers.dart';
import '../../engine/voice/phrase_bank.dart';
import '../../engine/voice/voice_pacer.dart';
import 'categories.dart';
import 'category_rail.dart';
import 'item_carousel.dart';
import 'makeup_panel.dart';
import 'model_picker.dart';
import 'sticker_panel.dart';
import 'rotate_controls.dart';
import 'speech_bubble.dart';
import 'studio_providers.dart';
import 'view_images.dart';

/// Fashion Studio tab: the living avatar (swipe or tap the arrows to turn her around), a speech bubble,
/// and the panel: a painted category rail plus the chosen category's items or colours.
class StudioScreen extends ConsumerStatefulWidget {
  const StudioScreen({super.key, this.onDone, this.doneLabel = 'Done!', this.greet = true, this.companion});

  /// The Done button: null opens the Photo Shoot; the Challenge uses it as "Ready!".
  final VoidCallback? onDone;
  final String doneLabel;

  /// Say the greeting line on open (the Challenge has its own intro).
  final bool greet;

  /// Drawn beside the doll at the same size (the Challenge's rival dressing up).
  final Widget? companion;

  @override
  ConsumerState<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends ConsumerState<StudioScreen> with SingleTickerProviderStateMixin {
  final _clock = ValueNotifier<double>(0);
  final _fx = SparkleBurst();
  final _face = FaceAnimator(startAt: 1.0);
  final _pacer = VoicePacer();
  final _bubble = ValueNotifier<String?>(null);
  final _views = ViewImageCache(rootBundle);
  Timer? _bubbleTimer;
  Timer? _prefetchTimer;
  late final Ticker _ticker;
  bool _greeted = false;
  String _category = studioCategories.first.id;

  /// The view on screen, and the one the child asked for (it differs while that view is still decoding).
  String _view = 'f';
  String _target = 'f';
  SpinBlend? _spin;
  double _drag = 0;
  int _prefetchGen = 0;
  bool _primed = false; // a prefetch has run with everything loaded (an early one may find the assets not ready)

  /// Makeup section: the chosen subsection, the running brush sweep, and the face close-up zoom (0 full body,
  /// 1 face) animated towards [_zoomTo].
  MakeupKind _makeupKind = MakeupKind.lipstick;
  MakeupSweep? _sweep;
  double _zoomFrom = 0, _zoomTo = 0, _zoomStart = 0;
  static const zoomSeconds = 0.45;

  /// Stickers: the one last touched, when each was placed (pop-in), and the one being dragged or pinched.
  int? _selectedSticker;
  final Map<int, double> _placedAt = {};
  int? _dragSticker;
  double _pinchStartScale = 1;
  Offset _grabOffset = Offset.zero;

  /// Footwear peek under a long skirt.
  HemLift? _hem;

  /// Avatar box size and the visible template rect, for screen <-> template mapping.
  Size _avatarSize = Size.zero;
  Rect Function(double t)? _viewAtFn;

  /// Swipe distance (dp) per 45-degree step.
  static const stepDistance = 56.0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) => _clock.value = elapsed.inMicroseconds / 1e6)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clock.dispose();
    _bubble.dispose();
    _bubbleTimer?.cancel();
    _prefetchTimer?.cancel();
    _views.clear();
    super.dispose();
  }

  String get _name => ref.read(profileProvider)?.name ?? 'Superstar';

  /// Shows [line] in the bubble and, with sound on, says it with the offline voice.
  void _say(PhraseLine line) {
    _bubbleTimer?.cancel();
    _bubble.value = line.text;
    _bubbleTimer = Timer(const Duration(milliseconds: 2500), () => _bubble.value = null);
    if (ref.read(settingsProvider).soundOn) {
      ref.read(speakerProvider).value?.say(line, _name);
    }
  }

  void _greet() {
    if (_greeted || !mounted) return;
    if (!widget.greet) {
      _greeted = true;
      return;
    }
    final bank = ref.read(phraseBankProvider).value;
    if (bank == null || !ref.read(speakerProvider).hasValue) return; // try again on the next build
    _greeted = true;
    final line = bank.pickLine('greeting', _name);
    if (line == null) return;
    _pacer.lineSpoken(_clock.value);
    _say(line);
  }

  // ---- turnaround ---------------------------------------------------------------------------------------

  /// Turns to the next view that has art, in [dir] (+1: she turns towards the viewer's right).
  void _step(int dir) {
    final c = ref.read(catalogProvider).value;
    if (c == null) return;
    final have = availableViews(c, ref.read(lookProvider));
    final i = kViews.indexOf(_target);
    for (var d = 1; d < 8; d++) {
      final v = kViews[(i + dir * d) % 8];
      if (have.contains(v)) {
        AppLog.log('studio', 'rotate ${dir > 0 ? 'right' : 'left'} to $v');
        _goTo(v, dir);
        return;
      }
    }
  }

  /// Spins to [view] once its images are ready.
  Future<void> _goTo(String view, int dir) async {
    final c = ref.read(catalogProvider).value;
    final assets = ref.read(studioAssetsProvider).value;
    final recolorer = ref.read(recolorerProvider).value;
    if (c == null || assets == null || recolorer == null) return;
    final look = ref.read(lookProvider);
    _target = view;
    if (!_views.has(c, look, view)) {
      await _views.ensure(c, look, view, ref.read(avatarStyleProvider), assets.layers, recolorer);
      if (!mounted || _target != view) return;
    }
    if (view == _view) return;
    setState(() {
      _spin = SpinBlend(
        from: buildLayers(c, look, view: _view),
        start: _clock.value,
        dir: dir,
      );
      _view = view;
    });
  }

  /// Back to the front view, where dressing always happens. Instant: the front is always decoded.
  void _toFront() {
    if (_target == 'f' && _view == 'f') return;
    final i = kViews.indexOf(_view);
    _goTo('f', i <= 4 ? -1 : 1);
  }

  /// Decodes the worn items' front layers now (the doll redraws as soon as they are ready), then the other
  /// views of the look in the background, so turning is instant.
  void _schedulePrefetch() {
    _prefetchTimer?.cancel();
    final gen = ++_prefetchGen;
    () async {
      final c = ref.read(catalogProvider).value;
      final assets = ref.read(studioAssetsProvider).value;
      final recolorer = ref.read(recolorerProvider).value;
      if (!mounted || c == null || assets == null || recolorer == null) return;
      _primed = true;
      final look = ref.read(lookProvider);
      try {
        await _views.ensure(c, look, 'f', ref.read(avatarStyleProvider), assets.layers, recolorer);
      } catch (e) {
        AppLog.log('asset', 'front layers failed to load: $e');
      }
      if (mounted && gen == _prefetchGen) setState(() {});
    }();
    _prefetchTimer = Timer(const Duration(milliseconds: 900), () async {
      final c = ref.read(catalogProvider).value;
      final assets = ref.read(studioAssetsProvider).value;
      final recolorer = ref.read(recolorerProvider).value;
      if (!mounted || c == null || assets == null || recolorer == null) return;
      final look = ref.read(lookProvider);
      if (_view == 'f') _views.keepOnly(c, look);
      for (final v in availableViews(c, look)) {
        if (!mounted || gen != _prefetchGen) return;
        await _views.ensure(c, look, v, ref.read(avatarStyleProvider), assets.layers, recolorer);
      }
    });
  }

  /// The look is not kept between app starts: a new model (not Eva) would come back in its innerwear, so it
  /// puts its starter clothes back on.
  bool _dressChecked = false;

  void _dressIfBare(Catalog c) {
    final m = ref.read(activeModelProvider).value;
    if (m == null || m.id == kDefaultBody || widget.onDone != null) return;
    final look = ref.read(lookProvider);
    if (look.equipped.values.any((id) => c.byId(id) != null)) return;
    ref.read(lookProvider.notifier).startModel(m, c);
  }

  void _onDrag(DragUpdateDetails d) {
    _drag += d.delta.dx;
    while (_drag.abs() >= stepDistance) {
      final dir = _drag.sign.toInt();
      _drag -= dir * stepDistance;
      _step(dir);
    }
  }

  // ---- dressing -----------------------------------------------------------------------------------------

  void _onTap(ItemSpec item) {
    _toFront();
    final result = ref.read(lookProvider.notifier).tap(item.id, item.slot);
    AppLog.log('studio', '${result.name} ${item.id}');
    if (result == TapResult.unequipped) _schedulePrefetch();
    if (result != TapResult.equipped) return;
    _schedulePrefetch();
    final now = _clock.value;
    if (item.slot == Slot.shoes) _peekShoes(item, now);
    _fx.burst(item.slot == Slot.shoes ? _feet(item) : item.bounds, now);
    _face.onEquip(now);
    final busy = ref.read(speakerProvider).value?.speaking ?? false;
    if (_pacer.onEquip(now, busy: busy)) {
      final line = ref.read(phraseBankProvider).value?.pickLine('equip', _name);
      if (line != null) _say(line);
    }
  }

  /// Shoes' visible area: their parts may carry faint specks far above the feet, so use the bottom band.
  static Rect _feet(ItemSpec shoes) {
    final b = shoes.bounds;
    return Rect.fromLTRB(b.left, math.max(b.top, b.bottom - 220), b.right, b.bottom);
  }

  /// When new footwear goes on under a long dress or skirt, lift the hem for a moment so the shoes peek out.
  void _peekShoes(ItemSpec shoes, double now) {
    final c = ref.read(catalogProvider).value;
    if (c == null) return;
    final look = ref.read(lookProvider);
    for (final slot in const [Slot.dress, Slot.bottom]) {
      final id = look.equipped[slot];
      final skirt = id == null ? null : c.byId(id);
      if (skirt == null || skirt.bounds.bottom < kLongHemY) continue;
      final b = skirt.bounds;
      setState(() => _hem = HemLift(skirt.id, now, b.height * 0.08));
      AppLog.log('studio', 'hem peek ${skirt.id}');
      return;
    }
  }

  void _onCategory(StudioCategory cat) {
    if (!cat.isLive(ref.read(catalogProvider).value)) {
      _bubbleTimer?.cancel();
      _bubble.value = '${cat.label}: coming soon!';
      _bubbleTimer = Timer(const Duration(milliseconds: 2200), () => _bubble.value = null);
      return;
    }
    final makeup = cat.kind == CategoryKind.makeup;
    if (makeup) _toFront();
    setState(() {
      _category = cat.id;
      _zoomTowards(makeup ? 1 : 0);
    });
  }

  double _zoomAt(double t) {
    final p = Curves.easeInOutCubic.transform(((t - _zoomStart) / zoomSeconds).clamp(0.0, 1.0));
    return _zoomFrom + (_zoomTo - _zoomFrom) * p;
  }

  void _zoomTowards(double z) {
    if (z == _zoomTo) return;
    _zoomFrom = _zoomAt(_clock.value);
    _zoomTo = z;
    _zoomStart = _clock.value;
  }

  // ---- makeup -------------------------------------------------------------------------------------------

  void _setMakeup(MakeupKind kind, MakeupLayer layer, {required bool sweep}) {
    _toFront();
    final had = ref.read(makeupProvider)[kind] != null;
    ref.read(makeupProvider.notifier).set(kind, layer);
    if (!sweep) return;
    AppLog.log('studio', 'makeup ${kind.name} size ${layer.size} ${layer.style}');
    final now = _clock.value;
    setState(() => _sweep = MakeupSweep(kind, now));
    if (!had) {
      _face.onEquip(now);
      final busy = ref.read(speakerProvider).value?.speaking ?? false;
      if (_pacer.onEquip(now, busy: busy)) {
        final bank = ref.read(phraseBankProvider).value;
        final line = bank?.pickLine('makeup', _name) ?? bank?.pickLine('equip', _name);
        if (line != null) _say(line);
      }
    }
  }

  void _removeMakeup(MakeupKind kind) {
    ref.read(makeupProvider.notifier).remove(kind);
    AppLog.log('studio', 'makeup off ${kind.name}');
  }

  /// Paints the procedural front-view layers (makeup now; stickers later) at their place in the stack.
  void _paintOverlay(Canvas canvas, String overlay, FaceFrame frame, double t) {
    if (overlay == 'stickers') {
      final set = ref.read(stickersProvider);
      if (set.items.isEmpty) return;
      final defs = {for (final d in ref.read(stickerDefsProvider).value ?? const <StickerDef>[]) d.id: d};
      paintStickers(
        canvas,
        set,
        defs,
        ref.read(stickerImagesProvider).value ?? const {},
        pop: (id) {
          final at = _placedAt[id];
          if (at == null) return 1;
          return 0.3 + 0.7 * Curves.easeOutBack.transform(((t - at) / 0.35).clamp(0.0, 1.0));
        },
        selected: _category == 'stickers' ? _selectedSticker : null,
      );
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
    paintMakeup(canvas, m.geometry, state, m.masks, t: t, eyeAlpha: eyeAlpha, sweep: _sweep);
  }

  void _setSkin(PaletteSpec p) {
    _toFront();
    ref.read(avatarStyleProvider.notifier).setSkin(p.id);
    _schedulePrefetch();
  }

  void _setHairColor(PaletteSpec p) {
    _toFront();
    ref.read(avatarStyleProvider.notifier).setHairColor(p.id);
    _schedulePrefetch();
  }

  // ---- stickers ---------------------------------------------------------------------------------------

  /// Screen point in the avatar box -> template space (breathing ignored: it is under 1%).
  Offset? _toTemplate(Offset local) {
    final f = _viewAtFn;
    if (f == null || _avatarSize.isEmpty) return null;
    final view = f(_clock.value);
    final size = _avatarSize;
    final s = (size.width / view.width).clamp(0.0, size.height / view.height);
    final dx = (size.width - view.width * s) / 2 - view.left * s;
    final dy = (size.height - view.height * s) / 2 - view.top * s;
    return Offset((local.dx - dx) / s, (local.dy - dy) / s);
  }

  void _bubbleText(String text) {
    _bubbleTimer?.cancel();
    _bubble.value = text;
    _bubbleTimer = Timer(const Duration(milliseconds: 2400), () => _bubble.value = null);
  }

  void _addSticker(StickerDef def) {
    _toFront();
    final geo = ref.read(makeupAssetsProvider).value?.geometry;
    final set = ref.read(stickersProvider);
    if (geo == null) return;
    if (set.full) {
      _bubbleText('So many stickers! Take one off first.');
      return;
    }
    final s = geo.eyeSpan;
    final spots = [
      geo.cheekbones[1].translate(0, s * 0.1),
      geo.cheekbones[0].translate(0, s * 0.1),
      geo.browCentre,
      geo.forehead.translate(s * 0.25, 0),
      geo.eyes[1].centre.translate(s * 0.45, -s * 0.05),
      geo.eyes[0].centre.translate(-s * 0.45, -s * 0.05),
      geo.chin.translate(s * 0.35, 0),
      geo.forehead.translate(-s * 0.25, 0),
    ];
    final free = spots.firstWhere(
      (p) => set.items.every((i) => (i.pos - p).distance > 30),
      orElse: () => geo.faceBox.center + Offset((set.items.length % 3 - 1) * 30.0, (set.items.length % 2) * 30.0),
    );
    final placed = StickerPlacement(id: set.nextId, sticker: def.id, pos: free, scale: def.image == null ? 0.9 : 1.1);
    ref.read(stickersProvider.notifier).add(placed);
    _placedAt[placed.id] = _clock.value;
    setState(() => _selectedSticker = placed.id);
    AppLog.log('studio', 'sticker add ${def.id}');
    _face.onEquip(_clock.value);
  }

  void _removeSticker(int id) {
    final s = ref.read(stickersProvider).items.where((i) => i.id == id).firstOrNull;
    if (s == null) return;
    ref.read(stickersProvider.notifier).remove(id);
    _fx.burst(Rect.fromCenter(center: s.pos, width: s.size, height: s.size), _clock.value);
    AppLog.log('studio', 'sticker off ${s.sticker}');
    setState(() => _selectedSticker = null);
  }

  void _stickerScaleStart(ScaleStartDetails d) {
    final p = _toTemplate(d.localFocalPoint);
    if (p == null) return;
    final hit = ref.read(stickersProvider).hit(p);
    _dragSticker = hit?.id;
    if (hit != null) {
      _pinchStartScale = hit.scale;
      _grabOffset = hit.pos - p;
      setState(() => _selectedSticker = hit.id);
    }
  }

  void _stickerScaleUpdate(ScaleUpdateDetails d) {
    final id = _dragSticker;
    final p = _toTemplate(d.localFocalPoint);
    if (id == null || p == null) return;
    final s = ref.read(stickersProvider).items.where((i) => i.id == id).firstOrNull;
    if (s == null) return;
    ref.read(stickersProvider.notifier).update(s.copyWith(pos: p + _grabOffset, scale: _pinchStartScale * d.scale));
  }

  void _stickerScaleEnd(ScaleEndDetails d) {
    final id = _dragSticker;
    _dragSticker = null;
    final geo = ref.read(makeupAssetsProvider).value?.geometry;
    if (id == null || geo == null) return;
    final s = ref.read(stickersProvider).items.where((i) => i.id == id).firstOrNull;
    if (s == null) return;
    final settled = StickerRules.settle(geo, s.pos, s.size);
    if (settled == null) {
      _removeSticker(id); // dropped off the doll: it falls off with a little poof
      return;
    }
    if (settled != s.pos) {
      ref.read(stickersProvider.notifier).update(s.copyWith(pos: settled));
      _placedAt[id] = _clock.value - 0.15; // a small settle bounce
    }
  }

  void _stickerLongPress(LongPressStartDetails d) {
    final p = _toTemplate(d.localPosition);
    if (p == null) return;
    final hit = ref.read(stickersProvider).hit(p);
    if (hit != null) _removeSticker(hit.id);
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final assets = ref.watch(studioAssetsProvider);
    final images = ref.watch(avatarImagesProvider);
    final look = ref.watch(lookProvider);
    ref.watch(avatarStyleProvider);
    ref.watch(phraseBankProvider);
    ref.watch(speakerProvider);
    ref.watch(recolorerProvider);
    ref.watch(makeupProvider);
    ref.watch(stickersProvider);
    ref.watch(stickerImagesProvider);
    final makeupAssets = ref.watch(makeupAssetsProvider).value;
    ref.listen(settingsProvider, (prev, next) {
      if (!next.soundOn) ref.read(speakerProvider).value?.stop();
    });
    // a new model puts on its starter clothes without a tap (and its catalog arrives a moment later): decode them
    ref.listen(lookProvider, (_, _) => _schedulePrefetch());
    ref.listen(catalogProvider, (_, next) {
      if (next.hasValue) _schedulePrefetch();
    });

    return switch ((catalog, assets, images.value)) {
      (AsyncData(value: final c), AsyncData(value: final a), final imgs?) => Builder(
        builder: (context) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _greet();
            if (!_dressChecked) {
              _dressChecked = true;
              _dressIfBare(c);
            }
            if (!_primed) _schedulePrefetch();
          });
          final screen = MediaQuery.sizeOf(context);
          final roomy = isRoomy(screen);
          final side = roomy && screen.width > screen.height;
          final doll = _avatarArea(c, a, imgs, look, makeupAssets);
          final avatar = widget.companion == null
              ? doll
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [Expanded(child: doll), Expanded(child: widget.companion!)],
                );
          final panel = _Panel(
            side: side,
            roomy: roomy,
            rail: CategoryRail(
              selected: _category,
              catalog: c,
              onTap: _onCategory,
              axis: side ? Axis.vertical : Axis.horizontal,
            ),
            content: _content(c, look, roomy),
            contentHeight: switch (_category) {
              'makeup' => MakeupPanel.phoneHeight,
              'stickers' => StickerPanel.phoneHeight,
              _ => null,
            },
          );
          if (side) {
            return Row(
              children: [
                Expanded(child: avatar),
                SizedBox(width: math.min(560, screen.width * 0.5), child: panel),
              ],
            );
          }
          return Column(
            children: [
              Expanded(child: avatar),
              panel,
            ],
          );
        },
      ),
      (AsyncError(:final error), _, _) || (_, AsyncError(:final error), _) => Center(
        child: Text('Could not load the wardrobe\n$error', textAlign: TextAlign.center),
      ),
      _ => const Center(child: CircularProgressIndicator(color: Palette.rubyPink)),
    };
  }

  Widget _avatarArea(Catalog c, StudioAssets a, Map<String, ui.Image> imgs, Look look, MakeupAssets? m) {
    final view = resolveView(c, look, _view);
    final full = fullViewRect(c);
    final face = m == null
        ? full
        : Rect.fromCenter(
            center: m.geometry.faceBox.center.translate(0, 30),
            width: m.geometry.faceBox.width * 1.55,
            height: m.geometry.faceBox.height * 1.55,
          );
    final have = availableViews(c, look);
    return Stack(
      children: [
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, box) {
              _avatarSize = box.biggest;
              _viewAtFn = (t) => Rect.lerp(full, face, _zoomAt(t))!;
              final stickerMode = _category == 'stickers';
              return GestureDetector(
                key: Key(stickerMode ? 'avatar_stickers' : 'avatar_swipe'),
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: stickerMode ? null : (_) => _drag = 0,
                onHorizontalDragUpdate: stickerMode ? null : _onDrag,
                onScaleStart: stickerMode ? _stickerScaleStart : null,
                onScaleUpdate: stickerMode ? _stickerScaleUpdate : null,
                onScaleEnd: stickerMode ? _stickerScaleEnd : null,
                onLongPressStart: stickerMode ? _stickerLongPress : null,
                child: RepaintBoundary(
                  child: CustomPaint(
                    key: const Key('avatar'),
                    painter: AvatarPainter(
                      layers: buildLayers(c, look, view: view, overlays: view == 'f' ? kFrontOverlays : const {}),
                      images: {...imgs, ..._views.images},
                      clock: _clock,
                      fx: _fx,
                      sparkle: a.sparkle,
                      face: c.face,
                      faceAnimator: _face,
                      view: full,
                      viewAt: (t) => Rect.lerp(full, face, _zoomAt(t))!,
                      spin: _spin,
                      overlayPainter: _paintOverlay,
                      hem: _hem,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Positioned(top: 4, right: 8, child: SpeechBubble(text: _bubble)),
        Positioned(
          top: 6,
          left: 8,
          child: Row(
            children: [
              DoneButton(
                label: widget.doneLabel,
                onTap: () {
                  _toFront();
                  if (widget.onDone != null) return widget.onDone!();
                  AppLog.log('studio', 'done: photo shoot');
                  context.push('/photoshoot', extra: {...imgs, ..._views.images});
                },
              ),
              const SizedBox(width: 8),
              if (widget.onDone == null) const ModelButton(), // not mid-Challenge (the theme pill sits there)
            ],
          ),
        ),
        if (have.length > 1) ...[
          Positioned(
            left: 10,
            bottom: 12,
            child: RotateButton(key: const Key('rotate_left'), clockwise: false, onTap: () => _step(-1)),
          ),
          Positioned(
            right: 10,
            bottom: 12,
            child: RotateButton(key: const Key('rotate_right'), clockwise: true, onTap: () => _step(1)),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 6,
            child: Center(
              child: ViewDots(view: view, available: have),
            ),
          ),
        ],
      ],
    );
  }

  Widget _content(Catalog c, Look look, bool roomy) {
    var cat = studioCategories.firstWhere((k) => k.id == _category);
    // a section that does not work for this model (e.g. hair colour after switching from Eva): show the first that does
    if (!cat.isLive(c)) cat = studioCategories.firstWhere((k) => k.isLive(c), orElse: () => cat);
    final style = ref.read(avatarStyleProvider);
    switch (cat.kind) {
      case CategoryKind.items:
        final items = itemsFor(c, cat);
        return ItemCarousel(
          key: Key('items_${cat.id}'),
          grid: roomy,
          count: items.length,
          tileBuilder: (context, i, t) =>
              _ItemTile(item: items[i], worn: look.isWearing(items[i].id), size: t, onTap: _onTap),
        );
      case CategoryKind.skin || CategoryKind.hairColor:
        final skin = cat.kind == CategoryKind.skin;
        final palettes = (skin ? c.recolor?.skin : c.recolor?.hair) ?? const <PaletteSpec>[];
        final selected = skin ? c.recolor?.skinById(style.skin).id : c.recolor?.hairById(style.hairColor).id;
        return ItemCarousel(
          key: Key(skin ? 'skin_swatches' : 'hair_swatches'),
          grid: roomy,
          tile: 72,
          count: palettes.length,
          tileBuilder: (context, i, t) => _Swatch(
            palette: palettes[i],
            selected: palettes[i].id == selected,
            size: t,
            onTap: skin ? _setSkin : _setHairColor,
          ),
        );
      case CategoryKind.makeup when c.face == null:
        final looks = [
          for (final i in c.items)
            if (kFaceLookSlots.contains(i.slot)) i,
        ];
        return ItemCarousel(
          key: const Key('items_facelooks'),
          grid: roomy,
          count: looks.length,
          tileBuilder: (context, i, t) =>
              _ItemTile(item: looks[i], worn: look.isWearing(looks[i].id), size: t, onTap: _onTap),
        );
      case CategoryKind.makeup:
        return MakeupPanel(
          key: const Key('makeup_panel'),
          state: ref.watch(makeupProvider),
          kind: _makeupKind,
          onKind: (k) => setState(() => _makeupKind = k),
          onSet: _setMakeup,
          onRemove: _removeMakeup,
        );
      case CategoryKind.stickers:
        final set = ref.watch(stickersProvider);
        return StickerPanel(
          key: const Key('sticker_panel'),
          defs: ref.watch(stickerDefsProvider).value ?? const [],
          images: ref.watch(stickerImagesProvider).value ?? const {},
          count: set.items.length,
          selected: set.items.where((i) => i.id == _selectedSticker).firstOrNull,
          onAdd: _addSticker,
          onScale: (v) {
            final s = set.items.where((i) => i.id == _selectedSticker).firstOrNull;
            if (s != null) ref.read(stickersProvider.notifier).update(s.copyWith(scale: v));
          },
          onRemove: () {
            final id = _selectedSticker;
            if (id != null) _removeSticker(id);
          },
        );
      case CategoryKind.soon:
        return const SizedBox.shrink();
    }
  }
}

/// Template-space area to fit: the body plus every item in every view, with a little air around it.
Rect fullViewRect(Catalog c) {
  var r = c.base.rect;
  for (final p in c.baseViews.values) {
    r = r.expandToInclude(p.rect);
  }
  for (final i in c.items) {
    r = r.expandToInclude(i.bounds);
  }
  return r.inflate(48).intersect(const Rect.fromLTWH(0, 0, kTemplateWidth, kTemplateHeight));
}

/// A dress or bottom whose hem reaches below this (template y) hides the feet.
const kLongHemY = 1895.0;

/// The items a category lists, in catalog order.
List<ItemSpec> itemsFor(Catalog c, StudioCategory cat) => [
  for (final i in c.items)
    if (cat.slots.contains(i.slot)) i,
];

/// The bottom (phones) or side (tablets, landscape) panel: category rail + the category's content.
class _Panel extends StatelessWidget {
  const _Panel({
    required this.side,
    required this.roomy,
    required this.rail,
    required this.content,
    this.contentHeight,
  });

  final bool side;
  final bool roomy;
  final Widget rail;
  final Widget content;

  /// Overrides the phone/tablet-portrait content height (the makeup section needs more room).
  final double? contentHeight;

  @override
  Widget build(BuildContext context) {
    final decoration = BoxDecoration(
      color: Palette.lilacMilk,
      borderRadius: side
          ? const BorderRadius.horizontal(left: Radius.circular(Sizes.radius + 4))
          : const BorderRadius.vertical(top: Radius.circular(Sizes.radius + 4)),
      boxShadow: [
        BoxShadow(color: Palette.amethyst.withValues(alpha: 0.18), blurRadius: 18, offset: const Offset(0, -4)),
      ],
    );
    if (side) {
      return Container(
        decoration: decoration,
        child: Row(
          children: [
            SizedBox(width: CategoryRail.tileW + 16, child: rail),
            Expanded(child: content),
          ],
        ),
      );
    }
    // Phones: one row of items. Tablets (portrait): two rows of the grid.
    final contentHeight = this.contentHeight ?? (roomy ? Sizes.carouselTile * 2 + 12 + 32 : Sizes.carouselTile + 28);
    return Container(
      decoration: decoration,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(padding: const EdgeInsets.only(top: 8), child: rail),
          SizedBox(height: contentHeight, child: content),
        ],
      ),
    );
  }
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({required this.item, required this.worn, required this.size, required this.onTap});

  final ItemSpec item;
  final bool worn;
  final double size;
  final void Function(ItemSpec) onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: worn,
      label: item.name,
      child: GestureDetector(
        key: Key('item_${item.id}'),
        onTap: () => onTap(item),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: size,
          height: size,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.white, worn ? Palette.blushMist : Palette.cloudCream],
            ),
            borderRadius: BorderRadius.circular(Sizes.radius),
            border: Border.all(color: worn ? Palette.rubyPink : Colors.white, width: worn ? 4 : 2),
            boxShadow: [
              BoxShadow(color: Palette.amethyst.withValues(alpha: 0.22), blurRadius: 10, offset: const Offset(0, 4)),
            ],
          ),
          child: Image.asset(
            'assets/${item.thumb}',
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, _, _) => const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}

/// Colour picker tile (>= 56 dp): a painted-looking gem of the palette's shadow/mid/light colours.
class _Swatch extends StatelessWidget {
  const _Swatch({required this.palette, required this.selected, required this.size, required this.onTap});

  final PaletteSpec palette;
  final bool selected;
  final double size;
  final ValueChanged<PaletteSpec> onTap;

  @override
  Widget build(BuildContext context) {
    final (shadow, mid, light) = _tones(palette.swatch);
    final d = math.max(Sizes.minTap, math.min(size, 80.0));
    return Semantics(
      button: true,
      selected: selected,
      label: palette.name,
      child: GestureDetector(
        key: Key('swatch_${palette.id}'),
        onTap: () => onTap(palette),
        child: SizedBox(
          width: size,
          height: size,
          child: Center(
            child: AnimatedScale(
              scale: selected ? 1.08 : 1,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutBack,
              child: Container(
                width: d,
                height: d,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    center: const Alignment(-0.35, -0.4),
                    radius: 0.95,
                    colors: [Color.lerp(light, Colors.white, 0.35)!, light, mid, shadow],
                    stops: const [0, 0.25, 0.62, 1],
                  ),
                  border: Border.all(color: selected ? Palette.rubyPink : Colors.white, width: selected ? 5 : 3),
                  boxShadow: [
                    BoxShadow(
                      color: Palette.amethyst.withValues(alpha: 0.25),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: selected
                    ? const Icon(Icons.check_rounded, color: Colors.white, size: 30, shadows: [Shadow(blurRadius: 4)])
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }

  static (Color, Color, Color) _tones(List<Color> s) {
    if (s.length >= 3) return (s[0], s[1], s[2]);
    final c = s.first;
    final hsl = HSLColor.fromColor(c);
    return (
      hsl.withLightness((hsl.lightness * 0.6).clamp(0, 1)).toColor(),
      c,
      hsl.withLightness((hsl.lightness + 0.2).clamp(0, 1)).toColor(),
    );
  }
}

/// "Done": finishes the look and opens the Photo Shoot (0.3).
class DoneButton extends StatelessWidget {
  const DoneButton({super.key, required this.onTap, this.label = 'Done!'});
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label == 'Done!' ? 'Done! Go to the photo shoot' : label,
    child: GestureDetector(
      key: const Key('studio_done'),
      onTap: onTap,
      child: Container(
        height: Sizes.minTap,
        padding: const EdgeInsets.only(left: 12, right: 18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFFFF7FA8), Palette.rubyPink]),
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(color: Palette.rubyPink.withValues(alpha: 0.35), blurRadius: 10, offset: const Offset(0, 3)),
          ],
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.photo_camera_rounded, color: Colors.white, size: 30),
            SizedBox(width: 8),
            Text(
              'Done!',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white),
            ),
          ],
        ),
      ),
    ),
  );
}

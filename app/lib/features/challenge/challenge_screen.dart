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
import '../../data/local_store.dart' show AvatarStyle;
import '../../engine/avatar/avatar_painter.dart';
import '../../engine/avatar/layer_stack.dart';
import '../../engine/avatar/slot.dart';
import '../../engine/avatar/slot_rules.dart';
import '../../engine/compete/challenge.dart';
import '../../engine/fx/sparkle_burst.dart';
import '../../engine/idle/face_animator.dart';
import '../../engine/makeup/makeup_painter.dart';
import '../../engine/makeup/makeup_state.dart';
import '../../engine/photo/backdrops.dart';
import '../../engine/stickers/stickers.dart';
import '../../engine/voice/phrase_bank.dart';
import '../studio/studio_providers.dart';
import '../studio/studio_screen.dart';
import '../studio/view_images.dart';

final themeBookProvider = FutureProvider<ThemeBook>(
  (ref) async => ThemeBook.fromJson(await rootBundle.loadString('assets/packs/core/themes.json')),
);

final itemColoursProvider = FutureProvider<ItemColours>((ref) async {
  try {
    return ItemColours.fromJson(await rootBundle.loadString('assets/packs/core/item_colours.json'));
  } catch (e) {
    AppLog.log('challenge', 'no item colours ($e)');
    return ItemColours.empty;
  }
});

enum ChallengePhase { pick, intro, styling, reveal, scoring, celebrate }

const _themeIcons = {
  'crown': Icons.castle_rounded,
  'festival': Icons.festival_rounded,
  'public': Icons.public_rounded,
  'sunny': Icons.wb_sunny_rounded,
  'ac_unit': Icons.ac_unit_rounded,
  'local_florist': Icons.local_florist_rounded,
  'star': Icons.star_rounded,
  'icecream': Icons.icecream_rounded,
};

/// Challenge tab (ARCHITECTURE 8): pick a theme -> intro -> style your look in the studio while the rival
/// (Mimi) styles hers -> runway reveal -> stars in three categories -> a celebration for everyone.
/// No timers press the child: she taps "Ready!" when done, and Mimi finishes at that moment.
///
/// The studio's own look is saved on entry and put back when the child leaves the Challenge.
class ChallengeScreen extends ConsumerStatefulWidget {
  const ChallengeScreen({super.key});

  @override
  ConsumerState<ChallengeScreen> createState() => _ChallengeScreenState();
}

class _ChallengeScreenState extends ConsumerState<ChallengeScreen> with SingleTickerProviderStateMixin {
  final _clock = ValueNotifier<double>(0);
  final _fx = SparkleBurst();
  final _aiFx = SparkleBurst();
  final _aiFace = FaceAnimator(startAt: 2.0);
  final _childFace = FaceAnimator(startAt: 1.0);
  final _aiBubble = ValueNotifier<String?>(null);
  final _aiCache = ViewImageCache(rootBundle);
  final _childCache = ViewImageCache(rootBundle);
  final _rng = math.Random();
  late final Ticker _ticker;

  // the studio's look, put back on exit
  late final LookNotifier _lookN;
  late final MakeupNotifier _makeupN;
  late final StickersNotifier _stickersN;
  late final (Look, MakeupState, StickerSet) _saved;
  bool _touched = false;

  ChallengePhase _phase = ChallengePhase.pick;
  ChallengeTheme? _theme;
  List<AiStep> _steps = const [];
  int _done = 0;
  Look _aiLook = const Look({Slot.hair: defaultHairId});
  MakeupState _aiMakeup = MakeupState.none;
  AvatarStyle _aiStyle = const AvatarStyle(skin: '', hairColor: '');
  Map<String, ui.Image> _aiBase = const {};
  Map<String, ui.Image> _childImages = const {};
  Timer? _aiTimer;
  Timer? _bubbleTimer;
  final _phaseTimers = <Timer>[];
  double _phaseAt = 0;
  StyleScore? _childScore, _aiScore;
  late final AvatarStyleNotifier _styleN;
  late final String _savedBody;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((e) => _clock.value = e.inMicroseconds / 1e6)..start();
    _lookN = ref.read(lookProvider.notifier);
    _makeupN = ref.read(makeupProvider.notifier);
    _stickersN = ref.read(stickersProvider.notifier);
    _saved = (ref.read(lookProvider), ref.read(makeupProvider), ref.read(stickersProvider));
    _styleN = ref.read(avatarStyleProvider.notifier);
    _savedBody = ref.read(avatarStyleProvider).body;
    WidgetsBinding.instance.addPostFrameCallback((_) => _say('challenge_pick'));
  }

  @override
  void dispose() {
    _stopTimers();
    _bubbleTimer?.cancel();
    _ticker.dispose();
    _clock.dispose();
    _aiBubble.dispose();
    _aiCache.clear();
    _childCache.clear();
    if (_touched) {
      final (look, makeup, stickers) = _saved;
      final (l, m, s) = (_lookN, _makeupN, _stickersN);
      final (styleN, body) = (_styleN, _savedBody);
      // after the tree settles: providers must not change while widgets are being torn down
      Future.microtask(() {
        if (body != kDefaultBody) styleN.setBody(body); // back to the model the child was dressing
        l.replace(look);
        m.replace(makeup);
        s.replace(stickers);
      });
    }
    super.dispose();
  }

  void _stopTimers() {
    _aiTimer?.cancel();
    for (final t in _phaseTimers) {
      t.cancel();
    }
    _phaseTimers.clear();
  }

  void _after(double seconds, VoidCallback f) =>
      _phaseTimers.add(Timer(Duration(milliseconds: (seconds * 1000).round()), () => mounted ? f() : null));

  String get _name => ref.read(profileProvider)?.name ?? 'Superstar';
  String get _rival => ref.read(themeBookProvider).value?.rival ?? 'Mimi';

  void _say(String event) {
    final line = ref.read(phraseBankProvider).value?.pickLine(event, _name);
    if (line == null || !ref.read(settingsProvider).soundOn) return;
    String fill(String s) => s.replaceAll('{theme}', _theme?.name ?? '').replaceAll('{rival}', _rival);
    // filled-in lines are never bundled clips: a distinct id keeps the clip router on the TTS
    ref.read(speakerProvider).value?.say(PhraseLine(fill(line.text), fill(line.speech), id: '${line.id}_t'), _name);
  }

  void _setPhase(ChallengePhase p) {
    AppLog.log('challenge', 'phase ${p.name}');
    setState(() {
      _phase = p;
      _phaseAt = _clock.value;
    });
  }

  // ---- flow ---------------------------------------------------------------------------------------------------

  Future<void> _start(ChallengeTheme theme) async {
    // the Challenge is with Eva and Mimi (themes, makeup and the rival are made for her body): another model
    // steps aside for it and comes back when the child leaves the Challenge
    if (ref.read(avatarStyleProvider).body != kDefaultBody) {
      _touched = true;
      await _styleN.setBody(kDefaultBody);
      if (!mounted) return;
    }
    final c = await ref.read(catalogProvider.future);
    final colours = await ref.read(itemColoursProvider.future);
    if (!mounted) return;
    final gen = ++_gen;
    _stopTimers();
    _touched = true;
    _theme = theme;
    // a fresh start for the child, keeping her hairstyle
    _lookN.replace(Look({Slot.hair: _saved.$1.equipped[Slot.hair] ?? defaultHairId}));
    _makeupN.clear();
    _stickersN.clear();
    _steps = AiStylist(c, colours, random: _rng).plan(theme);
    _done = 0;
    _aiLook = const Look({Slot.hair: defaultHairId});
    _aiMakeup = MakeupState.none;
    _childScore = _aiScore = null;
    _aiStyle = _rivalStyle(c);
    _setPhase(ChallengePhase.intro);
    _say('challenge_intro');
    unawaited(_prepareRival(c, gen));
    _after(2.8, () {
      _setPhase(ChallengePhase.styling);
      _scheduleAi();
    });
  }

  /// Mimi's own colours: a different hair colour (and skin tone) from the child's.
  AvatarStyle _rivalStyle(Catalog c) {
    final rc = c.recolor;
    if (rc == null) return const AvatarStyle(skin: '', hairColor: '');
    final mine = ref.read(avatarStyleProvider);
    final hair = rc.hair.where((p) => p.id != rc.hairById(mine.hairColor).id).toList();
    final skin = rc.skin.toList();
    return AvatarStyle(
      skin: skin[_rng.nextInt(skin.length)].id,
      hairColor: hair.isEmpty ? '' : hair[_rng.nextInt(hair.length)].id,
    );
  }

  Future<void> _prepareRival(Catalog c, int gen) async {
    final assets = await ref.read(studioAssetsProvider.future);
    final recolorer = await ref.read(recolorerProvider.future);
    final base = await styledBaseImages(c, assets, _aiStyle, recolorer);
    await _aiCache.ensure(c, _aiLook, 'f', _aiStyle, assets.layers, recolorer);
    if (!mounted || gen != _gen) return;
    setState(() => _aiBase = base);
  }

  /// Mimi puts on her next piece every 6-8 s; she keeps her last piece for the moment the child is ready.
  void _scheduleAi() {
    _aiTimer?.cancel();
    if (_done >= _steps.length - 1) return;
    _aiTimer = Timer(Duration(milliseconds: 6000 + _rng.nextInt(2000)), () async {
      if (!mounted || _phase != ChallengePhase.styling) return;
      await _aiStep(_done + 1);
      _scheduleAi();
    });
  }

  Future<void> _aiStep(int count, {bool quiet = false}) async {
    final c = ref.read(catalogProvider).value;
    if (c == null) return;
    final (look, makeup) = AiStylist.apply(c, _steps.take(count).toList());
    final assets = await ref.read(studioAssetsProvider.future);
    final recolorer = await ref.read(recolorerProvider.future);
    await _aiCache.ensure(c, look, 'f', _aiStyle, assets.layers, recolorer);
    if (!mounted) return;
    final step = _steps[count - 1];
    setState(() {
      _done = count;
      _aiLook = look;
      _aiMakeup = makeup;
    });
    _aiFx.burst(const Rect.fromLTWH(212, 300, 600, 1400), _clock.value, count: 40);
    _aiFace.onEquip(_clock.value);
    if (!quiet) {
      _bubbleTimer?.cancel();
      _aiBubble.value =
          '$_rival picked ${step.itemId == null ? 'some ${step.label.toLowerCase()}' : 'the ${step.label}'}!';
      _bubbleTimer = Timer(const Duration(milliseconds: 2600), () => _aiBubble.value = null);
    }
  }

  Future<void> _ready() async {
    if (_phase != ChallengePhase.styling) return;
    final c = ref.read(catalogProvider).value;
    final colours = ref.read(itemColoursProvider).value ?? ItemColours.empty;
    final theme = _theme;
    if (c == null || theme == null) return;
    _stopTimers();
    _aiBubble.value = null;
    _say('challenge_ready');
    if (_done < _steps.length) await _aiStep(_steps.length, quiet: true);
    // the child's look for the runway: base in her colours + her worn items
    final assets = await ref.read(studioAssetsProvider.future);
    final recolorer = await ref.read(recolorerProvider.future);
    final style = ref.read(avatarStyleProvider);
    final look = ref.read(lookProvider);
    await _childCache.ensure(c, look, 'f', style, assets.layers, recolorer);
    final base = await ref.read(avatarImagesProvider.future);
    if (!mounted) return;
    final scorer = StyleScorer(c, colours);
    _childScore = scorer.score(look, ref.read(makeupProvider), theme, child: true);
    _aiScore = scorer.score(_aiLook, _aiMakeup, theme, child: false);
    AppLog.log(
      'challenge',
      'scores ${theme.id}: child ${_childScore!.totalStars} (${_childScore!.total.toStringAsFixed(2)}), '
          'rival ${_aiScore!.totalStars} (${_aiScore!.total.toStringAsFixed(2)})',
    );
    _childImages = {...base, ..._childCache.images};
    _setPhase(ChallengePhase.reveal);
    _after(1.4, () => _say('challenge_reveal'));
    _after(3.4, () => _setPhase(ChallengePhase.scoring));
    _after(3.4 + _starsSeconds + 0.6, _celebrate);
  }

  static const _starsSeconds = 3 * 0.9 + 5 * 0.15;

  void _celebrate() {
    _setPhase(ChallengePhase.celebrate);
    final won = (_childScore?.totalStars ?? 0) > (_aiScore?.totalStars ?? 0);
    _say(won ? 'challenge_win' : 'challenge_kind');
    // confetti for everyone
    for (var i = 0; i < 3; i++) {
      _after(i * 0.35, () => _fx.burst(const Rect.fromLTWH(100, 100, 824, 1600), _clock.value, count: 60));
    }
    _childFace.react(Reaction.giggle, _clock.value);
    _aiFace.react(Reaction.smile, _clock.value);
  }

  void _again() {
    _stopTimers();
    _setPhase(ChallengePhase.pick);
  }

  // ---- painting -----------------------------------------------------------------------------------------------

  AvatarPainter _doll(
    Catalog c,
    Look look,
    MakeupState makeup,
    Map<String, ui.Image> images, {
    required FaceAnimator face,
    SparkleBurst? fx,
    StickerSet stickers = StickerSet.empty,
  }) {
    return AvatarPainter(
      layers: buildLayers(c, look, overlays: kFrontOverlays),
      images: images,
      clock: _clock,
      fx: fx,
      sparkle: ref.read(studioAssetsProvider).value?.sparkle,
      face: c.face,
      faceAnimator: face,
      view: fullViewRect(c),
      overlayPainter: (canvas, overlay, frame, t) {
        if (overlay == 'stickers') {
          if (stickers.items.isEmpty) return;
          final defs = {for (final d in ref.read(stickerDefsProvider).value ?? const <StickerDef>[]) d.id: d};
          paintStickers(canvas, stickers, defs, ref.read(stickerImagesProvider).value ?? const {});
          return;
        }
        final m = ref.read(makeupAssetsProvider).value;
        if (overlay != 'makeup' || m == null || makeup.isEmpty) return;
        final eyeAlpha = switch (frame.eyes) {
          EyeState.open => 1.0,
          EyeState.half => 1 - AvatarPainter.halfBlinkOpacity,
          _ => 0.0,
        };
        paintMakeup(canvas, m.geometry, makeup, m.masks, t: t, eyeAlpha: eyeAlpha);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final book = ref.watch(themeBookProvider).value;
    final catalog = ref.watch(catalogProvider).value;
    ref.watch(itemColoursProvider);
    ref.watch(makeupAssetsProvider);
    if (book == null || catalog == null) {
      return const Center(child: CircularProgressIndicator(color: Palette.rubyPink));
    }
    return switch (_phase) {
      ChallengePhase.pick => _ThemePicker(book: book, onPick: _start),
      ChallengePhase.intro => _Intro(theme: _theme!, rival: book.rival),
      ChallengePhase.styling => _styling(catalog, book),
      _ => _runway(catalog, book),
    };
  }

  Widget _styling(Catalog c, ThemeBook book) {
    // the child's doll and Mimi side by side at the same size (Akash 2026-12-10: the small card was hard to see)
    final rival = _RivalPane(
      name: book.rival,
      bubble: _aiBubble,
      painter: _aiBase.isEmpty
          ? null
          : _doll(c, _aiLook, _aiMakeup, {..._aiBase, ..._aiCache.images}, face: _aiFace, fx: _aiFx),
    );
    return Stack(
      children: [
        StudioScreen(
          key: const Key('challenge_studio'),
          doneLabel: 'Ready!',
          greet: false,
          onDone: _ready,
          companion: rival,
        ),
        Positioned(
          top: 8,
          left: 0,
          right: 0,
          child: Center(child: _ThemeChip(theme: _theme!)),
        ),
      ],
    );
  }

  Widget _runway(Catalog c, ThemeBook book) {
    final theme = _theme!;
    final child = _doll(
      c,
      ref.read(lookProvider),
      ref.read(makeupProvider),
      _childImages,
      face: _childFace,
      fx: _fx,
      stickers: ref.read(stickersProvider),
    );
    final ai = _doll(c, _aiLook, _aiMakeup, {..._aiBase, ..._aiCache.images}, face: _aiFace, fx: _fx);
    final scoring = _phase != ChallengePhase.reveal;
    final screen = MediaQuery.sizeOf(context);
    final wide = screen.width > screen.height;
    final stage = ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: CustomPaint(
        key: const Key('challenge_runway'),
        painter: _RunwayPainter(theme.backdrop, child, ai, _clock, _phaseAt, slideIn: _phase == ChallengePhase.reveal),
        child: Column(
          children: [
            const Spacer(),
            Row(
              children: [
                Expanded(child: Center(child: _NameTag(_name, Palette.rubyPink))),
                Expanded(child: Center(child: _NameTag(book.rival, Palette.amethyst))),
              ],
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    final panel = _ScorePanel(
      key: const Key('challenge_scores'),
      child: _childScore!,
      rival: _aiScore!,
      rivalName: book.rival,
      name: _name,
      clock: _clock,
      startAt: scoring ? _phaseAt : double.infinity,
      celebrate: _phase == ChallengePhase.celebrate,
      onAgain: _again,
      onStudio: () => context.go('/studio'),
    );
    final body = wide
        ? Row(
            children: [
              Expanded(flex: 5, child: stage),
              const SizedBox(width: 12),
              Expanded(flex: 4, child: SingleChildScrollView(child: panel)),
            ],
          )
        : Column(
            children: [
              Expanded(child: stage),
              if (scoring) ...[const SizedBox(height: 10), panel],
            ],
          );
    return Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 12), child: body);
  }
}

// ---- pieces ---------------------------------------------------------------------------------------------------

class _ThemePicker extends StatelessWidget {
  const _ThemePicker({required this.book, required this.onPick});
  final ThemeBook book;
  final void Function(ChallengeTheme) onPick;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: Text(
          'Style Challenge with ${book.rival}!\nPick a theme:',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Palette.plumInk),
        ),
      ),
      Expanded(
        child: LayoutBuilder(
          builder: (context, box) => GridView.builder(
            key: const Key('challenge_themes'),
            padding: const EdgeInsets.all(14),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: (box.maxWidth / 180).floor().clamp(2, 5),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.82,
            ),
            itemCount: book.themes.length,
            itemBuilder: (context, i) => _ThemeCard(theme: book.themes[i], onTap: () => onPick(book.themes[i])),
          ),
        ),
      ),
    ],
  );
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({required this.theme, required this.onTap, this.big = false});
  final ChallengeTheme theme;
  final VoidCallback? onTap;
  final bool big;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    label: theme.name,
    child: GestureDetector(
      key: Key('theme_${theme.id}'),
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white, width: 4),
          boxShadow: [
            BoxShadow(color: Palette.amethyst.withValues(alpha: 0.25), blurRadius: 12, offset: const Offset(0, 4)),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: CustomPaint(
            painter: _ScenePainter(theme.backdrop),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: big ? 120 : 72,
                  height: big ? 120 : 72,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.9)),
                  child: Icon(
                    _themeIcons[theme.icon] ?? Icons.star_rounded,
                    size: big ? 76 : 44,
                    color: Palette.rubyPink,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    theme.name,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: big ? 30 : 18, fontWeight: FontWeight.w900, color: Palette.plumInk),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final c in theme.colours)
                      Container(
                        width: big ? 26 : 16,
                        height: big ? 26 : 16,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          color: c,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.id);
  final String id;

  @override
  void paint(Canvas canvas, Size size) => paintBackdrop(canvas, size, id);

  @override
  bool shouldRepaint(_ScenePainter old) => old.id != id;
}

class _Intro extends StatelessWidget {
  const _Intro({required this.theme, required this.rival});
  final ChallengeTheme theme;
  final String rival;

  @override
  Widget build(BuildContext context) => Center(
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.3, end: 1),
      duration: const Duration(milliseconds: 700),
      curve: Curves.elasticOut,
      builder: (context, s, child) => Transform.scale(scale: s, child: child),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'The theme is…',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Palette.plumInk),
          ),
          const SizedBox(height: 12),
          SizedBox(width: 280, height: 340, child: _ThemeCard(theme: theme, onTap: null, big: true)),
          const SizedBox(height: 12),
          Text(
            'Dress up! $rival is styling too.',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Palette.plumInk),
          ),
        ],
      ),
    ),
  );
}

class _ThemeChip extends StatelessWidget {
  const _ThemeChip({required this.theme});
  final ChallengeTheme theme;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Palette.topazGold, width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_themeIcons[theme.icon] ?? Icons.star_rounded, color: Palette.rubyPink, size: 22),
          const SizedBox(width: 6),
          Text(
            theme.name,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Palette.plumInk),
          ),
        ],
      ),
    ),
  );
}

/// Mimi while she styles, beside the child's doll at the same size: her name below her feet, her bubble above.
class _RivalPane extends StatelessWidget {
  const _RivalPane({required this.name, required this.bubble, required this.painter});
  final String name;
  final ValueNotifier<String?> bubble;
  final CustomPainter? painter;

  @override
  Widget build(BuildContext context) => Stack(
    key: const Key('challenge_rival'),
    fit: StackFit.expand,
    children: [
      if (painter != null) CustomPaint(painter: painter),
      Positioned(left: 0, right: 0, bottom: 6, child: Center(child: _NameTag(name, Palette.amethyst))),
      Positioned(
        left: 4,
        right: 4,
        top: 60,
        child: ValueListenableBuilder<String?>(
          valueListenable: bubble,
          builder: (context, text, _) => AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: text == null
                ? const SizedBox(height: 0)
                : Container(
                    key: ValueKey(text),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      text,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Palette.plumInk),
                    ),
                  ),
          ),
        ),
      ),
    ],
  );
}

class _NameTag extends StatelessWidget {
  const _NameTag(this.name, this.color);
  final String name;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(16)),
    child: Text(
      name,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Colors.white),
    ),
  );
}

/// The runway: the theme's scene, the child (left) and Mimi (right) walking in, spotlights on both.
class _RunwayPainter extends CustomPainter {
  _RunwayPainter(this.backdrop, this.child, this.rival, this.clock, this.start, {required this.slideIn})
    : super(repaint: clock);
  final String backdrop;
  final CustomPainter child, rival;
  final ValueNotifier<double> clock;
  final double start;
  final bool slideIn;

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.value;
    paintBackdrop(canvas, size, backdrop, t: t);
    final p = slideIn ? Curves.easeOutBack.transform(((t - start) / 1.3).clamp(0.0, 1.0)) : 1.0;
    final w = size.width / 2;
    for (final (i, doll) in [(0, child), (1, rival)]) {
      final dir = i == 0 ? -1 : 1;
      final box = Rect.fromLTWH(i * w + w * 0.04 + dir * (1 - p) * w, size.height * 0.04, w * 0.92, size.height * 0.86);
      // spotlight
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(box.center.dx, box.bottom - box.height * 0.02),
          width: box.width * 0.8,
          height: box.height * 0.08,
        ),
        Paint()
          ..color = const Color(0x55FFF4C9)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
      );
      // a little walking bob while they come in
      final bob = slideIn && p < 1 ? math.sin(t * 14) * 4 * (1 - p) : 0.0;
      canvas.save();
      canvas.translate(box.left, box.top + bob);
      doll.paint(canvas, box.size);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_RunwayPainter old) => true;
}

/// Stars per category for both models, appearing one by one; totals; then the buttons.
class _ScorePanel extends StatelessWidget {
  const _ScorePanel({
    super.key,
    required this.child,
    required this.rival,
    required this.name,
    required this.rivalName,
    required this.clock,
    required this.startAt,
    required this.celebrate,
    required this.onAgain,
    required this.onStudio,
  });

  final StyleScore child, rival;
  final String name, rivalName;
  final ValueNotifier<double> clock;
  final double startAt;
  final bool celebrate;
  final VoidCallback onAgain, onStudio;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24)),
    child: ValueListenableBuilder<double>(
      valueListenable: clock,
      builder: (context, t, _) {
        final since = t - startAt;
        int shown(int row, int stars) => since < 0 ? 0 : ((since - row * 0.9) / 0.15).floor().clamp(0, stars);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Expanded(flex: 4, child: SizedBox()),
                Expanded(flex: 5, child: _head(name, Palette.rubyPink)),
                Expanded(flex: 5, child: _head(rivalName, Palette.amethyst)),
              ],
            ),
            for (final (row, cat) in ScoreCategory.values.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Expanded(
                      flex: 4,
                      child: Text(
                        cat.label,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Palette.plumInk),
                      ),
                    ),
                    Expanded(
                      flex: 5,
                      child: _Stars(shown(row, child.stars[cat]!), key: Key('stars_child_${cat.name}')),
                    ),
                    Expanded(flex: 5, child: _Stars(shown(row, rival.stars[cat]!))),
                  ],
                ),
              ),
            if (celebrate) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  const Expanded(
                    flex: 4,
                    child: Text(
                      'Total',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Palette.plumInk),
                    ),
                  ),
                  Expanded(flex: 5, child: _total(child.totalStars, Palette.rubyPink)),
                  Expanded(flex: 5, child: _total(rival.totalStars, Palette.amethyst)),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _Big(
                      key: const Key('challenge_again'),
                      label: 'Play again',
                      icon: Icons.replay_rounded,
                      color: Palette.rubyPink,
                      onTap: onAgain,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _Big(
                      key: const Key('challenge_studio_back'),
                      label: 'Studio',
                      icon: Icons.checkroom_rounded,
                      color: Palette.sapphire,
                      onTap: onStudio,
                    ),
                  ),
                ],
              ),
            ],
          ],
        );
      },
    ),
  );

  Widget _head(String s, Color c) => Text(
    s,
    textAlign: TextAlign.center,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: c),
  );

  Widget _total(int stars, Color c) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      const Icon(Icons.star_rounded, color: Palette.topazGold, size: 30),
      Text(
        '$stars',
        style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: c),
      ),
    ],
  );
}

class _Stars extends StatelessWidget {
  const _Stars(this.n, {super.key});
  final int n;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$n stars',
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < 5; i++)
          AnimatedScale(
            scale: i < n ? 1 : 0.6,
            duration: const Duration(milliseconds: 250),
            curve: Curves.elasticOut,
            child: Icon(Icons.star_rounded, size: 22, color: i < n ? Palette.topazGold : const Color(0xFFE9E0F2)),
          ),
      ],
    ),
  );
}

class _Big extends StatelessWidget {
  const _Big({super.key, required this.label, required this.icon, required this.color, required this.onTap});
  final String label;
  final IconData icon;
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
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(30)),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white, size: 28),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Colors.white),
            ),
          ],
        ),
      ),
    ),
  );
}

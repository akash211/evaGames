import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/app_state.dart';
import '../../data/catalog.dart';
import '../../data/local_store.dart' show AvatarStyle;
import '../../data/image_cache.dart';
import '../../engine/avatar/recolor.dart';
import '../../engine/avatar/slot.dart';
import '../../engine/avatar/slot_rules.dart';
import '../../engine/fx/sparkle_texture.dart';
import '../../engine/makeup/face_geometry.dart';
import '../../engine/makeup/makeup_state.dart';
import '../../engine/stickers/stickers.dart';
import '../../core/app_log.dart';
import '../../engine/voice/clip_router.dart';
import '../../engine/voice/phrase_bank.dart';
import '../../engine/voice/voice_coach.dart';

/// Everything in the pack, for every model.
final packCatalogProvider = FutureProvider<Catalog>((ref) => Catalog.load(rootBundle));

/// The model picker's list (models.json).
final modelsProvider = FutureProvider<List<ModelSpec>>(
  (ref) async => ModelSpec.listFromJson(await rootBundle.loadString('assets/packs/core/models.json')),
);

/// The chosen model (falls back to the original doll when the saved one is not ready).
final activeModelProvider = FutureProvider<ModelSpec>((ref) async {
  final models = await ref.watch(modelsProvider.future);
  final id = ref.watch(avatarStyleProvider.select((s) => s.body));
  return models.where((m) => m.id == id && m.ready).firstOrNull ?? models.firstWhere((m) => m.id == kDefaultBody);
});

/// The catalog the studio dresses: the active model's base and only the items made for her or him.
final catalogProvider = FutureProvider<Catalog>((ref) async {
  final pack = await ref.watch(packCatalogProvider.future);
  return pack.forModel(await ref.watch(activeModelProvider.future));
});

/// Decoded layer images for every part in the catalog (as painted), the palettes and region maps, plus the
/// procedural sparkle texture.
class StudioAssets {
  const StudioAssets(this.layers, this.sparkle);
  final Map<String, ui.Image> layers;
  final ui.Image sparkle;
}

/// What the studio decodes up front: the base, face sub-layers, region maps and palettes. Item layers are
/// decoded lazily for the look being worn (ViewImageCache).
List<String> studioFiles(Catalog c) => [
  c.base.file,
  if (c.base.region != null) c.base.region!,
  for (final i in c.items)
    if (i.recolorSource != null) i.recolorSource!,
  if (c.face != null) ...[
    for (final p in c.face!.all) p.file,
    for (final p in c.face!.all)
      if (p.region != null) p.region!,
  ],
  if (c.recolor != null) ...[
    c.recolor!.skinSource,
    c.recolor!.hairSource,
    for (final p in c.recolor!.skin) p.file,
    for (final p in c.recolor!.hair) p.file,
  ],
];

final studioAssetsProvider = FutureProvider<StudioAssets>((ref) async {
  final catalog = await ref.watch(catalogProvider.future);
  final layers = await loadLayerImages(rootBundle, studioFiles(catalog));
  return StudioAssets(layers, await buildSparkleTexture());
});

final recolorerProvider = FutureProvider<Recolorer>((ref) => loadRecolorer());

/// Base and face images with the chosen skin tone and hair colour applied: same keys as [StudioAssets.layers],
/// recoloured where the layer has a region map. (Worn items are decoded and recoloured by ViewImageCache.)
final avatarImagesProvider = FutureProvider<Map<String, ui.Image>>((ref) async {
  final catalog = await ref.watch(catalogProvider.future);
  final assets = await ref.watch(studioAssetsProvider.future);
  final style = ref.watch(avatarStyleProvider);
  if (catalog.recolor == null) return assets.layers;
  return styledBaseImages(catalog, assets, style, await ref.watch(recolorerProvider.future));
});

/// The base and face layers recoloured to [style] (also used for the Challenge rival, who has her own colours).
Future<Map<String, ui.Image>> styledBaseImages(
  Catalog catalog,
  StudioAssets assets,
  AvatarStyle style,
  Recolorer recolorer,
) async {
  final rc = catalog.recolor;
  if (rc == null) return assets.layers;
  final img = assets.layers;
  final skinDst = img[rc.skinById(style.skin).file]!;
  final hairDst = img[rc.hairById(style.hairColor).file]!;
  final out = Map<String, ui.Image>.of(img);

  Future<void> job(String file, String? region, String hairSrc) async {
    out[file] = await recolorer.recolor(
      RecolorJob(
        image: img[file]!,
        region: region == null ? null : img[region],
        skinSrc: img[rc.skinSource]!,
        skinDst: skinDst,
        hairSrc: img[hairSrc]!,
        hairDst: hairDst,
      ),
    );
  }

  if (catalog.base.region != null) await job(catalog.base.file, catalog.base.region, rc.hairSource);
  for (final p in catalog.face?.all ?? const <PartSpec>[]) {
    if (p.region != null) await job(p.file, p.region, rc.hairSource);
  }
  return out;
}

final phraseBankProvider = FutureProvider<PhraseBank>(
  (ref) async => PhraseBank.fromJson(await rootBundle.loadString('assets/packs/core/phrases.json')),
);

/// The coach's voice: bundled clips for known names, on-device TTS otherwise. Overridden in tests.
final speakerProvider = FutureProvider<VoiceCoach>((ref) async {
  final tts = TtsSpeaker();
  await tts.init();
  var index = ClipIndex.empty;
  try {
    index = ClipIndex.fromJson(await rootBundle.loadString('assets/audio/voice/index.json'));
  } catch (e) {
    AppLog.log('voice', 'no clip index ($e)');
  }
  AppLog.log(
    'voice',
    'tts ${tts.available ? 'available' : 'unavailable'}; clip engines: ${index.engineNames.join(', ')}',
  );
  return VoiceCoach(
    tts: tts,
    clips: JustAudioClipPlayer(),
    router: ClipRouter(index),
    onEvent: (e) => AppLog.log('voice', e),
  );
});

/// The default hairstyle worn when the studio opens (hair is a required slot).
const defaultHairId = 'hair_bob_wavy';

class LookNotifier extends Notifier<Look> {
  @override
  Look build() => const Look({Slot.hair: defaultHairId});

  /// A new model was chosen: her or his default hair and starter clothes.
  void startModel(ModelSpec m, Catalog c) {
    var look = Look({if (m.defaultHair != null) Slot.hair: m.defaultHair!});
    for (final id in m.starter) {
      final i = c.byId(id);
      if (i != null) look = SlotRules.tap(look, i.id, i.slot).$1;
    }
    state = look;
  }

  /// Applies a tap on [itemId] with the slot rules and returns what happened.
  TapResult tap(String itemId, Slot slot) {
    final (next, result) = SlotRules.tap(state, itemId, slot);
    state = next;
    return result;
  }

  /// Replaces the whole look (the Challenge saves the studio look and puts it back afterwards).
  void replace(Look look) => state = look;
}

final lookProvider = NotifierProvider<LookNotifier, Look>(LookNotifier.new);

// ---- makeup (0.3) ---------------------------------------------------------------------------------------------

/// Face landmarks + decoded tint masks for the makeup studio.
class MakeupAssets {
  const MakeupAssets(this.geometry, this.masks);
  final FaceGeometry geometry;
  final Map<String, ui.Image> masks;
}

final makeupAssetsProvider = FutureProvider<MakeupAssets>((ref) async {
  final geo = FaceGeometry.fromJson(await rootBundle.loadString('assets/makeup/face_geometry.json'));
  return MakeupAssets(geo, await loadLayerImages(rootBundle, geo.maskFiles));
});

class MakeupNotifier extends Notifier<MakeupState> {
  @override
  MakeupState build() => MakeupState.none;

  void set(MakeupKind k, MakeupLayer l) => state = state.put(k, l);
  void remove(MakeupKind k) => state = state.remove(k);
  void clear() => state = MakeupState.none;
  void replace(MakeupState s) => state = s;
}

final makeupProvider = NotifierProvider<MakeupNotifier, MakeupState>(MakeupNotifier.new);

// ---- stickers (0.3) -------------------------------------------------------------------------------------------

/// Every sticker on offer: the painted sticker items (their thumbnails are the sprites) and the gem stickers.
final stickerDefsProvider = FutureProvider<List<StickerDef>>((ref) async {
  final c = await ref.watch(catalogProvider.future);
  return [
    for (final i in c.items)
      if (i.slot == Slot.sticker) StickerDef.painted(i.id, i.name, i.thumb),
    ...gemStickers,
  ];
});

final stickerImagesProvider = FutureProvider<Map<String, ui.Image>>((ref) async {
  final defs = await ref.watch(stickerDefsProvider.future);
  return loadLayerImages(rootBundle, [
    for (final d in defs)
      if (d.image != null) d.image!,
  ]);
});

class StickersNotifier extends Notifier<StickerSet> {
  @override
  StickerSet build() => StickerSet.empty;

  void add(StickerPlacement s) => state = state.add(s);
  void update(StickerPlacement s) => state = state.update(s);
  void remove(int id) => state = state.remove(id);
  void clear() => state = StickerSet.empty;
  void replace(StickerSet s) => state = s;
}

final stickersProvider = NotifierProvider<StickersNotifier, StickerSet>(StickersNotifier.new);

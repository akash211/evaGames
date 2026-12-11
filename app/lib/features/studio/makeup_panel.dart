import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../engine/makeup/makeup_state.dart';
import 'colour_picker.dart';

/// The Makeup section (0.3): subsection chips, then the chosen subsection's colour picker (hue strip, tone strip,
/// 12 quick colours), size (small / medium / bold), style shapes where they apply, and an "off" button.
class MakeupPanel extends StatefulWidget {
  const MakeupPanel({
    super.key,
    required this.state,
    required this.kind,
    required this.onKind,
    required this.onSet,
    required this.onRemove,
  });

  final MakeupState state;
  final MakeupKind kind;
  final ValueChanged<MakeupKind> onKind;

  /// [sweep]: play the brush/puff animation (a tap or a finished drag), false while a strip is being dragged.
  final void Function(MakeupKind kind, MakeupLayer layer, {required bool sweep}) onSet;
  final ValueChanged<MakeupKind> onRemove;

  /// Height the panel needs on phones (subsections + picker + options).
  static const phoneHeight = 338.0;

  @override
  State<MakeupPanel> createState() => _MakeupPanelState();
}

class _MakeupPanelState extends State<MakeupPanel> {
  final Map<MakeupKind, PickerColour> _picker = {};

  MakeupLayer _layer(MakeupKind k) =>
      widget.state[k] ?? MakeupLayer(color: k.defaultColor, style: k.styles.isEmpty ? '' : k.styles.first);

  void _set(MakeupLayer l, {required bool sweep}) => widget.onSet(widget.kind, l, sweep: sweep);

  @override
  Widget build(BuildContext context) {
    final k = widget.kind;
    final layer = _layer(k);
    final on = widget.state[k] != null;
    final picker = _picker[k] ?? PickerColour.of(layer.color);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      physics: const ClampingScrollPhysics(),
      children: [
        SizedBox(
          height: 78,
          child: ListView.separated(
            key: const Key('makeup_kinds'),
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: MakeupKind.values.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) => _KindChip(
              kind: MakeupKind.values[i],
              selected: MakeupKind.values[i] == k,
              applied: widget.state[MakeupKind.values[i]] != null,
              colour: _layer(MakeupKind.values[i]).color,
              onTap: () => widget.onKind(MakeupKind.values[i]),
            ),
          ),
        ),
        const SizedBox(height: 4),
        KidColourPicker(
          key: Key('picker_${k.name}'),
          value: picker,
          current: layer.color,
          swatches: k.quickColors,
          onChanged: (p, c) {
            setState(() => _picker[k] = p);
            _set(layer.copyWith(color: c), sweep: false);
          },
          onCommit: (c) => _set(layer.copyWith(color: c), sweep: true),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: Sizes.minTap,
          child: ListView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            children: [
              for (var s = 0; s < 3; s++) ...[
                _SizeButton(
                  size: s,
                  selected: on && layer.size == s,
                  colour: layer.color,
                  onTap: () => _set(layer.copyWith(size: s), sweep: true),
                ),
                const SizedBox(width: 6),
              ],
              const SizedBox(width: 6),
              for (final st in k.styles) ...[
                _StyleChip(
                  label: _styleLabel(st),
                  selected: on && layer.style == st,
                  onTap: () => _set(layer.copyWith(style: st), sweep: true),
                ),
                const SizedBox(width: 6),
              ],
              const SizedBox(width: 6),
              _OffButton(enabled: on, onTap: () => widget.onRemove(k)),
            ],
          ),
        ),
      ],
    );
  }

  static String _styleLabel(String s) => switch (s) {
    'thin' => 'Thin',
    'wing' => 'Wing',
    'cat' => 'Big wing',
    'kajal' => 'Kajal',
    'natural' => 'Natural',
    'flutter' => 'Flutter',
    'doll' => 'Dolly',
    'soft' => 'Soft',
    'sparkle' => 'Sparkle',
    'bindi' => 'Bindi',
    'corners' => 'Eye gems',
    'cheek' => 'Cheek gems',
    'crown' => 'Gem crown',
    _ => s,
  };
}

class _KindChip extends StatelessWidget {
  const _KindChip({
    required this.kind,
    required this.selected,
    required this.applied,
    required this.colour,
    required this.onTap,
  });

  final MakeupKind kind;
  final bool selected;
  final bool applied;
  final Color colour;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: kind.label,
      child: GestureDetector(
        key: Key('makeup_${kind.name}'),
        onTap: onTap,
        child: SizedBox(
          width: 70,
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 56,
                height: 56,
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? Palette.blushMist : Colors.white,
                  border: Border.all(color: selected ? Palette.rubyPink : Colors.white, width: selected ? 4 : 2),
                  boxShadow: [
                    BoxShadow(
                      color: Palette.amethyst.withValues(alpha: 0.2),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(child: CustomPaint(painter: MakeupIconPainter(kind.name, colour))),
                    if (applied)
                      const Positioned(
                        right: -8,
                        top: -8,
                        child: Icon(Icons.check_circle_rounded, color: Palette.emerald, size: 18),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Text(
                kind.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: selected ? Palette.rubyPink : Palette.plumInk,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SizeButton extends StatelessWidget {
  const _SizeButton({required this.size, required this.selected, required this.colour, required this.onTap});

  final int size;
  final bool selected;
  final Color colour;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dot = [14.0, 22.0, 32.0][size];
    return Semantics(
      button: true,
      selected: selected,
      label: ['Small', 'Medium', 'Bold'][size],
      child: GestureDetector(
        key: Key('makeup_size_$size'),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: Sizes.minTap,
          height: Sizes.minTap,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
            border: Border.all(color: selected ? Palette.rubyPink : const Color(0xFFEBDDF5), width: selected ? 4 : 2),
          ),
          child: Center(
            child: Container(
              width: dot,
              height: dot,
              decoration: BoxDecoration(shape: BoxShape.circle, color: colour),
            ),
          ),
        ),
      ),
    );
  }
}

class _StyleChip extends StatelessWidget {
  const _StyleChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        key: Key('makeup_style_$label'),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: Sizes.minTap,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? Palette.rubyPink : Colors.white,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: selected ? Palette.rubyPink : const Color(0xFFEBDDF5), width: 2),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: selected ? Colors.white : Palette.plumInk,
            ),
          ),
        ),
      ),
    );
  }
}

class _OffButton extends StatelessWidget {
  const _OffButton({required this.enabled, required this.onTap});

  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Take it off',
      child: GestureDetector(
        key: const Key('makeup_off'),
        onTap: enabled ? onTap : null,
        child: Opacity(
          opacity: enabled ? 1 : 0.4,
          child: Container(
            width: Sizes.minTap,
            height: Sizes.minTap,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              border: Border.all(color: const Color(0xFFEBDDF5), width: 2),
            ),
            child: const Icon(Icons.cleaning_services_rounded, color: Palette.plumInk, size: 28),
          ),
        ),
      ),
    );
  }
}

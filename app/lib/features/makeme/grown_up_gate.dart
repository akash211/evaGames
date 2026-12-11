import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';

/// Grown-up gate (ARCHITECTURE 2/9): a sum with written-out numbers that a reader can do and a pre-reader
/// cannot guess. Three choices; a wrong answer makes a new question. Returns true when passed.
Future<bool> showGrownUpGate(BuildContext context, {math.Random? random}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => _Gate(random: random ?? math.Random()),
  );
  return ok ?? false;
}

const _words = [
  'zero',
  'one',
  'two',
  'three',
  'four',
  'five',
  'six',
  'seven',
  'eight',
  'nine',
  'ten',
  'eleven',
  'twelve',
];

class _Gate extends StatefulWidget {
  const _Gate({required this.random});
  final math.Random random;

  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> {
  late int a, b;
  late List<int> options;

  @override
  void initState() {
    super.initState();
    _next();
  }

  void _next() {
    final r = widget.random;
    a = 3 + r.nextInt(6);
    b = 3 + r.nextInt(5);
    final answer = a + b;
    final set = <int>{answer};
    while (set.length < 3) {
      set.add(answer + r.nextInt(7) - 3);
    }
    options = set.toList()..shuffle(r);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: Palette.cloudCream,
    title: const Text(
      'For grown-ups',
      style: TextStyle(fontWeight: FontWeight.w900, color: Palette.plumInk),
    ),
    content: Text(
      'What is ${_words[a]} plus ${_words[b]}?',
      key: const Key('gate_question'),
      style: const TextStyle(fontSize: 20, color: Palette.plumInk),
    ),
    actions: [
      for (final o in options)
        TextButton(
          key: Key('gate_$o'),
          onPressed: () {
            if (o == a + b) {
              Navigator.of(context).pop(true);
            } else {
              setState(_next);
            }
          },
          child: Text('$o', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
        ),
      TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
    ],
  );
}

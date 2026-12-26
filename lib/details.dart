part of 'main.dart';

const _types = [Kind.milk, Kind.wet, Kind.sleep, Kind.food, Kind.medicine];
const _labels = ['Melk', 'Luier', 'Slapen', 'Hapjes', 'Medicijnen'];
String _titleFor(Entry e) => e.info['type'] ?? names[e.kind.index];
Widget? _subtitleFor(Entry e) {
  final lines = [
    if (e.kind == Kind.sleep)
      '${length(e.end!.difference(e.at))} • tot ${clock(e.end!)}',
    if (e.ml > 0)
      e.pickedMl == null
          ? '${e.ml} ml'
          : '${e.ml} ml gegeven · ${e.pickedMl} ml gepakt',
    if (e.description.isNotEmpty) e.description,
  ];
  return lines.isEmpty ? null : Text(lines.join('\n'));
}

class _Draft {
  int wet = 0, dirty = 0;
  String food = 'Groente',
      sleep = 'Dutje',
      item = '',
      quantity = '',
      by = '',
      note = '',
      unit = '';
  bool expanded = false;
  _Draft copy() => _Draft()
    ..expanded = expanded
    ..wet = wet
    ..dirty = dirty
    ..food = food
    ..sleep = sleep
    ..item = item
    ..quantity = quantity
    ..by = by
    ..note = note
    ..unit = unit;

  Kind resolve(Kind k) => k != Kind.wet
      ? k
      : wet > 0
      ? (dirty > 0 ? Kind.both : Kind.wet)
      : (dirty > 0 ? Kind.dirty : Kind.dry);
  String? validate(Kind k) {
    if (k != Kind.food && k != Kind.medicine) return null;
    if (item.trim().isEmpty)
      return k == Kind.food
          ? 'Vul in wat ze gegeten heeft.'
          : 'Vul de naam van het medicijn in.';
    final q = quantity.trim().replaceAll(',', '.');
    if (!RegExp(r'^([0-9]+(\.[0-9]+)?|\.[0-9]+)$').hasMatch(q) ||
        double.parse(q) <= 0)
      return 'Vul een hoeveelheid groter dan nul in.';
    if (unit.isEmpty) return 'Kies de eenheid.';
    if (k == Kind.medicine && by.trim().isEmpty)
      return 'Vul in wie het medicijn heeft gegeven.';
    return null;
  }

  Map<String, String> data(Kind k, {bool waking = false}) => {
    if (note.trim().isNotEmpty) 'note': note.trim(),
    if (k == Kind.wet) ...{'wet': '$wet', 'dirty': '$dirty'},
    if (k == Kind.sleep && !waking) 'type': sleep,
    if (k == Kind.food) 'type': food,
    if (k == Kind.food || k == Kind.medicine) ...{
      'item': item.trim(),
      'quantity': quantity.trim().replaceAll('.', ','),
      'unit': unit,
      if (k == Kind.medicine) 'by': by.trim(),
    },
  };
}

class _Fields extends StatefulWidget {
  final _Draft draft;
  final Kind kind;
  final bool waking;
  _Fields(this.draft, this.kind, {this.waking = false})
    : super(key: ObjectKey(draft));
  @override
  State<_Fields> createState() => _FieldsState();
}

class _FieldsState extends State<_Fields> {
  _Draft get d => widget.draft;
  Widget options(
    List<String> labels,
    String selected,
    ValueChanged<String> choose,
  ) => Wrap(
    spacing: 6,
    children: [
      for (final label in labels)
        ChoiceChip(
          label: Text(label),
          selected: selected == label,
          showCheckmark: false,
          onSelected: (_) => setState(() => choose(label)),
        ),
    ],
  );
  Widget scale(String name, int score, ValueChanged<int> pick) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
      Row(
        children: [
          for (var n = 0; n <= 5; n++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1),
                child: Semantics(
                  label: '$name $n',
                  selected: n == score,
                  child: FilledButton.tonal(
                    key: ValueKey('$name $n'),
                    style: FilledButton.styleFrom(
                      padding: EdgeInsets.zero,
                      backgroundColor: n == score ? green : null,
                      foregroundColor: n == score ? Colors.white : null,
                    ),
                    onPressed: () => setState(() => pick(n)),
                    child: Text('$n'),
                  ),
                ),
              ),
            ),
        ],
      ),
    ],
  );
  Widget field(
    String label,
    String value,
    ValueChanged<String> edit, {
    bool number = false,
    bool note = false,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: TextFormField(
      key: ValueKey(label),
      initialValue: value,
      onChanged: edit,
      maxLength: note
          ? 300
          : number
          ? 16
          : 80,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      textCapitalization: number
          ? TextCapitalization.none
          : TextCapitalization.sentences,
      textInputAction: TextInputAction.done,
      maxLines: note ? 3 : 1,
      minLines: 1,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        counterText: '',
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final k = widget.kind, med = k == Kind.medicine;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (k == Kind.wet) ...[
          const Text('0 = niets · 5 = heel veel'),
          scale('Plas', d.wet, (n) => d.wet = n),
          scale('Poep', d.dirty, (n) => d.dirty = n),
        ],
        if (k == Kind.sleep && !widget.waking)
          options(['Dutje', 'Nachtslaap'], d.sleep, (v) => d.sleep = v),
        if (k == Kind.food)
          options(['Groente', 'Fruit'], d.food, (v) => d.food = v),
        if (med || k == Kind.food) ...[
          field(
            med ? 'Naam medicijn' : 'Wat heeft ze gegeten?',
            d.item,
            (v) => d.item = v,
          ),
          field(
            med ? 'Gegeven dosis' : 'Hoeveelheid',
            d.quantity,
            (v) => d.quantity = v,
            number: true,
          ),
          options(
            med
                ? ['mg', 'ml', 'µg', 'druppels', 'tabletten', 'zetpillen', 'IE']
                : ['g', 'lepels', 'hapjes', 'ml'],
            d.unit,
            (v) => d.unit = v,
          ),
          if (med) field('Gegeven door', d.by, (v) => d.by = v),
        ],
        if (d.expanded)
          field('Opmerking', d.note, (v) => d.note = v, note: true)
        else
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => d.expanded = true),
              child: const Text('+ Opmerking'),
            ),
          ),
      ],
    );
  }
}

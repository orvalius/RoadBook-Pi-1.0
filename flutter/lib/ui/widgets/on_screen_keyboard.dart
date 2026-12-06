/// Teclado en pantalla para la pantalla táctil de la Pi.
///
/// flutter-pi no trae teclado virtual. Este aparece abajo cuando se toca un
/// campo de texto y escribe en el campo que tiene el foco, igual que un
/// teclado físico (que sigue funcionando). La disposición es en español, con
/// ñ y una tecla de tilde: se toca ´ y después la vocal (á é í ó ú).
/// Si el campo es numérico, muestra un teclado numérico.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

const keyboardHeight = 196.0;

const _letters = [
  ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'],
  ['q', 'w', 'e', 'r', 't', 'y', 'u', 'i', 'o', 'p'],
  ['a', 's', 'd', 'f', 'g', 'h', 'j', 'k', 'l', 'ñ'],
  ['z', 'x', 'c', 'v', 'b', 'n', 'm', ',', '.', '-'],
];

const _symbols = [
  ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'],
  ['@', '#', '\$', '%', '&', '*', '(', ')', '"', "'"],
  [':', ';', '!', '?', '¿', '¡', '/', '\\', '+', '='],
  ['_', '<', '>', '[', ']', '{', '}', '°', ',', '.'],
];

const _numeric = [
  ['7', '8', '9'],
  ['4', '5', '6'],
  ['1', '2', '3'],
  ['-', '0', '.'],
];

const _accents = {'a': 'á', 'e': 'é', 'i': 'í', 'o': 'ó', 'u': 'ú', 'A': 'Á', 'E': 'É', 'I': 'Í', 'O': 'Ó', 'U': 'Ú'};

/// El campo de texto que tiene el foco, si hay uno.
EditableTextState? focusedEditable() {
  final ctx = FocusManager.instance.primaryFocus?.context;
  if (ctx == null || !ctx.mounted) return null;
  if (ctx is StatefulElement && ctx.state is EditableTextState) return ctx.state as EditableTextState;
  return ctx.findAncestorStateOfType<EditableTextState>();
}

/// Envuelve la app: muestra el teclado cuando un campo de texto toma el foco
/// y achica el resto de la pantalla (viewInsets) para no tapar el campo.
class OnScreenKeyboardHost extends StatefulWidget {
  const OnScreenKeyboardHost({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  State<OnScreenKeyboardHost> createState() => _OnScreenKeyboardHostState();
}

class _OnScreenKeyboardHostState extends State<OnScreenKeyboardHost> {
  EditableTextState? _target;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onFocus);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocus);
    super.dispose();
  }

  void _onFocus() {
    final t = widget.enabled ? focusedEditable() : null;
    final usable = t != null && !t.widget.readOnly;
    if ((usable ? t : null) != _target && mounted) setState(() => _target = usable ? t : null);
  }

  @override
  Widget build(BuildContext context) {
    final target = _target;
    final visible = target != null && target.mounted;
    final mq = MediaQuery.of(context);
    return Stack(children: [
      MediaQuery(
        data: visible ? mq.copyWith(viewInsets: mq.viewInsets.copyWith(bottom: keyboardHeight)) : mq,
        child: widget.child,
      ),
      if (visible)
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: keyboardHeight,
          child: OnScreenKeyboard(
            key: const Key('teclado'),
            numeric: _isNumeric(target.widget.keyboardType),
            onDone: () => FocusManager.instance.primaryFocus?.unfocus(),
          ),
        ),
    ]);
  }

  static bool _isNumeric(TextInputType t) => t.index == TextInputType.number.index;
}

class OnScreenKeyboard extends StatefulWidget {
  const OnScreenKeyboard({super.key, this.numeric = false, required this.onDone});

  final bool numeric;
  final VoidCallback onDone;

  @override
  State<OnScreenKeyboard> createState() => _OnScreenKeyboardState();
}

class _OnScreenKeyboardState extends State<OnScreenKeyboard> {
  bool _shift = false;
  bool _symbolsMode = false;
  bool _accent = false;

  void _edit(TextEditingValue Function(TextEditingValue v) change) {
    final target = focusedEditable();
    if (target == null) return;
    target.userUpdateTextEditingValue(change(target.textEditingValue), SelectionChangedCause.keyboard);
  }

  void _insert(String s) {
    _edit((v) {
      final sel = v.selection.isValid ? v.selection : TextSelection.collapsed(offset: v.text.length);
      final text = v.text.replaceRange(sel.start, sel.end, s);
      return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: sel.start + s.length));
    });
  }

  void _backspace() {
    _edit((v) {
      final sel = v.selection.isValid ? v.selection : TextSelection.collapsed(offset: v.text.length);
      if (!sel.isCollapsed) {
        return TextEditingValue(
            text: v.text.replaceRange(sel.start, sel.end, ''), selection: TextSelection.collapsed(offset: sel.start));
      }
      if (sel.start == 0) return v;
      // Borra un carácter completo (incluye letras con tilde de dos unidades).
      final before = v.text.substring(0, sel.start).characters;
      final keep = before.skipLast(1).toString();
      return TextEditingValue(
          text: keep + v.text.substring(sel.start), selection: TextSelection.collapsed(offset: keep.length));
    });
  }

  void _letter(String k) {
    var s = _shift ? k.toUpperCase() : k;
    if (_accent) s = _accents[s] ?? s;
    _insert(s);
    setState(() {
      _accent = false;
      _shift = false;
    });
  }

  Widget _key(String label,
      {required VoidCallback onTap, int flex = 2, bool active = false, Key? key, Color? color}) {
    return Expanded(
      flex: flex,
      child: Padding(
        padding: const EdgeInsets.all(2.5),
        child: Material(
          color: active ? RbColors.hot : (color ?? RbColors.box),
          borderRadius: BorderRadius.circular(6),
          child: InkWell(
            key: key ?? Key('tecla-$label'),
            canRequestFocus: false,
            borderRadius: BorderRadius.circular(6),
            onTap: onTap,
            child: Center(
              child: Text(label,
                  style: TextStyle(
                      color: active ? Colors.black : RbColors.ink, fontSize: 18, fontWeight: FontWeight.w500)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(List<Widget> keys) => Expanded(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: keys));

  @override
  Widget build(BuildContext context) {
    final List<Widget> rows;
    if (widget.numeric) {
      rows = [
        for (final r in _numeric) _row([for (final k in r) _key(k, onTap: () => _insert(k))]),
        _row([
          _key(',', onTap: () => _insert(',')),
          _key('⌫', onTap: _backspace, key: const Key('tecla-borrar')),
          _key('Listo', onTap: widget.onDone, color: RbColors.hotDark, key: const Key('tecla-listo')),
        ]),
      ];
    } else {
      final layout = _symbolsMode ? _symbols : _letters;
      String show(String k) => _shift ? k.toUpperCase() : k;
      rows = [
        for (final r in layout) _row([for (final k in r) _key(show(k), onTap: () => _letter(k), key: Key('tecla-$k'))]),
        _row([
          _key('⇧', onTap: () => setState(() => _shift = !_shift), active: _shift, flex: 3),
          _key(_symbolsMode ? 'abc' : '?123',
              onTap: () => setState(() => _symbolsMode = !_symbolsMode), flex: 3, key: const Key('tecla-modo')),
          _key('´', onTap: () => setState(() => _accent = !_accent), active: _accent, key: const Key('tecla-tilde')),
          _key('espacio', onTap: () => _insert(' '), flex: 8, key: const Key('tecla-espacio')),
          _key('⌫', onTap: _backspace, flex: 3, key: const Key('tecla-borrar')),
          _key('Listo', onTap: widget.onDone, flex: 3, color: RbColors.hotDark, key: const Key('tecla-listo')),
        ]),
      ];
    }
    return ExcludeFocus(
      child: Container(
        color: RbColors.bg,
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: widget.numeric ? 360 : 800),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
          ),
        ),
      ),
    );
  }
}

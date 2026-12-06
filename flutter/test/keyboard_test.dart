import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roadbook_pi/ui/widgets/on_screen_keyboard.dart';

Widget app({bool enabled = true, required TextEditingController text, TextEditingController? number}) =>
    MaterialApp(
      builder: (context, child) => OnScreenKeyboardHost(enabled: enabled, child: child!),
      home: Scaffold(
        body: Column(children: [
          TextField(key: const Key('texto'), controller: text),
          if (number != null)
            TextField(key: const Key('numero'), controller: number, keyboardType: TextInputType.number),
          const Spacer(),
          const Text('abajo'),
        ]),
      ),
    );

Future<void> tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pump();
}

void main() {

  testWidgets('aparece al tocar un campo y escribe con tildes, ñ y mayúsculas', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 480));
    final text = TextEditingController();
    await tester.pumpWidget(app(text: text));
    expect(find.byKey(const Key('teclado')), findsNothing);
    await tester.tap(find.byKey(const Key('texto')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('teclado')), findsOneWidget);

    await tap(tester, 'tecla-⇧');
    for (final k in ['c', 'a', 'b', 'a', 'l']) {
      await tap(tester, 'tecla-$k');
    }
    await tap(tester, 'tecla-tilde');
    await tap(tester, 'tecla-e');
    await tap(tester, 'tecla-n');
    await tap(tester, 'tecla-espacio');
    await tap(tester, 'tecla-ñ');
    expect(text.text, 'Cabalén ñ');
    await tap(tester, 'tecla-borrar');
    await tap(tester, 'tecla-borrar');
    expect(text.text, 'Cabalén');
    await tap(tester, 'tecla-borrar');
    expect(text.text, 'Cabalé');
    await tap(tester, 'tecla-modo');
    await tap(tester, 'tecla-?');
    expect(text.text, 'Cabalé?');

    // El resto de la pantalla se achica: lo de abajo queda sobre el teclado.
    expect(tester.getBottomLeft(find.text('abajo')).dy, lessThanOrEqualTo(480 - keyboardHeight));

    await tap(tester, 'tecla-listo');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('teclado')), findsNothing);
  });

  testWidgets('campo numérico: teclado numérico que inserta en el cursor', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 480));
    final number = TextEditingController(text: '-31.4');
    await tester.pumpWidget(app(text: TextEditingController(), number: number));
    await tester.tap(find.byKey(const Key('numero')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tecla-q')), findsNothing);
    number.selection = const TextSelection.collapsed(offset: 5);
    await tap(tester, 'tecla-2');
    await tap(tester, 'tecla-5');
    expect(number.text, '-31.425');
  });

  testWidgets('desactivado no aparece (teclado USB)', (tester) async {
    await tester.pumpWidget(app(enabled: false, text: TextEditingController()));
    await tester.tap(find.byKey(const Key('texto')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('teclado')), findsNothing);
  });
}

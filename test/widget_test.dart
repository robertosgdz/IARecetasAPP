import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:recipe_notes_app/features/recipes/presentation/providers/recipe_providers.dart';
import 'package:recipe_notes_app/main.dart';

void main() {
  testWidgets('Carga inicial muestra la pantalla Mis Recetas sin errores', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          filteredRecipesProvider.overrideWith((ref) => Stream.value([])),
          collectionsProvider.overrideWith((ref) => Stream.value([])),
        ],
        child: const MyApp(),
      ),
    );

    // Esperar al renderizado completo
    await tester.pumpAndSettle();

    // Comprobar que el título de la barra superior está presente
    expect(find.text('Mis Recetas'), findsOneWidget);
  });
}

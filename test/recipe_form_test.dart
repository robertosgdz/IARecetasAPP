import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_notes_app/features/recipes/data/database/app_database.dart';
import 'package:recipe_notes_app/features/recipes/presentation/providers/recipe_providers.dart';
import 'package:recipe_notes_app/features/recipes/presentation/widgets/collapsible_fab.dart';
import 'package:recipe_notes_app/main.dart';

void main() {
  testWidgets('El botón se pliega con una transición, no de golpe', (tester) async {
    Widget app(bool extended) => MaterialApp(
          home: Scaffold(
            floatingActionButton: CollapsibleFab(
              extended: extended,
              icon: const Icon(Icons.add),
              label: 'Nueva receta',
              tooltip: 'Nueva receta',
              onPressed: () {},
            ),
          ),
        );
    double width() => tester.getSize(find.byType(FloatingActionButton)).width;

    await tester.pumpWidget(app(true));
    await tester.pumpAndSettle();
    final full = width();
    await tester.pumpWidget(app(false));
    await tester.pump(const Duration(milliseconds: 150));
    final middle = width();
    await tester.pumpAndSettle();
    expect(width(), 56);
    expect(middle, inExclusiveRange(56, full));
  });

  group('Formulario de receta', () {
    late AppDatabase db;

    Future<void> openForm(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 4200);
      tester.view.devicePixelRatio = 2.6;
      addTearDown(tester.view.reset);
      db = AppDatabase(NativeDatabase.memory());
      await tester.pumpWidget(ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: const MyApp(),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Nueva receta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Escribirla yo'));
      await tester.pumpAndSettle();
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      await db.close();
    }

    Finder field(String label) => find.widgetWithText(TextFormField, label);

    testWidgets('Guarda la receta completa y la abre', (tester) async {
      await openForm(tester);

      await tester.tap(find.text('Guardar receta'));
      await tester.pumpAndSettle();
      expect(find.text('Escribe un nombre'), findsOneWidget);

      await tester.enterText(field('Nombre de la receta *'), ' Gazpacho ');
      await tester.enterText(field('Ingrediente 1'), 'Tomate');
      await tester.enterText(field('Cantidad'), '1 kg');
      await tester.tap(find.text('Añadir ingrediente'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Ingrediente 2'), 'Sal');
      await tester.enterText(field('Paso 1'), 'Triturar 2 minutos');
      await tester.tap(find.text('Añadir paso'));
      await tester.pumpAndSettle(); // El paso 2 queda vacío y no se guarda
      await tester.tap(find.text('Guardar receta'));
      await tester.pumpAndSettle();

      await tester.pumpAndSettle(); // La receta se lee tras cerrar el formulario
      expect(find.text('Revisa los campos marcados en rojo.'), findsNothing);
      expect(find.text('Iniciar Modo Cocina (Paso a paso)'), findsOneWidget);
      final recipe = (await db.select(db.recipeNotesTable).get()).single;
      expect(recipe.title, 'Gazpacho');
      expect(recipe.prepTime, isNull);
      expect(jsonDecode(recipe.stepsJson), ['Triturar 2 minutos']);
      final ingredients = await db.select(db.ingredientsTable).get();
      expect(ingredients.map((i) => '${i.name}: ${i.quantity}'),
          ['Tomate: 1 kg', 'Sal: Cantidad no especificada']);
      final shopping = await db.select(db.shoppingItemsTable).get();
      expect(shopping.map((i) => i.name), ['Tomate', 'Sal']);
      await close(tester);
    });

    testWidgets('Avisa antes de descartar lo escrito', (tester) async {
      await openForm(tester);
      await tester.enterText(field('Nombre de la receta *'), 'Gazpacho');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('¿Descartar la receta?'), findsOneWidget);

      await tester.tap(find.text('Seguir editando'));
      await tester.pumpAndSettle();
      expect(find.text('Gazpacho'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Descartar'));
      await tester.pumpAndSettle();
      expect(find.text('Mis Recetas'), findsOneWidget);
      expect(await db.select(db.recipeNotesTable).get(), isEmpty);
      await close(tester);
    });
  });
}

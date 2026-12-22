import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_notes_app/features/recipes/data/database/app_database.dart';
import 'package:recipe_notes_app/features/recipes/data/models/recipe_dto.dart';
import 'package:recipe_notes_app/features/recipes/domain/recipe_text.dart';
import 'package:recipe_notes_app/features/recipes/presentation/providers/recipe_providers.dart';
import 'package:recipe_notes_app/features/recipes/presentation/screens/recipe_detail_screen.dart';
import 'package:recipe_notes_app/features/recipes/presentation/widgets/recipe_thumbnail.dart';
import 'package:recipe_notes_app/main.dart';

RecipeNotesTableData _recipe(String id, String title, {String? time, List<String> steps = const []}) =>
    RecipeNotesTableData(
      id: id,
      title: title,
      prepTime: time,
      stepsJson: jsonEncode(steps),
      createdAt: DateTime(2026),
    );

void main() {
  test('El tiempo sin especificar se limpia', () {
    for (final raw in [null, '', ' ', 'null', 'No especificado', 'Cantidad no especificada']) {
      expect(cleanPrepTime(raw), isNull, reason: '$raw');
    }
    expect(cleanPrepTime(' 30 minutos '), '30 minutos');
    expect(RecipeDto.fromJson({'title': 'x', 'prep_time': 'Cantidad no especificada'}).prepTime, isNull);
    expect(RecipeDto.fromJson({'title': 'x', 'prep_time': 30}).prepTime, '30');
  });

  test('Más platos de pasta tienen su icono', () {
    for (final title in ['Fettuccinis cremosos', 'Dan Dan Noodles', 'Ensalada Templada de Ñoquis']) {
      expect(detectFoodEmoji(title), '🍝', reason: title);
    }
    expect(detectFoodEmoji('Curry verde de salmón'), '🐟');
  });

  test('La búsqueda ignora acentos y mira los ingredientes', () {
    bool match(String q) => matchesRecipeSearch(q, 'Risotto cremoso', ['Calabaza', 'Jamón']);
    expect(match('RISOTTO'), isTrue);
    expect(match('jamon'), isTrue);
    expect(match('calabaza  risotto'), isTrue);
    expect(match('calabaza atún'), isFalse);
  });

  testWidgets('El buscador filtra la lista y atrás lo cierra', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        filteredRecipesProvider.overrideWith((ref) => Stream.value([
              _recipe('1', 'Risotto', time: 'Cantidad no especificada'),
              _recipe('2', 'Lentejas'),
            ])),
        collectionsProvider.overrideWith((ref) => Stream.value([])),
        ingredientNamesProvider.overrideWith((ref) => Stream.value({'1': ['Calabaza']})),
      ],
      child: const MyApp(),
    ));
    await tester.pumpAndSettle();
    expect(find.text(unspecifiedTime), findsNWidgets(2));

    await tester.tap(find.byTooltip('Buscar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'calabaza');
    await tester.pumpAndSettle();
    expect(find.text('Risotto'), findsOneWidget);
    expect(find.text('Lentejas'), findsNothing);

    await tester.enterText(find.byType(TextField), 'sushi');
    await tester.pumpAndSettle();
    expect(find.text('No hay recetas con "sushi"'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Mis Recetas'), findsOneWidget);
    expect(find.text('Lentejas'), findsOneWidget);
  });

  group('Edición en la base de datos', () {
    late AppDatabase db;
    late String id;
    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      id = await db.saveRecipeDtoAtomic(RecipeDto(
        title: 'Sopa',
        shoppingList: ['Ajo'],
        ingredients: [
          RecipeIngredientDto(name: 'Ajo', quantity: '1'),
          RecipeIngredientDto(name: 'Agua', quantity: '1 l'),
        ],
        steps: ['A', 'B', 'C'],
      ));
    });
    tearDown(() => db.close());

    test('Cambiar pasos no altera el resto', () async {
      await db.editSteps(id, (s) => s.insert(0, s.removeAt(2)));
      await db.editSteps(id, (s) => s[1] = 'A2');
      final recipe = await db.watchRecipeById(id).first;
      expect(jsonDecode(recipe!.stepsJson), ['C', 'A2', 'B']);
      expect(recipe.title, 'Sopa');
      expect((await db.watchIngredientNames().first)[id], ['Ajo', 'Agua']);
    });

    test('Borrar y deshacer recupera ingrediente y artículo', () async {
      final ingredient = (await db.select(db.ingredientsTable).get()).first;
      await db.deleteIngredient(ingredient.id);
      expect((await db.watchIngredientNames().first)[id], ['Agua']);
      await db.restoreIngredient(ingredient);
      expect((await db.watchIngredientNames().first)[id], ['Ajo', 'Agua']);

      final item = (await db.watchShoppingItems(id).first).single;
      await db.toggleShoppingItem(item.id, true);
      final bought = (await db.watchShoppingItems(id).first).single;
      await db.deleteShoppingItem(item.id);
      expect(await db.watchShoppingItems(id).first, isEmpty);
      await db.restoreShoppingItem(bought);
      expect((await db.watchShoppingItems(id).first).single.isBought, isTrue);
    });
  });

  testWidgets('Desde el detalle se edita, borra y recupera un paso', (tester) async {
    tester.view.physicalSize = const Size(1080, 3200);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    final id = await db.saveRecipeDtoAtomic(RecipeDto(
      title: 'Sopa',
      shoppingList: [],
      ingredients: [RecipeIngredientDto(name: 'Ajo', quantity: 'Cantidad no especificada')],
      steps: ['Primero', 'Segundo'],
    ));
    final recipe = (await db.select(db.recipeNotesTable).get()).single;

    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: MaterialApp(home: RecipeDetailScreen(recipe: recipe)),
    ));
    await tester.pumpAndSettle();
    expect(find.text('+ Añadir tiempo'), findsOneWidget);

    await tester.tap(find.byTooltip('Opciones del paso 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Cambiado');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Cambiado'), findsOneWidget);

    await tester.tap(find.byTooltip('Opciones del paso 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    expect(find.text('Cambiado'), findsNothing);

    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();
    final saved = (await db.select(db.recipeNotesTable).get()).single;
    expect(saved.id, id);
    expect(jsonDecode(saved.stepsJson), ['Cambiado', 'Segundo']);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await db.close();
  });
}

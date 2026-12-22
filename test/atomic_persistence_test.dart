import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_notes_app/features/recipes/data/database/app_database.dart';
import 'package:recipe_notes_app/features/recipes/data/models/recipe_dto.dart';
import 'package:recipe_notes_app/features/video_importer/data/thumbnail_service.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  group('Paso 10.3.1: Persistencia atómica con Drift', () {
    test('Crear una receta guarda nota, ingredientes y compra', () async {
      final dto = RecipeDto(
        title: 'Tortilla de patatas',
        prepTime: '25 min',
        shoppingList: ['Patatas', 'Huevos', 'Cebolla'],
        ingredients: [
          RecipeIngredientDto(name: 'Patatas', quantity: '500g'),
          RecipeIngredientDto(name: 'Huevos', quantity: '4 unidades'),
        ],
        steps: ['Pelar patatas', 'Batir huevos', 'Cuajar en sartén'],
      );

      final recipeId = await db.saveRecipeDtoAtomic(dto);

      final recipes = await (db.select(db.recipeNotesTable)..where((t) => t.id.equals(recipeId))).get();
      final shopping = await (db.select(db.shoppingItemsTable)..where((t) => t.recipeId.equals(recipeId))).get();
      final ingredients = await (db.select(db.ingredientsTable)..where((t) => t.recipeId.equals(recipeId))).get();

      expect(recipes.length, 1);
      expect(recipes.first.title, 'Tortilla de patatas');
      expect(shopping.length, 3);
      expect(shopping.map((e) => e.name), containsAll(['Patatas', 'Huevos', 'Cebolla']));
      expect(shopping.every((e) => e.isBought == false), isTrue);
      expect(ingredients.length, 2);
    });

    test('Un error durante una escritura posterior a la nota revierte todo el guardado (Rollback)', () async {
      // Instalamos un trigger en la base en memoria que falla al insertar en la tabla de compra
      await db.customStatement(
        "CREATE TRIGGER abort_shopping_insert BEFORE INSERT ON shopping_items_table "
        "BEGIN SELECT RAISE(ABORT, 'Simulated failure in shopping items'); END;",
      );

      final dto = RecipeDto(
        title: 'Receta que debe fallar',
        prepTime: '10 min',
        shoppingList: ['Ingrediente 1'],
        ingredients: [RecipeIngredientDto(name: 'Ingrediente 1', quantity: '100g')],
        steps: ['Paso 1'],
      );

      // La ejecución debe lanzar una excepción debido al trigger
      expect(() => db.saveRecipeDtoAtomic(dto), throwsA(anything));

      // Verificamos que la nota principal NO se guardó (rollback total)
      final allRecipes = await db.select(db.recipeNotesTable).get();
      final allShopping = await db.select(db.shoppingItemsTable).get();
      final allIngredients = await db.select(db.ingredientsTable).get();

      expect(allRecipes, isEmpty);
      expect(allShopping, isEmpty);
      expect(allIngredients, isEmpty);
    });

    test('Editar conserva las casillas de compra no modificadas e IDs', () async {
      final dto = RecipeDto(
        title: 'Pasta al pesto',
        prepTime: '15 min',
        shoppingList: ['Pasta', 'Albahaca', 'Parmesano'],
        ingredients: [RecipeIngredientDto(name: 'Pasta', quantity: '300g')],
        steps: ['Cocer pasta', 'Mezclar con pesto'],
      );

      final recipeId = await db.saveRecipeDtoAtomic(dto);

      // Marcamos 'Pasta' y 'Albahaca' como comprados
      final initialItems = await (db.select(db.shoppingItemsTable)..where((t) => t.recipeId.equals(recipeId))).get();
      final pastaItem = initialItems.firstWhere((e) => e.name == 'Pasta');
      final albahacaItem = initialItems.firstWhere((e) => e.name == 'Albahaca');

      await db.toggleShoppingItem(pastaItem.id, true);
      await db.toggleShoppingItem(albahacaItem.id, true);

      // Editamos la receta: cambiamos título, quitamos 'Parmesano', conservamos 'Pasta' y 'Albahaca', y agregamos 'Piñones'
      await db.updateRecipeAtomic(
        recipeId: recipeId,
        newTitle: 'Pasta al pesto genovés',
        newShoppingList: ['Pasta', 'Albahaca', 'Piñones'],
      );

      final updatedRecipe = await (db.select(db.recipeNotesTable)..where((t) => t.id.equals(recipeId))).getSingle();
      final updatedShopping = await (db.select(db.shoppingItemsTable)..where((t) => t.recipeId.equals(recipeId))).get();

      expect(updatedRecipe.title, 'Pasta al pesto genovés');
      expect(updatedShopping.length, 3);

      final updatedPasta = updatedShopping.firstWhere((e) => e.name == 'Pasta');
      final updatedAlbahaca = updatedShopping.firstWhere((e) => e.name == 'Albahaca');
      final updatedPinones = updatedShopping.firstWhere((e) => e.name == 'Piñones');

      // 'Pasta' y 'Albahaca' conservan su ID y su estado isBought == true
      expect(updatedPasta.id, pastaItem.id);
      expect(updatedPasta.isBought, isTrue);

      expect(updatedAlbahaca.id, albahacaItem.id);
      expect(updatedAlbahaca.isBought, isTrue);

      // 'Piñones' es nuevo con isBought == false
      expect(updatedPinones.isBought, isFalse);

      // 'Parmesano' fue eliminado
      expect(updatedShopping.any((e) => e.name == 'Parmesano'), isFalse);
    });

    test('Una edición fallida conserva íntegra la versión anterior (Rollback en update)', () async {
      final dto = RecipeDto(
        title: 'Título Original',
        prepTime: '20 min',
        shoppingList: ['Producto 1'],
        ingredients: [RecipeIngredientDto(name: 'Ingrediente 1', quantity: '50g')],
        steps: ['Paso original'],
      );

      final recipeId = await db.saveRecipeDtoAtomic(dto);

      // Instalamos un trigger para provocar fallo durante la edición al modificar ingredientes
      await db.customStatement(
        "CREATE TRIGGER abort_ingredient_insert BEFORE INSERT ON ingredients_table "
        "BEGIN SELECT RAISE(ABORT, 'Simulated failure during edit'); END;",
      );

      // Intentamos editar título e ingredientes
      expect(
        () => db.updateRecipeAtomic(
          recipeId: recipeId,
          newTitle: 'Título Nuevo Modificado',
          newIngredients: [(name: 'Nuevo Ingrediente', quantity: '100g')],
        ),
        throwsA(anything),
      );

      // Verificamos que el título sigue siendo el original (no se quedó cambiado a medias)
      final recipe = await (db.select(db.recipeNotesTable)..where((t) => t.id.equals(recipeId))).getSingle();
      final ingredients = await (db.select(db.ingredientsTable)..where((t) => t.recipeId.equals(recipeId))).get();

      expect(recipe.title, 'Título Original');
      expect(ingredients.length, 1);
      expect(ingredients.first.name, 'Ingrediente 1');
    });

    test('Guardar múltiples recetas de forma atómica (YouTube multi-receta)', () async {
      final recipes = [
        RecipeDto(
          title: 'Receta 1',
          shoppingList: ['Ing 1'],
          ingredients: [RecipeIngredientDto(name: 'Ing 1', quantity: '100g')],
          steps: ['Paso 1'],
        ),
        RecipeDto(
          title: 'Receta 2',
          shoppingList: ['Ing 2'],
          ingredients: [RecipeIngredientDto(name: 'Ing 2', quantity: '200g')],
          steps: ['Paso 2'],
        ),
      ];

      final ids = await db.saveRecipesListAtomic(recipes);
      expect(ids.length, 2);

      final allRecipes = await db.select(db.recipeNotesTable).get();
      expect(allRecipes.length, 2);
    });
  });

  group('Colecciones ("Cajas") de recetas y persistencia', () {
    test('Crear caja guarda nombre y colorHex', () async {
      final colId = await db.createCollection('Postres', '0xFFE65100');
      final collections = await db.watchAllCollections().first;

      expect(collections.length, 1);
      expect(collections.first.id, colId);
      expect(collections.first.name, 'Postres');
      expect(collections.first.colorHex, '0xFFE65100');
    });

    test('Guardar receta asignada a una caja guarda el collectionId', () async {
      final colId = await db.createCollection('Italiana', '0xFF2E7D32');

      final dto = RecipeDto(
        title: 'Pizza Margarita',
        prepTime: '20 min',
        shoppingList: ['Masa', 'Tomate', 'Mozzarella'],
        ingredients: [RecipeIngredientDto(name: 'Mozzarella', quantity: '200g')],
        steps: ['Hornear'],
      );

      final recipeId = await db.saveRecipeDtoAtomic(dto, collectionId: colId);

      final recipe = await (db.select(db.recipeNotesTable)..where((t) => t.id.equals(recipeId))).getSingle();
      expect(recipe.collectionId, colId);
    });

    test('Actualizar nombre y color de una caja', () async {
      final colId = await db.createCollection('Rápidas', '0xFF1565C0');

      await db.updateCollection(colId, name: 'Cenas Rápidas', colorHex: '0xFFC2185B');

      final collections = await db.watchAllCollections().first;
      final updated = collections.firstWhere((c) => c.id == colId);

      expect(updated.name, 'Cenas Rápidas');
      expect(updated.colorHex, '0xFFC2185B');
    });

    test('Asignar y desasignar receta a una caja', () async {
      final colId = await db.createCollection('Vegano', '0xFF00796B');
      final dto = RecipeDto(
        title: 'Ensalada Verde',
        shoppingList: ['Lechuga'],
        ingredients: [RecipeIngredientDto(name: 'Lechuga', quantity: '1 ud')],
        steps: ['Mezclar'],
      );

      final recipeId = await db.saveRecipeDtoAtomic(dto);
      var recipe = await (db.select(db.recipeNotesTable)..where((t) => t.id.equals(recipeId))).getSingle();
      expect(recipe.collectionId, isNull);

      // Asignar
      await db.assignRecipeToCollection(recipeId, colId);
      recipe = await (db.select(db.recipeNotesTable)..where((t) => t.id.equals(recipeId))).getSingle();
      expect(recipe.collectionId, colId);

      // Desasignar
      await db.assignRecipeToCollection(recipeId, null);
      recipe = await (db.select(db.recipeNotesTable)..where((t) => t.id.equals(recipeId))).getSingle();
      expect(recipe.collectionId, isNull);
    });

    test('Filtrar recetas por colección devuelve solo las de dicha caja', () async {
      final colId = await db.createCollection('Desayunos', '0xFFFFA000');

      final r1 = RecipeDto(title: 'Tostadas', shoppingList: ['Pan'], ingredients: [], steps: []);
      final r2 = RecipeDto(title: 'Hamburguesa', shoppingList: ['Carne'], ingredients: [], steps: []);

      await db.saveRecipeDtoAtomic(r1, collectionId: colId);
      await db.saveRecipeDtoAtomic(r2); // sin caja

      final all = await db.watchRecipesByCollection(null).first;
      final filtered = await db.watchRecipesByCollection(colId).first;

      expect(all.length, 2);
      expect(filtered.length, 1);
      expect(filtered.first.title, 'Tostadas');
    });

    test('Eliminar una caja NO borra las recetas: quedan con collectionId = null', () async {
      final colId = await db.createCollection('Caja Temporal', '0xFF455A64');

      final dto = RecipeDto(
        title: 'Receta a conservar',
        shoppingList: ['Agua'],
        ingredients: [],
        steps: ['Hervir'],
      );

      final recipeId = await db.saveRecipeDtoAtomic(dto, collectionId: colId);

      // Borramos la colección
      await db.deleteCollection(colId);

      // Verificamos que la colección ya no existe
      final collections = await db.watchAllCollections().first;
      expect(collections.any((c) => c.id == colId), isFalse);

      // Verificamos que la receta sigue viva, con collectionId = null
      final recipe = await (db.select(db.recipeNotesTable)..where((t) => t.id.equals(recipeId))).getSingle();
      expect(recipe.title, 'Receta a conservar');
      expect(recipe.collectionId, isNull);
    });

    test('Guardar lista de recetas asignadas a una caja (YouTube)', () async {
      final colId = await db.createCollection('Batch Cooking', '0xFF7B1FA2');

      final recipes = [
        RecipeDto(title: 'Plato 1', shoppingList: [], ingredients: [], steps: []),
        RecipeDto(title: 'Plato 2', shoppingList: [], ingredients: [], steps: []),
      ];

      final ids = await db.saveRecipesListAtomic(recipes, collectionId: colId);
      expect(ids.length, 2);

      final filtered = await db.watchRecipesByCollection(colId).first;
      expect(filtered.length, 2);
      expect(filtered.every((r) => r.collectionId == colId), isTrue);
    });
  });

  group('Miniaturas (Thumbnails) de recetas y extracción', () {
    test('Extracción de miniatura de YouTube en diferentes formatos de URL', () {
      // Formato estándar watch?v=
      final thumb1 = ThumbnailService.extractYouTubeThumbnail('https://www.youtube.com/watch?v=dQw4w9WgXcQ');
      expect(thumb1, 'https://img.youtube.com/vi/dQw4w9WgXcQ/hqdefault.jpg');

      // Formato acortado youtu.be
      final thumb2 = ThumbnailService.extractYouTubeThumbnail('https://youtu.be/dQw4w9WgXcQ?si=abcdef');
      expect(thumb2, 'https://img.youtube.com/vi/dQw4w9WgXcQ/hqdefault.jpg');

      // Formato YouTube Shorts
      final thumb3 = ThumbnailService.extractYouTubeThumbnail('https://www.youtube.com/shorts/5nv3ny4SX80');
      expect(thumb3, 'https://img.youtube.com/vi/5nv3ny4SX80/hqdefault.jpg');

      // URL no válida devuelve null
      final thumb4 = ThumbnailService.extractYouTubeThumbnail('https://example.com/video');
      expect(thumb4, isNull);
    });

    test('Guardar receta con imageUrl persiste y recupera la URL de imagen', () async {
      final dto = RecipeDto(
        title: 'Tacos al pastor',
        shoppingList: ['Carne', 'Piña'],
        ingredients: [RecipeIngredientDto(name: 'Carne', quantity: '500g')],
        steps: ['Marinar', 'Cocinar'],
        imageUrl: 'https://img.youtube.com/vi/abc123xyz/hqdefault.jpg',
      );

      final recipeId = await db.saveRecipeDtoAtomic(dto);
      final recipe = await (db.select(db.recipeNotesTable)..where((t) => t.id.equals(recipeId))).getSingle();

      expect(recipe.imageUrl, 'https://img.youtube.com/vi/abc123xyz/hqdefault.jpg');
    });

    test('Guardar lista de recetas con defaultImageUrl (YouTube batch)', () async {
      final recipes = [
        RecipeDto(title: 'Receta 1', shoppingList: [], ingredients: [], steps: []),
        RecipeDto(title: 'Receta 2', shoppingList: [], ingredients: [], steps: []),
      ];

      final ytThumb = 'https://img.youtube.com/vi/batchTest/hqdefault.jpg';
      final ids = await db.saveRecipesListAtomic(recipes, defaultImageUrl: ytThumb);

      final saved = await db.select(db.recipeNotesTable).get();
      final batchSaved = saved.where((r) => ids.contains(r.id)).toList();

      expect(batchSaved.length, 2);
      expect(batchSaved.every((r) => r.imageUrl == ytThumb), isTrue);
    });
  });
}

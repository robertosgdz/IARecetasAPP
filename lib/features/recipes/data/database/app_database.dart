import 'dart:convert';
import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../models/recipe_dto.dart';

part 'app_database.g.dart';

// Tabla de colecciones ("Cajas" con nombre y color personalizado)
class CollectionsTable extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get colorHex => text()(); // Ej: '0xFFFF5722'
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// Tabla principal: Ficha de la receta
class RecipeNotesTable extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get prepTime => text().nullable()();
  TextColumn get stepsJson => text()(); // Lista de pasos serializada
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get collectionId => text().nullable().references(CollectionsTable, #id, onDelete: KeyAction.setNull)();
  TextColumn get imageUrl => text().nullable()(); // URL remota (YouTube) o ruta local (frame de vídeo)

  @override
  Set<Column> get primaryKey => {id};
}

// Tabla de ingredientes detallados (para cocinar)
class IngredientsTable extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get recipeId => text().references(RecipeNotesTable, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();
  TextColumn get quantity => text()();
}

// Tabla de lista de la compra (artículos interactivos con checkbox)
class ShoppingItemsTable extends Table {
  TextColumn get id => text()();
  TextColumn get recipeId => text().references(RecipeNotesTable, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();
  BoolColumn get isBought => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(tables: [CollectionsTable, RecipeNotesTable, IngredientsTable, ShoppingItemsTable])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      beforeOpen: (details) async {
        await customStatement('PRAGMA foreign_keys = ON');
      },
      onUpgrade: (m, from, to) async {
        if (from < 2) {
          await m.createTable(collectionsTable);
          await m.addColumn(recipeNotesTable, recipeNotesTable.collectionId);
        }
        if (from < 3) {
          await m.addColumn(recipeNotesTable, recipeNotesTable.imageUrl);
        }
      },
    );
  }

  /// Guarda de forma atómica una receta completa desde un RecipeDto.
  Future<String> saveRecipeDtoAtomic(
    RecipeDto recipeDto, {
    String? id,
    String? collectionId,
    String? imageUrl,
  }) async {
    final recipeId = id ?? const Uuid().v4();
    final effectiveImage = imageUrl ?? recipeDto.imageUrl;
    await transaction(() async {
      await into(recipeNotesTable).insert(
        RecipeNotesTableCompanion.insert(
          id: recipeId,
          title: recipeDto.title,
          prepTime: Value(recipeDto.prepTime),
          stepsJson: jsonEncode(recipeDto.steps),
          createdAt: DateTime.now(),
          collectionId: Value(collectionId),
          imageUrl: Value(effectiveImage),
        ),
      );

      for (final item in recipeDto.shoppingList) {
        await into(shoppingItemsTable).insert(
          ShoppingItemsTableCompanion.insert(
            id: const Uuid().v4(),
            recipeId: recipeId,
            name: item,
            isBought: const Value(false),
          ),
        );
      }

      for (final ing in recipeDto.ingredients) {
        await into(ingredientsTable).insert(
          IngredientsTableCompanion.insert(
            recipeId: recipeId,
            name: ing.name,
            quantity: ing.quantity,
          ),
        );
      }
    });
    return recipeId;
  }

  /// Guarda de forma atómica una lista de recetas (por ejemplo procedentes de un vídeo con varios platos).
  Future<List<String>> saveRecipesListAtomic(
    List<RecipeDto> recipes, {
    String? collectionId,
    String? defaultImageUrl,
  }) async {
    final ids = <String>[];
    await transaction(() async {
      for (final recipe in recipes) {
        final recipeId = const Uuid().v4();
        final effectiveImage = recipe.imageUrl ?? defaultImageUrl;
        await into(recipeNotesTable).insert(
          RecipeNotesTableCompanion.insert(
            id: recipeId,
            title: recipe.title,
            prepTime: Value(recipe.prepTime),
            stepsJson: jsonEncode(recipe.steps),
            createdAt: DateTime.now(),
            collectionId: Value(collectionId),
            imageUrl: Value(effectiveImage),
          ),
        );

        for (final item in recipe.shoppingList) {
          await into(shoppingItemsTable).insert(
            ShoppingItemsTableCompanion.insert(
              id: const Uuid().v4(),
              recipeId: recipeId,
              name: item,
              isBought: const Value(false),
            ),
          );
        }

        for (final ing in recipe.ingredients) {
          await into(ingredientsTable).insert(
            IngredientsTableCompanion.insert(
              recipeId: recipeId,
              name: ing.name,
              quantity: ing.quantity,
            ),
          );
        }
        ids.add(recipeId);
      }
    });
    return ids;
  }

  /// Actualiza de forma atómica una receta y sus listas relacionadas,
  /// conservando los IDs y el estado isBought de los artículos de compra existentes.
  Future<void> updateRecipeAtomic({
    required String recipeId,
    String? newTitle,
    String? newPrepTime,
    List<String>? newSteps,
    List<({String name, String quantity})>? newIngredients,
    List<String>? newShoppingList,
    Value<String?>? newCollectionId,
    Value<String?>? newImageUrl,
  }) async {
    await transaction(() async {
      // 1. Actualizar ficha principal si hay cambios
      if (newTitle != null ||
          newPrepTime != null ||
          newSteps != null ||
          newCollectionId != null ||
          newImageUrl != null) {
        await (update(recipeNotesTable)..where((t) => t.id.equals(recipeId))).write(
          RecipeNotesTableCompanion(
            title: newTitle != null ? Value(newTitle) : const Value.absent(),
            prepTime: newPrepTime != null ? Value(newPrepTime) : const Value.absent(),
            stepsJson: newSteps != null ? Value(jsonEncode(newSteps)) : const Value.absent(),
            collectionId: newCollectionId ?? const Value.absent(),
            imageUrl: newImageUrl ?? const Value.absent(),
          ),
        );
      }

      // 2. Sincronizar ingredientes si se proporcionan
      if (newIngredients != null) {
        await (delete(ingredientsTable)..where((t) => t.recipeId.equals(recipeId))).go();
        for (final ing in newIngredients) {
          await into(ingredientsTable).insert(
            IngredientsTableCompanion.insert(
              recipeId: recipeId,
              name: ing.name,
              quantity: ing.quantity,
            ),
          );
        }
      }

      // 3. Sincronizar lista de la compra conservando IDs e isBought
      if (newShoppingList != null) {
        final existingItems = await (select(shoppingItemsTable)
              ..where((t) => t.recipeId.equals(recipeId)))
            .get();

        final existingByName = <String, ShoppingItemsTableData>{};
        for (final item in existingItems) {
          existingByName[item.name.toLowerCase().trim()] = item;
        }

        final newNormalized = newShoppingList.map((e) => e.toLowerCase().trim()).toSet();

        // Eliminar los que ya no están en la lista
        for (final item in existingItems) {
          if (!newNormalized.contains(item.name.toLowerCase().trim())) {
            await (delete(shoppingItemsTable)..where((t) => t.id.equals(item.id))).go();
          }
        }

        // Añadir solo los nuevos
        for (final name in newShoppingList) {
          final normalized = name.toLowerCase().trim();
          if (!existingByName.containsKey(normalized)) {
            await into(shoppingItemsTable).insert(
              ShoppingItemsTableCompanion.insert(
                id: const Uuid().v4(),
                recipeId: recipeId,
                name: name,
                isBought: const Value(false),
              ),
            );
          }
        }
      }
    });
  }

  // Stream para listar todas las recetas reactivamente
  Stream<List<RecipeNotesTableData>> watchAllRecipes() {
    return (select(recipeNotesTable)
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  // Stream para listar todas las colecciones ("Cajas")
  Stream<List<CollectionsTableData>> watchAllCollections() {
    return (select(collectionsTable)
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .watch();
  }

  // Crear una nueva colección
  Future<String> createCollection(String name, String colorHex) async {
    final id = const Uuid().v4();
    await into(collectionsTable).insert(
      CollectionsTableCompanion.insert(
        id: id,
        name: name,
        colorHex: colorHex,
        createdAt: DateTime.now(),
      ),
    );
    return id;
  }

  // Actualizar nombre o color de una colección
  Future<void> updateCollection(String id, {String? name, String? colorHex}) async {
    await (update(collectionsTable)..where((t) => t.id.equals(id))).write(
      CollectionsTableCompanion(
        name: name != null ? Value(name) : const Value.absent(),
        colorHex: colorHex != null ? Value(colorHex) : const Value.absent(),
      ),
    );
  }

  // Eliminar una colección (las recetas asignadas quedarán con collectionId = null)
  Future<int> deleteCollection(String id) async {
    return (delete(collectionsTable)..where((t) => t.id.equals(id))).go();
  }

  // Asignar o desasignar una receta a una colección
  Future<void> assignRecipeToCollection(String recipeId, String? collectionId) async {
    await (update(recipeNotesTable)..where((t) => t.id.equals(recipeId))).write(
      RecipeNotesTableCompanion(
        collectionId: Value(collectionId),
      ),
    );
  }

  // Filtrar recetas por colección (si collectionId es null, devuelve todas)
  Stream<List<RecipeNotesTableData>> watchRecipesByCollection(String? collectionId) {
    if (collectionId == null) {
      return watchAllRecipes();
    }
    return (select(recipeNotesTable)
          ..where((t) => t.collectionId.equals(collectionId))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  // Observar una receta específica reactivamente
  Stream<RecipeNotesTableData?> watchRecipeById(String recipeId) {
    return (select(recipeNotesTable)..where((t) => t.id.equals(recipeId)))
        .watchSingleOrNull();
  }

  // Stream para obtener los items de la compra de una receta específica
  Stream<List<ShoppingItemsTableData>> watchShoppingItems(String recipeId) {
    return (select(shoppingItemsTable)..where((t) => t.recipeId.equals(recipeId))).watch();
  }

  // Alternar el estado de un checkbox en la lista de la compra
  Future<void> toggleShoppingItem(String itemId, bool isBought) {
    return (update(shoppingItemsTable)..where((t) => t.id.equals(itemId))).write(
      ShoppingItemsTableCompanion(isBought: Value(isBought)),
    );
  }

  // Elimina una receta completa (Drift borra ingredientes y compra en cascada)
  Future<int> deleteRecipe(String recipeId) {
    return (delete(recipeNotesTable)..where((t) => t.id.equals(recipeId))).go();
  }

  // Modifica los pasos partiendo siempre de los que hay guardados
  Future<void> editSteps(String recipeId, void Function(List<String> steps) edit) {
    return transaction(() async {
      final recipe = await (select(recipeNotesTable)..where((t) => t.id.equals(recipeId)))
          .getSingleOrNull();
      if (recipe == null) return;
      final steps = [
        for (final step in jsonDecode(recipe.stepsJson) as List<dynamic>) step.toString(),
      ];
      edit(steps);
      await updateRecipeAtomic(recipeId: recipeId, newSteps: steps);
    });
  }

  Future<void> deleteIngredient(int id) =>
      (delete(ingredientsTable)..where((t) => t.id.equals(id))).go();

  Future<void> restoreIngredient(IngredientsTableData ingredient) =>
      into(ingredientsTable).insert(ingredient);

  Future<void> deleteShoppingItem(String id) =>
      (delete(shoppingItemsTable)..where((t) => t.id.equals(id))).go();

  Future<void> restoreShoppingItem(ShoppingItemsTableData item) =>
      into(shoppingItemsTable).insert(item);

  // Nombres de ingredientes de cada receta, para el buscador
  Stream<Map<String, List<String>>> watchIngredientNames() {
    return select(ingredientsTable).watch().map((rows) {
      final names = <String, List<String>>{};
      for (final row in rows) {
        (names[row.recipeId] ??= []).add(row.name);
      }
      return names;
    });
  }

  // Imagen actual de una receta (null si no tiene o si la receta no existe)
  Future<String?> getRecipeImageUrl(String recipeId) async {
    final recipe = await (select(recipeNotesTable)..where((t) => t.id.equals(recipeId)))
        .getSingleOrNull();
    return recipe?.imageUrl;
  }

  // Indica si alguna receta sigue usando esa imagen
  Future<bool> isImageUsed(String imageUrl) async {
    final rows = await (select(recipeNotesTable)
          ..where((t) => t.imageUrl.equals(imageUrl))
          ..limit(1))
        .get();
    return rows.isNotEmpty;
  }

  // Permite añadir un producto manual a la lista de la compra
  Future<int> addShoppingItem(String recipeId, String name) {
    return into(shoppingItemsTable).insert(
      ShoppingItemsTableCompanion.insert(
        id: const Uuid().v4(),
        recipeId: recipeId,
        name: name,
        isBought: const Value(false),
      ),
    );
  }

  // Actualizar título de la receta
  Future<void> updateRecipeTitle(String recipeId, String newTitle) {
    return (update(recipeNotesTable)..where((t) => t.id.equals(recipeId))).write(
      RecipeNotesTableCompanion(title: Value(newTitle)),
    );
  }

  // Actualizar un ingrediente existente
  Future<void> updateIngredient(int ingredientId, String newName, String newQuantity) {
    return (update(ingredientsTable)..where((t) => t.id.equals(ingredientId))).write(
      IngredientsTableCompanion(
        name: Value(newName),
        quantity: Value(newQuantity),
      ),
    );
  }

  // Añadir un nuevo ingrediente manual
  Future<void> addIngredient(String recipeId, String name, String quantity) {
    return into(ingredientsTable).insert(
      IngredientsTableCompanion.insert(
        recipeId: recipeId,
        name: name,
        quantity: quantity,
      ),
    );
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'recipes.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}

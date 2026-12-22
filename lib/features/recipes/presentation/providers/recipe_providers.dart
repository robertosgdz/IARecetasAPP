import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/database/app_database.dart';
import '../../domain/recipe_text.dart';

// Instancia única de la base de datos
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(() => db.close());
  return db;
});

// Stream de todas las recetas para la pantalla de inicio
final recipeListProvider = StreamProvider<List<RecipeNotesTableData>>((ref) {
  final db = ref.watch(databaseProvider);
  return db.watchAllRecipes();
});

// Stream de todas las colecciones ("Cajas")
final collectionsProvider = StreamProvider<List<CollectionsTableData>>((ref) {
  final db = ref.watch(databaseProvider);
  return db.watchAllCollections();
});

// Gestor de la colección seleccionada para el filtro (null = "Todas")
class SelectedCollectionNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? id) => state = id;
}

final selectedCollectionIdProvider =
    NotifierProvider<SelectedCollectionNotifier, String?>(SelectedCollectionNotifier.new);

// Stream de recetas filtradas por la colección seleccionada
final filteredRecipesProvider = StreamProvider<List<RecipeNotesTableData>>((ref) {
  final db = ref.watch(databaseProvider);
  final selectedId = ref.watch(selectedCollectionIdProvider);
  return db.watchRecipesByCollection(selectedId);
});

// Texto del buscador (vacío = sin búsqueda)
class SearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void set(String query) => state = query;
}

final searchQueryProvider =
    NotifierProvider<SearchQueryNotifier, String>(SearchQueryNotifier.new);

final ingredientNamesProvider = StreamProvider<Map<String, List<String>>>((ref) {
  return ref.watch(databaseProvider).watchIngredientNames();
});

// Recetas de la caja seleccionada que coinciden con la búsqueda
final visibleRecipesProvider = Provider<AsyncValue<List<RecipeNotesTableData>>>((ref) {
  final recipes = ref.watch(filteredRecipesProvider);
  final query = ref.watch(searchQueryProvider).trim();
  if (query.isEmpty) return recipes;

  final ingredients = ref.watch(ingredientNamesProvider).value ?? const {};
  return recipes.whenData((list) => [
        for (final recipe in list)
          if (matchesRecipeSearch(query, recipe.title, ingredients[recipe.id] ?? const [])) recipe,
      ]);
});

// Observar una receta específica por ID reactivamente
final recipeByIdProvider =
    StreamProvider.family<RecipeNotesTableData?, String>((ref, recipeId) {
  final db = ref.watch(databaseProvider);
  return db.watchRecipeById(recipeId);
});

// Stream de la lista de la compra de una receta específica
final shoppingListProvider =
    StreamProvider.family<List<ShoppingItemsTableData>, String>((ref, recipeId) {
  final db = ref.watch(databaseProvider);
  return db.watchShoppingItems(recipeId);
});

// Stream de los ingredientes detallados de una receta específica
final ingredientsProvider =
    StreamProvider.family<List<IngredientsTableData>, String>((ref, recipeId) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.ingredientsTable)
        ..where((t) => t.recipeId.equals(recipeId)))
      .watch();
});

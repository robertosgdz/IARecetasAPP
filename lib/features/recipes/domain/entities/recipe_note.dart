class ShoppingItem {
  final String id;
  final String name;
  final bool isBought;

  const ShoppingItem({
    required this.id,
    required this.name,
    this.isBought = false,
  });

  ShoppingItem copyWith({bool? isBought}) {
    return ShoppingItem(
      id: id,
      name: name,
      isBought: isBought ?? this.isBought,
    );
  }
}

class RecipeIngredient {
  final String name;
  final String quantity; // Ej: "200 ml", "2 cucharadas", "al gusto"

  const RecipeIngredient({
    required this.name,
    required this.quantity,
  });
}

class RecipeNote {
  final String id;
  final String title;
  final String? prepTime;
  final List<ShoppingItem> shoppingList;
  final List<RecipeIngredient> ingredients;
  final List<String> steps;
  final DateTime createdAt;

  const RecipeNote({
    required this.id,
    required this.title,
    this.prepTime,
    required this.shoppingList,
    required this.ingredients,
    required this.steps,
    required this.createdAt,
  });
}

import '../../domain/recipe_text.dart';

class RecipeIngredientDto {
  final String name;
  final String quantity;

  RecipeIngredientDto({required this.name, required this.quantity});

  factory RecipeIngredientDto.fromJson(Map<String, dynamic> json) {
    return RecipeIngredientDto(
      name: json['name'] as String? ?? 'Ingrediente no especificado',
      quantity: json['quantity'] as String? ?? 'Cantidad no especificada',
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'quantity': quantity,
      };
}

class RecipeDto {
  final String title;
  final String? prepTime;
  final List<String> shoppingList;
  final List<RecipeIngredientDto> ingredients;
  final List<String> steps;
  final String? imageUrl;

  RecipeDto({
    required this.title,
    this.prepTime,
    required this.shoppingList,
    required this.ingredients,
    required this.steps,
    this.imageUrl,
  });

  RecipeDto copyWith({
    String? title,
    String? prepTime,
    List<String>? shoppingList,
    List<RecipeIngredientDto>? ingredients,
    List<String>? steps,
    String? imageUrl,
  }) {
    return RecipeDto(
      title: title ?? this.title,
      prepTime: prepTime ?? this.prepTime,
      shoppingList: shoppingList ?? this.shoppingList,
      ingredients: ingredients ?? this.ingredients,
      steps: steps ?? this.steps,
      imageUrl: imageUrl ?? this.imageUrl,
    );
  }

  factory RecipeDto.fromJson(Map<String, dynamic> json) {
    // Si Gemini devuelve el objeto anidado dentro de "recipe", usamos ese mapa interno
    final data = (json['recipe'] is Map<String, dynamic>)
        ? json['recipe'] as Map<String, dynamic>
        : json;

    return RecipeDto(
      // Acepta "title" o "name" indistintamente
      title: data['title'] as String? ??
          data['name'] as String? ??
          'Receta sin título',
      prepTime: cleanPrepTime((data['prep_time'] ?? data['cook_time'])?.toString()),
      shoppingList: (data['shopping_list'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      ingredients: (data['ingredients'] as List<dynamic>?)
              ?.map((e) => RecipeIngredientDto.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      steps: (data['steps'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
    );
  }

  /// Deserializa tolerando tanto una receta individual como un array o un objeto con lista de recetas {"recipes": [...]}
  static List<RecipeDto> fromJsonListOrMap(dynamic json) {
    if (json is List) {
      return json
          .whereType<Map<String, dynamic>>()
          .map(RecipeDto.fromJson)
          .toList();
    }
    if (json is Map<String, dynamic>) {
      if (json['recipes'] is List) {
        return (json['recipes'] as List)
            .whereType<Map<String, dynamic>>()
            .map(RecipeDto.fromJson)
            .toList();
      }
      return [RecipeDto.fromJson(json)];
    }
    return [];
  }

  Map<String, dynamic> toJson() => {
        'title': title,
        'prep_time': prepTime,
        'shopping_list': shoppingList,
        'ingredients': ingredients.map((e) => e.toJson()).toList(),
        'steps': steps,
      };
}

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/database/app_database.dart';
import '../../data/services/recipe_image_service.dart';
import '../../domain/recipe_text.dart';
import '../providers/recipe_providers.dart';
import '../widgets/collection_dialogs.dart';
import '../widgets/recipe_thumbnail.dart';
import 'cooking_mode_screen.dart';

class RecipeDetailScreen extends ConsumerStatefulWidget {
  final RecipeNotesTableData recipe;

  const RecipeDetailScreen({super.key, required this.recipe});

  @override
  ConsumerState<RecipeDetailScreen> createState() => _RecipeDetailScreenState();
}

class _RecipeDetailScreenState extends ConsumerState<RecipeDetailScreen> {
  late String _currentTitle;

  @override
  void initState() {
    super.initState();
    _currentTitle = widget.recipe.title;
  }

  // Comparte la lista de la compra en formato texto plano
  Future<void> _shareShoppingList(List<ShoppingItemsTableData> items) async {
    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No hay ingredientes para compartir.')),
      );
      return;
    }

    final buffer = StringBuffer();
    buffer.writeln('🛒 Lista de la compra: $_currentTitle');
    buffer.writeln('--------------------------------');
    for (final item in items) {
      final check = item.isBought ? '✅' : '⬜';
      buffer.writeln('$check ${item.name}');
    }

    await SharePlus.instance.share(
      ShareParams(text: buffer.toString()),
    );
  }

  // Diálogo para borrar la receta
  Future<void> _confirmDeleteRecipe() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Eliminar receta?'),
        content: Text('Se borrará permanentemente "$_currentTitle".'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final db = ref.read(databaseProvider);
      await RecipeImageService.deleteRecipeWithPhoto(db, widget.recipe.id);
      if (mounted) {
        Navigator.pop(context); // Vuelve a la lista principal
      }
    }
  }

  // Diálogo para editar el título
  void _showEditTitleDialog() {
    final controller = TextEditingController(text: _currentTitle);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Editar título'),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              final text = controller.text.trim();
              if (text.isNotEmpty) {
                setState(() => _currentTitle = text);
                ref.read(databaseProvider).updateRecipeTitle(widget.recipe.id, text);
              }
              Navigator.pop(ctx);
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
  }

  /// Pide un texto. Devuelve null si se cancela.
  Future<String?> _askText({
    required String title,
    required String action,
    String initial = '',
    String? hint,
    bool multiline = false,
    bool allowEmpty = false,
  }) {
    final controller = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: multiline ? 3 : 1,
          maxLines: multiline ? 8 : 1,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: hint, border: const OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              final text = controller.text.trim();
              if (text.isNotEmpty || allowEmpty) Navigator.pop(ctx, text);
            },
            child: Text(action),
          ),
        ],
      ),
    );
  }

  void _showUndo(String message, Future<void> Function() undo) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          persist: false,
          action: SnackBarAction(label: 'Deshacer', onPressed: undo),
        ),
      );
  }

  Future<void> _editPrepTime(String? current) async {
    final db = ref.read(databaseProvider);
    final text = await _askText(
      title: 'Tiempo de preparación',
      action: 'Guardar',
      initial: current ?? '',
      hint: 'Ej: 30 minutos',
      allowEmpty: true,
    );
    if (text != null) {
      await db.updateRecipeAtomic(recipeId: widget.recipe.id, newPrepTime: text);
    }
  }

  Future<void> _addStep() async {
    final db = ref.read(databaseProvider);
    final text = await _askText(title: 'Nuevo paso', action: 'Añadir', multiline: true);
    if (text != null) await db.editSteps(widget.recipe.id, (steps) => steps.add(text));
  }

  Future<void> _onStepAction(String action, int index, String current) async {
    final db = ref.read(databaseProvider);
    final id = widget.recipe.id;
    switch (action) {
      case 'edit':
        final text = await _askText(
          title: 'Editar paso ${index + 1}',
          action: 'Guardar',
          initial: current,
          multiline: true,
        );
        if (text != null) await db.editSteps(id, (steps) => steps[index] = text);
      case 'up':
        await db.editSteps(id, (steps) => steps.insert(index - 1, steps.removeAt(index)));
      case 'down':
        await db.editSteps(id, (steps) => steps.insert(index + 1, steps.removeAt(index)));
      case 'delete':
        await db.editSteps(id, (steps) => steps.removeAt(index));
        _showUndo('Paso eliminado', () {
          return db.editSteps(id, (steps) => steps.insert(index.clamp(0, steps.length), current));
        });
    }
  }

  Future<void> _deleteIngredient(IngredientsTableData ing) async {
    final db = ref.read(databaseProvider);
    await db.deleteIngredient(ing.id);
    _showUndo('"${ing.name}" eliminado', () => db.restoreIngredient(ing));
  }

  Future<void> _deleteShoppingItem(ShoppingItemsTableData item) async {
    final db = ref.read(databaseProvider);
    await db.deleteShoppingItem(item.id);
    _showUndo('"${item.name}" eliminado', () => db.restoreShoppingItem(item));
  }

  // Diálogo para editar un ingrediente existente
  void _showEditIngredientDialog(IngredientsTableData ing) {
    final nameController = TextEditingController(text: ing.name);
    final qtyController = TextEditingController(text: ing.quantity);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Editar ingrediente'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameController, decoration: const InputDecoration(labelText: 'Nombre')),
            TextField(controller: qtyController, decoration: const InputDecoration(labelText: 'Cantidad')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              final name = nameController.text.trim();
              final quantity = qtyController.text.trim();
              if (name.isEmpty) return;
              ref.read(databaseProvider).updateIngredient(
                    ing.id,
                    name,
                    quantity.isEmpty ? 'Cantidad no especificada' : quantity,
                  );
              Navigator.pop(ctx);
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
  }

  // Diálogo para añadir un nuevo ingrediente detallado
  void _showAddIngredientDialog() {
    final nameController = TextEditingController();
    final qtyController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nuevo ingrediente'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameController, decoration: const InputDecoration(labelText: 'Nombre')),
            TextField(controller: qtyController, decoration: const InputDecoration(labelText: 'Cantidad')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              if (nameController.text.trim().isNotEmpty) {
                ref.read(databaseProvider).addIngredient(
                      widget.recipe.id,
                      nameController.text.trim(),
                      qtyController.text.trim().isEmpty ? 'Cantidad no especificada' : qtyController.text.trim(),
                    );
              }
              Navigator.pop(ctx);
            },
            child: const Text('Añadir'),
          ),
        ],
      ),
    );
  }

  // Diálogo para añadir un artículo extra a la compra
  Future<void> _showAddItemDialog() async {
    final controller = TextEditingController();
    final added = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Añadir a la compra'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Ej: Papel de horno, sal, leche...',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                Navigator.pop(ctx, controller.text.trim());
              }
            },
            child: const Text('Añadir'),
          ),
        ],
      ),
    );

    if (added != null && added.isNotEmpty) {
      final db = ref.read(databaseProvider);
      await db.addShoppingItem(widget.recipe.id, added);
    }
  }

  // Despliega el menú inferior para cambiar o hacer foto del plato
  Future<void> _showChangePhotoSheet(RecipeNotesTableData currentRecipe) async {
    final db = ref.read(databaseProvider);
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Foto de tu plato',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.deepOrange.shade50,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.camera_alt, color: Colors.deepOrange),
                  ),
                  title: const Text('Hacer foto con la cámara', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('Fotografía tu plato recién cocinado'),
                  onTap: () async {
                    Navigator.pop(ctx);
                    final newPath = await RecipeImageService.pickAndSaveRecipePhoto(
                      recipeId: currentRecipe.id,
                      source: ImageSource.camera,
                    );
                    if (newPath != null) {
                      await RecipeImageService.replaceRecipePhoto(db, currentRecipe.id, newPath);
                    }
                  },
                ),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.photo_library, color: Colors.blue),
                  ),
                  title: const Text('Elegir de la galería', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('Selecciona una imagen guardada en tu móvil'),
                  onTap: () async {
                    Navigator.pop(ctx);
                    final newPath = await RecipeImageService.pickAndSaveRecipePhoto(
                      recipeId: currentRecipe.id,
                      source: ImageSource.gallery,
                    );
                    if (newPath != null) {
                      await RecipeImageService.replaceRecipePhoto(db, currentRecipe.id, newPath);
                    }
                  },
                ),
                if (currentRecipe.imageUrl != null) ...[
                  const Divider(),
                  ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.delete_outline, color: Colors.red),
                    ),
                    title: const Text('Quitar foto personalizada',
                        style: TextStyle(color: Colors.red, fontWeight: FontWeight.w600)),
                    subtitle: const Text('Volver a la portada estilizada con icono'),
                    onTap: () async {
                      Navigator.pop(ctx);
                      await RecipeImageService.replaceRecipePhoto(db, currentRecipe.id, null);
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final recipeAsync = ref.watch(recipeByIdProvider(widget.recipe.id));
    final currentRecipe = recipeAsync.value ?? widget.recipe;
    final List<dynamic> steps = jsonDecode(currentRecipe.stepsJson);
    final prepTime = cleanPrepTime(currentRecipe.prepTime);
    final shoppingAsync = ref.watch(shoppingListProvider(widget.recipe.id));
    final ingredientsAsync = ref.watch(ingredientsProvider(widget.recipe.id));
    final collectionsAsync = ref.watch(collectionsProvider);
    final collections = collectionsAsync.value ?? [];
    final assignedCol = currentRecipe.collectionId != null
        ? collections.where((c) => c.id == currentRecipe.collectionId).firstOrNull
        : null;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: InkWell(
            onTap: _showEditTitleDialog,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: Text(_currentTitle, overflow: TextOverflow.ellipsis)),
                const SizedBox(width: 6),
                const Icon(Icons.edit, size: 18),
              ],
            ),
          ),
          actions: [
            // Botón Modo Cocina
            IconButton(
              tooltip: 'Modo Cocina',
              icon: const Icon(Icons.soup_kitchen),
              onPressed: () {
                final ingredientsList = ingredientsAsync.value ?? [];
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CookingModeScreen(
                      recipe: currentRecipe,
                      steps: steps.map((e) => e.toString()).toList(),
                      ingredients: ingredientsList,
                    ),
                  ),
                );
              },
            ),
            // Botón asignar a caja
            IconButton(
              tooltip: 'Asignar a caja',
              icon: const Icon(Icons.folder_outlined),
              onPressed: () {
                showAssignRecipeCollectionDialog(
                  context,
                  ref,
                  recipeId: currentRecipe.id,
                  currentCollectionId: currentRecipe.collectionId,
                  collections: collections,
                );
              },
            ),
            // Botón compartir lista
            IconButton(
              tooltip: 'Compartir lista de la compra',
              icon: const Icon(Icons.share),
              onPressed: () {
                final currentItems = shoppingAsync.value ?? [];
                _shareShoppingList(currentItems);
              },
            ),
            // Botón borrar receta
            IconButton(
              tooltip: 'Eliminar receta',
              icon: const Icon(Icons.delete_outline),
              onPressed: _confirmDeleteRecipe,
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.menu_book), text: 'Preparación'),
              Tab(icon: Icon(Icons.shopping_cart), text: 'Lista Compra'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            // Pestaña 1: Ingredientes detallados y Pasos
            ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), // Hueco para el botón
              children: [
                // Portada estilizada con gradiente + icono de plato, o foto personalizada del usuario
                RecipeThumbnail(
                  imageUrl: currentRecipe.imageUrl,
                  recipeTitle: currentRecipe.title,
                  width: double.infinity,
                  height: 180,
                  isBanner: true,
                  borderRadius: BorderRadius.circular(16),
                  fallbackColor: assignedCol != null
                      ? parseCollectionColor(assignedCol.colorHex)
                      : Colors.deepOrange,
                  onChangePhoto: () => _showChangePhotoSheet(currentRecipe),
                ),
                const SizedBox(height: 16),

                // Cabecera: Tiempo estimado y Caja asignada
                Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => _editPrepTime(prepTime),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.timer_outlined, size: 20, color: Colors.grey),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    prepTime ?? '+ Añadir tiempo',
                                    style: const TextStyle(fontWeight: FontWeight.w500),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Chip interactivo para la caja asignada
                    InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () {
                        showAssignRecipeCollectionDialog(
                          context,
                          ref,
                          recipeId: currentRecipe.id,
                          currentCollectionId: currentRecipe.collectionId,
                          collections: collections,
                        );
                      },
                      child: assignedCol != null
                          ? Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: parseCollectionColor(assignedCol.colorHex)
                                    .withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: parseCollectionColor(assignedCol.colorHex),
                                  width: 1,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: parseCollectionColor(assignedCol.colorHex),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    assignedCol.name,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: parseCollectionColor(assignedCol.colorHex),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.arrow_drop_down,
                                    size: 16,
                                    color: parseCollectionColor(assignedCol.colorHex),
                                  ),
                                ],
                              ),
                            )
                          : Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: Colors.grey.shade300),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.folder_open, size: 14, color: Colors.grey),
                                  SizedBox(width: 4),
                                  Text(
                                    '+ Añadir a caja',
                                    style: TextStyle(fontSize: 12, color: Colors.black87),
                                  ),
                                ],
                              ),
                            ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text(
                        'Ingredientes',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      tooltip: 'Añadir ingrediente',
                      onPressed: _showAddIngredientDialog,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ingredientsAsync.when(
                  data: (items) => Column(
                    children: items
                        .map(
                          (ing) => ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.circle, size: 8),
                            title: Text(ing.name),
                            subtitle: Text(
                              ing.quantity,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.edit, size: 18),
                                  tooltip: 'Editar ingrediente',
                                  onPressed: () => _showEditIngredientDialog(ing),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, size: 18),
                                  tooltip: 'Eliminar ingrediente',
                                  onPressed: () => _deleteIngredient(ing),
                                ),
                              ],
                            ),
                          ),
                        )
                        .toList(),
                  ),
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Text('Error: $e'),
                ),
                const Divider(height: 32),
                if (steps.isNotEmpty) ...[
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.deepOrange,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () {
                      final ingredientsList = ingredientsAsync.value ?? [];
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => CookingModeScreen(
                            recipe: currentRecipe,
                            steps: steps.map((e) => e.toString()).toList(),
                            ingredients: ingredientsList,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.soup_kitchen),
                    label: const Text(
                      'Iniciar Modo Cocina (Paso a paso)',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text(
                        'Guía de Preparación',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      tooltip: 'Añadir paso',
                      onPressed: _addStep,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ...steps.asMap().entries.map(
                      (entry) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CircleAvatar(
                              radius: 12,
                              child: Text(
                                '${entry.key + 1}',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                entry.value.toString(),
                                style: const TextStyle(fontSize: 15),
                              ),
                            ),
                            PopupMenuButton<String>(
                              icon: const Icon(Icons.more_vert, size: 20),
                              tooltip: 'Opciones del paso ${entry.key + 1}',
                              onSelected: (action) =>
                                  _onStepAction(action, entry.key, entry.value.toString()),
                              itemBuilder: (_) => [
                                const PopupMenuItem(value: 'edit', child: Text('Editar')),
                                if (entry.key > 0)
                                  const PopupMenuItem(value: 'up', child: Text('Mover arriba')),
                                if (entry.key < steps.length - 1)
                                  const PopupMenuItem(value: 'down', child: Text('Mover abajo')),
                                const PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Eliminar', style: TextStyle(color: Colors.red)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
            ),

            // Pestaña 2: Lista de la compra interactiva
            shoppingAsync.when(
              data: (items) {
                if (items.isEmpty) {
                  return const Center(
                    child: Text('No hay artículos en la lista de la compra.'),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.only(bottom: 96),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return CheckboxListTile(
                      controlAffinity: ListTileControlAffinity.leading,
                      secondary: IconButton(
                        icon: const Icon(Icons.delete_outline, size: 20),
                        tooltip: 'Eliminar artículo',
                        onPressed: () => _deleteShoppingItem(item),
                      ),
                      value: item.isBought,
                      title: Text(
                        item.name,
                        style: TextStyle(
                          decoration:
                              item.isBought ? TextDecoration.lineThrough : null,
                          color: item.isBought ? Colors.grey : null,
                        ),
                      ),
                      onChanged: (bool? val) {
                        if (val != null) {
                          ref
                              .read(databaseProvider)
                              .toggleShoppingItem(item.id, val);
                        }
                      },
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Error: $e')),
            ),
          ],
        ),
        // Botón flotante para añadir productos rápidos a la compra
        floatingActionButton: FloatingActionButton(
          onPressed: _showAddItemDialog,
          tooltip: 'Añadir artículo a la compra',
          child: const Icon(Icons.add_shopping_cart),
        ),
      ),
    );
  }
}

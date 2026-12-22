import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/database/app_database.dart';
import '../providers/recipe_providers.dart';

const List<Color> collectionColorsPalette = [
  Color(0xFFE65100), // Naranja Intenso
  Color(0xFF2E7D32), // Verde Bosque
  Color(0xFF1565C0), // Azul Marino
  Color(0xFF7B1FA2), // Púrpura
  Color(0xFFC2185B), // Frambuesa
  Color(0xFFFFA000), // Ámbar / Mostaza
  Color(0xFF00796B), // Verde Azulado (Teal)
  Color(0xFF6D4C41), // Café / Marrón Cálido
  Color(0xFF303F9F), // Índigo
  Color(0xFF455A64), // Pizarra
];

Color parseCollectionColor(String? hexString) {
  if (hexString == null || hexString.isEmpty) {
    return Colors.deepOrange;
  }
  try {
    return Color(int.parse(hexString));
  } catch (_) {
    return Colors.deepOrange;
  }
}

Future<void> showCreateOrEditCollectionDialog(
  BuildContext context,
  WidgetRef ref, {
  CollectionsTableData? collectionToEdit,
}) async {
  final isEditing = collectionToEdit != null;
  final nameController = TextEditingController(text: collectionToEdit?.name ?? '');
  Color selectedColor = isEditing
      ? parseCollectionColor(collectionToEdit.colorHex)
      : collectionColorsPalette.first;

  await showDialog<void>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (context, setState) {
          return AlertDialog(
            title: Row(
              children: [
                Icon(
                  isEditing ? Icons.edit_note : Icons.folder_special,
                  color: selectedColor,
                ),
                const SizedBox(width: 8),
                Text(isEditing ? 'Editar Caja' : 'Nueva Caja'),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: nameController,
                    autofocus: true,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Nombre de la caja',
                      hintText: 'Ej: Postres, Cenas rápidas, Pasta...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Color representativo:',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: collectionColorsPalette.map((color) {
                      final isSelected = selectedColor.toARGB32() == color.toARGB32();
                      return GestureDetector(
                        onTap: () {
                          setState(() {
                            selectedColor = color;
                          });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isSelected ? Colors.black87 : Colors.transparent,
                              width: isSelected ? 3 : 1,
                            ),
                            boxShadow: isSelected
                                ? [
                                    BoxShadow(
                                      color: color.withValues(alpha: 0.4),
                                      blurRadius: 6,
                                      spreadRadius: 2,
                                    ),
                                  ]
                                : null,
                          ),
                          child: isSelected
                              ? const Icon(Icons.check, color: Colors.white, size: 20)
                              : null,
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: selectedColor),
                onPressed: () async {
                  final name = nameController.text.trim();
                  if (name.isEmpty) return;

                  final db = ref.read(databaseProvider);
                  final colorHex = '0x${selectedColor.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';

                  if (isEditing) {
                    await db.updateCollection(
                      collectionToEdit.id,
                      name: name,
                      colorHex: colorHex,
                    );
                  } else {
                    await db.createCollection(name, colorHex);
                  }
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                  }
                },
                child: Text(isEditing ? 'Guardar' : 'Crear'),
              ),
            ],
          );
        },
      );
    },
  );
}

Future<void> showDeleteCollectionDialog(
  BuildContext context,
  WidgetRef ref,
  CollectionsTableData collection,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.delete_outline, color: Colors.red),
          const SizedBox(width: 8),
          const Text('¿Eliminar caja?'),
        ],
      ),
      content: Text(
        'Se eliminará la caja "${collection.name}".\n\n'
        'Las recetas que contiene no se borrarán; simplemente quedarán sin caja asignada.',
      ),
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

  if (confirmed == true) {
    // Si la colección que se está borrando es la actualmente filtrada, deseleccionarla
    if (ref.read(selectedCollectionIdProvider) == collection.id) {
      ref.read(selectedCollectionIdProvider.notifier).select(null);
    }
    await ref.read(databaseProvider).deleteCollection(collection.id);
  }
}

Future<void> showAssignRecipeCollectionDialog(
  BuildContext context,
  WidgetRef ref, {
  required String recipeId,
  required String? currentCollectionId,
  required List<CollectionsTableData> collections,
}) async {
  await showModalBottomSheet(
    context: context,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(
                  'Asignar a una caja',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
              ListTile(
                leading: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.grey),
                  ),
                  child: const Icon(Icons.clear, size: 18, color: Colors.grey),
                ),
                title: const Text('Sin caja'),
                trailing: currentCollectionId == null
                    ? const Icon(Icons.check, color: Colors.green)
                    : null,
                onTap: () async {
                  Navigator.pop(ctx);
                  await ref.read(databaseProvider).assignRecipeToCollection(recipeId, null);
                },
              ),
              const Divider(),
              if (collections.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      const Text(
                        'Aún no has creado ninguna caja.',
                        style: TextStyle(color: Colors.grey),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.add),
                        label: const Text('Crear nueva caja'),
                        onPressed: () {
                          Navigator.pop(ctx);
                          showCreateOrEditCollectionDialog(context, ref);
                        },
                      ),
                    ],
                  ),
                )
              else
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: collections.length,
                    itemBuilder: (context, index) {
                      final col = collections[index];
                      final colColor = parseCollectionColor(col.colorHex);
                      final isSelected = col.id == currentCollectionId;

                      return ListTile(
                        leading: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: colColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        title: Text(col.name, style: const TextStyle(fontWeight: FontWeight.w500)),
                        trailing: isSelected
                            ? Icon(Icons.check, color: colColor)
                            : null,
                        onTap: () async {
                          Navigator.pop(ctx);
                          await ref.read(databaseProvider).assignRecipeToCollection(recipeId, col.id);
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

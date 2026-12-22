import 'dart:io';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../database/app_database.dart';

class RecipeImageService {
  static final ImagePicker _picker = ImagePicker();

  /// Abre la cámara o la galería para que el usuario elija/haga una foto de su plato.
  /// La imagen se guarda en el almacenamiento persistente de la app en alta calidad.
  static Future<String?> pickAndSaveRecipePhoto({
    required String recipeId,
    required ImageSource source,
  }) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );

      if (picked == null) return null;

      final appDir = await getApplicationDocumentsDirectory();
      final photosDir = Directory(p.join(appDir.path, 'recipe_photos'));
      if (!await photosDir.exists()) {
        await photosDir.create(recursive: true);
      }

      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final extension = p.extension(picked.path).isEmpty ? '.jpg' : p.extension(picked.path);
      final destinationPath = p.join(photosDir.path, 'photo_${recipeId}_$timestamp$extension');

      final savedFile = await File(picked.path).copy(destinationPath);
      return savedFile.path;
    } catch (e) {
      debugPrint('Error seleccionando/guardando foto del plato: $e');
      return null;
    }
  }

  /// Elimina la receta y, después, su foto local.
  static Future<void> deleteRecipeWithPhoto(AppDatabase db, String recipeId) async {
    final oldPath = await db.getRecipeImageUrl(recipeId);
    await db.deleteRecipe(recipeId);
    await _deleteIfUnused(db, oldPath);
  }

  /// Cambia (o quita, con null) la foto de una receta y borra la anterior.
  static Future<void> replaceRecipePhoto(AppDatabase db, String recipeId, String? newPath) async {
    final oldPath = await db.getRecipeImageUrl(recipeId);
    await db.updateRecipeAtomic(recipeId: recipeId, newImageUrl: Value(newPath));
    if (oldPath != newPath) await _deleteIfUnused(db, oldPath);
  }

  // Varias recetas de un mismo vídeo pueden compartir imagen
  static Future<void> _deleteIfUnused(AppDatabase db, String? path) async {
    if (path == null || await db.isImageUsed(path)) return;
    await deletePhotoFile(path);
  }

  /// Elimina una foto física local si el usuario decide quitarla
  static Future<void> deletePhotoFile(String? filePath) async {
    if (filePath == null) return;
    try {
      final file = File(filePath);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      debugPrint('Error eliminando foto física: $e');
    }
  }
}


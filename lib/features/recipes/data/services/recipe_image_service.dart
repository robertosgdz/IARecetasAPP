import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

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


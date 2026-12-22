import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/errors/app_exceptions.dart';

class VideoPickerService {
  final ImagePicker _picker = ImagePicker();

  /// Abre la galería nativa para seleccionar un archivo de vídeo.
  /// Devuelve el [File] local o null si el usuario canceló la selección.
  Future<File?> pickVideoFromGallery() async {
    try {
      final XFile? pickedFile = await _picker.pickVideo(
        source: ImageSource.gallery,
        maxDuration: const Duration(minutes: 10), // Cubre vídeos cortos y largos
      );

      if (pickedFile == null) return null;
      return File(pickedFile.path);
    } catch (e) {
      // Manejo de errores si el usuario denegó permisos
      debugPrint('Error al acceder al vídeo: $e');
      throw const MediaAccessException();
    }
  }
}

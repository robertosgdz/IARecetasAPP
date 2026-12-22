import 'dart:io';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class ThumbnailService {
  /// Extrae la URL de la miniatura oficial de YouTube a partir de un enlace
  /// Soporta URLs estándar (watch?v=), móviles (m.youtube), acortadas (youtu.be) y Shorts (/shorts/)
  static String? extractYouTubeThumbnail(String url) {
    try {
      final uri = Uri.tryParse(url.trim());
      if (uri == null) return null;

      String? videoId;

      if (uri.host.contains('youtu.be')) {
        if (uri.pathSegments.isNotEmpty) {
          videoId = uri.pathSegments.first;
        }
      } else if (uri.host.contains('youtube.com')) {
        if (uri.pathSegments.contains('shorts')) {
          final idx = uri.pathSegments.indexOf('shorts');
          if (idx + 1 < uri.pathSegments.length) {
            videoId = uri.pathSegments[idx + 1];
          }
        } else {
          videoId = uri.queryParameters['v'];
        }
      }

      if (videoId != null && videoId.isNotEmpty) {
        // Limpiar parámetros adicionales si vinieran pegados
        if (videoId.contains('?')) {
          videoId = videoId.split('?').first;
        }
        if (videoId.contains('&')) {
          videoId = videoId.split('&').first;
        }
        // hqdefault siempre existe y tiene calidad 480x360
        return 'https://img.youtube.com/vi/$videoId/hqdefault.jpg';
      }
    } catch (e) {
      debugPrint('Error extrayendo miniatura de YouTube: $e');
    }
    return null;
  }

  /// Extrae un fotograma del vídeo local con FFmpeg y lo guarda en el almacenamiento persistente
  static Future<String?> extractVideoFrameThumbnail(File videoFile) async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final thumbnailsDir = Directory(p.join(appDir.path, 'thumbnails'));
      if (!await thumbnailsDir.exists()) {
        await thumbnailsDir.create(recursive: true);
      }

      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final outputPath = p.join(thumbnailsDir.path, 'thumb_$timestamp.jpg');

      // Intentar extraer el fotograma en el segundo 1
      final command =
          '-y -ss 00:00:01 -i "${videoFile.path}" -vframes 1 -q:v 2 "$outputPath"';
      final session = await FFmpegKit.execute(command);
      final returnCode = await session.getReturnCode();

      if (ReturnCode.isSuccess(returnCode)) {
        final file = File(outputPath);
        if (await file.exists() && await file.length() > 0) {
          return file.path;
        }
      }

      // Fallback para vídeos ultracortos (menos de 1 segundo): extraer frame 0
      final fallbackCommand =
          '-y -ss 00:00:00 -i "${videoFile.path}" -vframes 1 -q:v 2 "$outputPath"';
      final fallbackSession = await FFmpegKit.execute(fallbackCommand);
      if (ReturnCode.isSuccess(await fallbackSession.getReturnCode())) {
        final file = File(outputPath);
        if (await file.exists() && await file.length() > 0) {
          return file.path;
        }
      }
    } catch (e) {
      debugPrint('Error extrayendo fotograma del vídeo local: $e');
    }
    return null;
  }
}


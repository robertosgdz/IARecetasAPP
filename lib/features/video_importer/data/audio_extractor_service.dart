import 'dart:io';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import '../../../../core/errors/app_exceptions.dart';

class AudioExtractorService {
  /// Borra un archivo solo si está en la carpeta temporal de la app,
  /// para no tocar nunca un vídeo original del usuario.
  static Future<void> deleteTempFile(File? file) async {
    if (file == null) return;
    try {
      final tempDir = await getTemporaryDirectory();
      if (p.isWithin(tempDir.path, file.path) && await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      debugPrint('Error eliminando archivo temporal: $e');
    }
  }

  Future<File> extractAudio(File videoFile) async {
    final tempDir = await getTemporaryDirectory();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final outputPath = p.join(tempDir.path, 'audio_$timestamp.m4a');

    // -vn: solo audio
    // -c:a aac: recodificar a AAC estándar garantizado
    // -b:a 64k: bitrate ultra ligero
    // -ar 16000: frecuencia de muestreo de 16kHz (ideal para voz)
    // -ac 1: canal mono (reduce peso a la mitad)
    final command = '-y -i "${videoFile.path}" -vn -c:a aac -b:a 64k -ar 16000 -ac 1 "$outputPath"';

    final session = await FFmpegKit.execute(command);
    final returnCode = await session.getReturnCode();

    if (ReturnCode.isSuccess(returnCode)) {
      final outputFile = File(outputPath);
      if (await outputFile.exists()) {
        final fileSize = await outputFile.length();
        debugPrint('Audio generado con éxito. Tamaño: $fileSize bytes');
        // Un archivo de audio con voz de al menos 3 segundos pesa más de 5 KB
        if (fileSize < 5 * 1024) {
          await outputFile.delete();
          throw const AudioExtractionException('El archivo de vídeo no contiene suficiente pista de audio o está silenciado.');
        }
        return outputFile;
      }
      throw const AudioExtractionException('El archivo de audio extraído no se pudo encontrar en el disco.');
    } else {
      await deleteTempFile(File(outputPath)); // Puede quedar un audio a medias
      final logs = await session.getAllLogsAsString();
      throw AudioExtractionException('Error al procesar el vídeo con FFmpeg: $logs');
    }
  }
}

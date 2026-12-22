sealed class AppException implements Exception {
  final String message;
  const AppException(this.message);
  @override
  String toString() => message;
}

class NetworkException extends AppException {
  const NetworkException([super.message = 'Sin conexión a internet. Revisa tu red.']);
}

class MediaAccessException extends AppException {
  const MediaAccessException([super.message = 'No se pudo abrir la galería. Revisa los permisos de la app en los ajustes.']);
}

class AudioExtractionException extends AppException {
  const AudioExtractionException([super.message = 'El vídeo no contiene pista de audio válida o está dañado.']);
}

class AiProcessingException extends AppException {
  const AiProcessingException([super.message = 'No se pudo extraer la receta. Asegúrate de que el vídeo explique comida.']);
}

class QuotaDepletedException extends AppException {
  const QuotaDepletedException([super.message = 'Límite de solicitudes alcanzado. Espera un momento o revisa tu cuota.']);
}

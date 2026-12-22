import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import '../../../../core/errors/app_exceptions.dart';
import '../../recipes/data/models/recipe_dto.dart';
import 'ai_prompt_constants.dart';

class GeminiRecipeService {
  // Lee la clave inyectada por --dart-define-from-file
  static const String _envApiKey = String.fromEnvironment('GEMINI_API_KEY');

  // Si no pasas el parámetro por consola, puedes ponerla aquí directamente como fallback:
  static const String _fallbackApiKey = 'AIzaSy...';

  GenerativeModel? _audioModel;
  GenerativeModel? _youtubeModel;

  GeminiRecipeService();

  GenerativeModel _createModel(String systemInstruction) {
    final key = _envApiKey.isNotEmpty ? _envApiKey : _fallbackApiKey;

    if (key.isEmpty || (key.startsWith('AIzaSy...') && key.length < 20)) {
      throw Exception('API Key no configurada. Revisa .env.json o añade tu clave de Google AI Studio.');
    }

    return GenerativeModel(
      model: 'gemini-3.5-flash-lite',
      apiKey: key,
      generationConfig: GenerationConfig(
        responseMimeType: 'application/json',
      ),
      systemInstruction: Content.system(systemInstruction),
    );
  }

  GenerativeModel _getAudioModel() =>
      _audioModel ??= _createModel(AiPromptConstants.systemInstruction);

  GenerativeModel _getYouTubeModel() =>
      _youtubeModel ??= _createModel(AiPromptConstants.youtubeInstruction);

  Future<RecipeDto> extractRecipeFromAudio(File audioFile) async {
    final audioBytes = await audioFile.readAsBytes();

    final content = [
      Content.multi([
        TextPart(
          'Extrae la receta de este audio siguiendo estrictamente las instrucciones '
          'del sistema y devuelve exclusivamente el JSON requerido.',
        ),
        DataPart('audio/mp4', audioBytes),
      ]),
    ];

    try {
      final model = _getAudioModel();
      final response = await model.generateContent(content);
      final responseText = response.text;

      debugPrint('================ RESPUESTA GEMINI ================');
      debugPrint(responseText);
      debugPrint('==================================================');

      if (responseText == null || responseText.trim().isEmpty) {
        throw const AiProcessingException('El modelo devolvió una respuesta vacía.');
      }

      final dynamic jsonMap = jsonDecode(responseText);
      final recipes = RecipeDto.fromJsonListOrMap(jsonMap);
      final dto = recipes.isNotEmpty ? recipes.first : RecipeDto.fromJson(jsonMap as Map<String, dynamic>);

      // Validación de contenido mínimo útil
      if (dto.title.isEmpty && dto.ingredients.isEmpty) {
        throw const AiProcessingException('No se detectaron ingredientes ni receta en el audio.');
      }

      return dto;
    } on SocketException {
      throw const NetworkException();
    } on FormatException {
      throw const AiProcessingException('La respuesta de la IA no tenía el formato esperado.');
    } on AppException {
      rethrow;
    } catch (e) {
      final errStr = e.toString().toLowerCase();
      if (errStr.contains('quota') ||
          errStr.contains('resource_exhausted') ||
          errStr.contains('402') ||
          errStr.contains('429')) {
        throw const QuotaDepletedException();
      }
      if (errStr.contains('host lookup') ||
          errStr.contains('connection failed') ||
          errStr.contains('network is unreachable')) {
        throw const NetworkException();
      }
      throw AiProcessingException('Error durante el análisis: $e');
    }
  }

  /// Analiza un enlace de YouTube público (vídeo estándar o Short) y devuelve todas las recetas encontradas.
  Future<List<RecipeDto>> extractRecipesFromYouTube(String youtubeUrl) async {
    final trimmed = youtubeUrl.trim();
    final uri = Uri.tryParse(trimmed);
    final isValid = uri != null &&
        uri.hasScheme &&
        (uri.host.contains('youtube.com') || uri.host.contains('youtu.be'));

    if (!isValid) {
      throw const AiProcessingException(
        'El enlace no es una URL válida de YouTube. Introduce un enlace de vídeo o Short.',
      );
    }

    final content = [
      Content.multi([
        TextPart(
          'Analiza este vídeo de YouTube y extrae todas las recetas de cocina presentes '
          'siguiendo estrictamente las instrucciones del sistema. '
          'Devuelve exclusivamente el objeto JSON con la lista "recipes".',
        ),
        FilePart(uri),
      ]),
    ];

    try {
      final model = _getYouTubeModel();
      final response = await model.generateContent(content);
      final responseText = response.text;

      debugPrint('================ RESPUESTA GEMINI (YOUTUBE) ================');
      debugPrint(responseText);
      debugPrint('============================================================');

      if (responseText == null || responseText.trim().isEmpty) {
        throw const AiProcessingException('Gemini devolvió una respuesta vacía al analizar el vídeo.');
      }

      final dynamic jsonMap = jsonDecode(responseText);
      final recipes = RecipeDto.fromJsonListOrMap(jsonMap);

      if (recipes.isEmpty) {
        throw const AiProcessingException('No se detectaron recetas de cocina en este vídeo.');
      }

      return recipes;
    } on SocketException {
      throw const NetworkException();
    } on FormatException {
      throw const AiProcessingException('La respuesta de la IA no tenía el formato esperado.');
    } on AppException {
      rethrow;
    } catch (e) {
      final errStr = e.toString().toLowerCase();
      if (errStr.contains('quota') ||
          errStr.contains('resource_exhausted') ||
          errStr.contains('402') ||
          errStr.contains('429')) {
        throw const QuotaDepletedException();
      }
      if (errStr.contains('host lookup') ||
          errStr.contains('connection failed') ||
          errStr.contains('network is unreachable')) {
        throw const NetworkException();
      }
      throw AiProcessingException('Error durante el análisis de YouTube: $e');
    }
  }
}

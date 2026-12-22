import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../recipes/presentation/providers/recipe_providers.dart';
import '../../data/audio_extractor_service.dart';
import '../../data/gemini_recipe_service.dart';
import '../../data/video_picker_service.dart';
import 'video_import_state.dart';

final videoImportProvider =
    StateNotifierProvider<VideoImportNotifier, VideoImportState>((ref) {
  return VideoImportNotifier(ref);
});

class VideoImportNotifier extends StateNotifier<VideoImportState> {
  final Ref _ref;
  final _picker = VideoPickerService();
  final _extractor = AudioExtractorService();
  final _gemini = GeminiRecipeService();

  VideoImportNotifier(this._ref) : super(const VideoImportState());

  Future<void> importRecipeFromVideo() async {
    try {
      // 1. Selección de vídeo
      state = const VideoImportState(
        status: ImportStatus.pickingVideo,
        message: 'Seleccionando vídeo...',
      );

      final videoFile = await _picker.pickVideoFromGallery();
      if (videoFile == null) {
        state = const VideoImportState(status: ImportStatus.idle);
        return;
      }

      // 2. Extracción y compresión de audio en local
      state = const VideoImportState(
        status: ImportStatus.extractingAudio,
        message: 'Comprimiendo y extrayendo audio...',
      );

      final audioFile = await _extractor.extractAudio(videoFile);

      // 3. Inferencia estructurada con la IA
      state = const VideoImportState(
        status: ImportStatus.analyzingWithAi,
        message: 'La IA está escuchando la receta...',
      );

      final recipeDto = await _gemini.extractRecipeFromAudio(audioFile);

      // 4. Guardado atómico en SQLite local (Drift)
      state = const VideoImportState(
        status: ImportStatus.savingToDatabase,
        message: 'Guardando receta y lista de compra...',
      );

      final db = _ref.read(databaseProvider);
      final recipeId = await db.saveRecipeDtoAtomic(recipeDto);

      // 5. Completado con éxito
      state = VideoImportState(
        status: ImportStatus.success,
        message: '¡Receta "${recipeDto.title}" guardada!',
        createdRecipeId: recipeId,
      );
    } catch (e) {
      state = VideoImportState(
        status: ImportStatus.error,
        message: e.toString().replaceAll('Exception: ', ''),
      );
    }
  }

  void reset() {
    state = const VideoImportState(status: ImportStatus.idle);
  }
}

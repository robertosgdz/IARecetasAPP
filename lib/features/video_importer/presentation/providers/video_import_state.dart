enum ImportStatus {
  idle,
  pickingVideo,
  extractingAudio,
  analyzingWithAi,
  savingToDatabase,
  success,
  error,
}

class VideoImportState {
  final ImportStatus status;
  final String? message;
  final String? createdRecipeId;

  const VideoImportState({
    this.status = ImportStatus.idle,
    this.message,
    this.createdRecipeId,
  });

  bool get isLoading =>
      status == ImportStatus.pickingVideo ||
      status == ImportStatus.extractingAudio ||
      status == ImportStatus.analyzingWithAi ||
      status == ImportStatus.savingToDatabase;
}

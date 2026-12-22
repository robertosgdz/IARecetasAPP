import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:recipe_notes_app/features/recipes/data/database/app_database.dart';
import 'package:recipe_notes_app/features/recipes/data/models/recipe_dto.dart';
import 'package:recipe_notes_app/features/recipes/data/services/recipe_image_service.dart';
import 'package:recipe_notes_app/features/recipes/data/services/timer_alarm_service.dart';
import 'package:recipe_notes_app/features/recipes/domain/cooking_step_timer.dart';
import 'package:recipe_notes_app/features/recipes/presentation/screens/cooking_mode_screen.dart';
import 'package:recipe_notes_app/features/recipes/presentation/widgets/recipe_thumbnail.dart';
import 'package:recipe_notes_app/features/video_importer/data/audio_extractor_service.dart';

class _FakeAlarms extends TimerAlarmService {
  final scheduled = <int, Duration>{};

  @override
  Future<void> schedule({
    required int id,
    required Duration after,
    required String title,
    required String body,
  }) async => scheduled[id] = after;

  @override
  Future<void> cancel(int id) async => scheduled.remove(id);
}

void main() {
  group('Duraciones de los pasos', () {
    const cases = <String, List<int>>{
      'Hornear 1,5 horas': [5400],
      'Hornear 1.5 horas': [5400],
      'Cocer 1 hora y media a fuego lento': [5400],
      'Cocer una hora y media': [5400],
      'Reposar 1 hora y cuarto': [4500],
      'Reposar 1 hora y 20 minutos': [4800],
      'Cocer 1 h 30 min': [5400],
      'Reposar media hora': [1800],
      'Reposar 1/2 hora': [1800],
      'Reposar 1 1/2 horas': [5400],
      'Reposar 1½ horas': [5400],
      'Reposar ½ hora': [1800],
      'Reposar un cuarto de hora': [900],
      'Reposar tres cuartos de hora': [2700],
      'Batir 2 minutos y medio': [150],
      'Batir 1 minuto y 30 segundos': [90],
      'Batir 45 segundos': [45],
      'Hornear 10-15 minutos': [900],
      'Sofreír 5 minutos y hornear 2 horas': [300, 7200],
      'Hornear a 180°C con 2 huevos': [],
      'Añadir 2 hojas de laurel y 3 minis': [],
    };
    cases.forEach((text, expected) {
      test(text, () {
        expect(parseStepDurations(text).map((d) => d.seconds), expected);
      });
    });
  });

  test('Los iconos no confunden "te" o "pan" dentro de otras palabras', () {
    for (final title in ['Lentejas estofadas', 'Tomate relleno', 'Filete de ternera', 'Panceta al horno', 'Recetas que te gustarán']) {
      expect(detectFoodEmoji(title), isNot(anyOf('☕', '🥪')), reason: title);
    }
    expect(detectFoodEmoji('Filete de ternera'), '🥩');
    expect(detectFoodEmoji('Té con limón'), '☕');
    expect(detectFoodEmoji('Te matcha'), '☕');
    expect(detectFoodEmoji('Pan casero'), '🥪');
  });

  testWidgets('El temporizador recupera el tiempo real tras una pausa del sistema', (tester) async {
    var now = DateTime(2026);
    var finished = 0;
    final timer = CookingStepTimer(totalSeconds: 60, label: '1 minuto', now: () => now);
    timer.start(() {}, () => finished++);

    now = now.add(const Duration(seconds: 40)); // La app estuvo parada 40 s
    await tester.pump(const Duration(seconds: 1));
    expect(timer.remainingSeconds, 20);

    now = now.add(const Duration(minutes: 5));
    await tester.pump(const Duration(seconds: 1));
    expect(timer.remainingSeconds, 0);
    expect(timer.isRunning, isFalse);
    expect(finished, 1);
  });

  testWidgets('La alarma se programa al iniciar y se cancela al pausar o salir', (tester) async {
    final alarms = _FakeAlarms();
    await tester.pumpWidget(MaterialApp(
      home: CookingModeScreen(
        recipe: RecipeNotesTableData(id: 'r', title: 'Pan', stepsJson: '[]', createdAt: DateTime(2026)),
        steps: const ['Hornear 1,5 horas'],
        ingredients: const [],
        alarmService: alarms,
      ),
    ));
    expect(find.text('01:30:00'), findsOneWidget);

    await tester.tap(find.byTooltip('Iniciar'));
    await tester.pump();
    expect(alarms.scheduled.values, [const Duration(seconds: 5400)]);

    await tester.tap(find.byTooltip('Pausar'));
    await tester.pump();
    expect(alarms.scheduled, isEmpty);

    await tester.tap(find.byTooltip('Iniciar'));
    await tester.pump();
    expect(alarms.scheduled, isNotEmpty);
    await tester.pumpWidget(const SizedBox());
    expect(alarms.scheduled, isEmpty);
  });

  group('Limpieza de archivos', () {
    late Directory dir;
    late AppDatabase db;
    final recipe = RecipeDto(title: 'Sopa', shoppingList: [], ingredients: [], steps: []);

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('recipe_test');
      db = AppDatabase(NativeDatabase.memory());
    });
    tearDown(() async {
      await db.close();
      await dir.delete(recursive: true);
    });

    File newFile(String name) => File(p.join(dir.path, name))..writeAsStringSync('x');

    test('Eliminar o sustituir borra la foto anterior', () async {
      final first = newFile('1.jpg');
      final second = newFile('2.jpg');
      final id = await db.saveRecipeDtoAtomic(recipe, imageUrl: first.path);

      await RecipeImageService.replaceRecipePhoto(db, id, second.path);
      expect(first.existsSync(), isFalse);
      expect(second.existsSync(), isTrue);

      await RecipeImageService.deleteRecipeWithPhoto(db, id);
      expect(second.existsSync(), isFalse);
      expect(await db.getRecipeImageUrl(id), isNull);
    });

    test('Una foto compartida se conserva mientras otra receta la use', () async {
      final photo = newFile('comun.jpg');
      final ids = await db.saveRecipesListAtomic([recipe, recipe], defaultImageUrl: photo.path);

      await RecipeImageService.deleteRecipeWithPhoto(db, ids.first);
      expect(photo.existsSync(), isTrue);
      await RecipeImageService.deleteRecipeWithPhoto(db, ids.last);
      expect(photo.existsSync(), isFalse);
    });

    test('Solo se borran archivos de la carpeta temporal', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final temp = Directory(p.join(dir.path, 'temp'))..createSync();
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (_) async => temp.path);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final audio = newFile('temp/audio.m4a');
      final original = newFile('video.mp4');
      await AudioExtractorService.deleteTempFile(audio);
      await AudioExtractorService.deleteTempFile(original);
      expect(audio.existsSync(), isFalse);
      expect(original.existsSync(), isTrue);
    });
  });
}

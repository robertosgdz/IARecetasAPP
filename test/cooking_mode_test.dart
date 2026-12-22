import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_notes_app/features/recipes/data/database/app_database.dart';
import 'package:recipe_notes_app/features/recipes/domain/cooking_step_timer.dart';
import 'package:recipe_notes_app/features/recipes/presentation/screens/cooking_mode_screen.dart';
import 'package:recipe_notes_app/features/recipes/presentation/widgets/recipe_thumbnail.dart';

void main() {
  group('Detección automática de emoji culinario (Opción 4)', () {
    test('Identifica los platos correctamente según palabras clave', () {
      expect(detectFoodEmoji('Pizza 4 quesos'), '🍕');
      expect(detectFoodEmoji('Hamburguesa clásica con queso'), '🍔');
      expect(detectFoodEmoji('Espaguetis a la carbonara'), '🍝');
      expect(detectFoodEmoji('Lasaña boloñesa'), '🍝');
      expect(detectFoodEmoji('Paella de marisco'), '🥘');
      expect(detectFoodEmoji('Arroz caldoso'), '🥘');
      expect(detectFoodEmoji('Ensalada César'), '🥗');
      expect(detectFoodEmoji('Tarta de queso horneada'), '🍰');
      expect(detectFoodEmoji('Bizcocho de limón'), '🍰');
      expect(detectFoodEmoji('Pollo al curry'), '🥩');
      expect(detectFoodEmoji('Solomillo a la pimienta'), '🥩');
      expect(detectFoodEmoji('Salmón a la plancha'), '🐟');
      expect(detectFoodEmoji('Tortilla de patatas'), '🍳');
      expect(detectFoodEmoji('Tacos de ternera'), '🌮');
      expect(detectFoodEmoji('Plato inventado desconocido'), '🍽️');
    });
  });

  group('Pruebas unitarias de CookingStepTimer', () {
    test('Temporizador inicializa correctamente con segundos y etiqueta', () {
      final timer = CookingStepTimer(totalSeconds: 120, label: '2 minutos');
      expect(timer.totalSeconds, 120);
      expect(timer.remainingSeconds, 120);
      expect(timer.isRunning, isFalse);
      expect(timer.label, '2 minutos');
    });

    test('Pausar y reiniciar resetea los segundos restantes', () {
      final timer = CookingStepTimer(totalSeconds: 60, label: '1 minuto');
      timer.remainingSeconds = 45;

      timer.reset(() {});
      expect(timer.remainingSeconds, 60);
      expect(timer.isRunning, isFalse);
    });
  });

  group('Pruebas de widget para CookingModeScreen', () {
    final mockRecipe = RecipeNotesTableData(
      id: 'test-1',
      title: 'Bizcocho Casero',
      prepTime: '45 min',
      stepsJson: '[]',
      createdAt: DateTime.now(),
      collectionId: null,
      imageUrl: null,
    );

    final mockSteps = [
      'Batir los huevos con azúcar durante 2 minutos hasta blanquear.',
      'Añadir la harina y mezclar suavemente.',
      'Hornear a 180°C durante 35 minutos sin abrir el horno.',
    ];

    final mockIngredients = [
      IngredientsTableData(id: 1, recipeId: 'test-1', name: 'Huevos', quantity: '3 uds'),
      IngredientsTableData(id: 2, recipeId: 'test-1', name: 'Harina', quantity: '200g'),
    ];

    testWidgets('Muestra el paso 1 y detecta el temporizador de 2 minutos', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: CookingModeScreen(
            recipe: mockRecipe,
            steps: mockSteps,
            ingredients: mockIngredients,
          ),
        ),
      );

      // Esperar al frame inicial
      await tester.pump();

      // Comprobar cabecera y título
      expect(find.text('Bizcocho Casero'), findsOneWidget);
      expect(find.text('Paso 1 de 3'), findsOneWidget);
      expect(find.textContaining('Batir los huevos con azúcar'), findsOneWidget);

      // Comprobar detección de temporizador en el paso 1
      expect(find.textContaining('Temporizador: 2 minutos'), findsOneWidget);
      expect(find.text('02:00'), findsOneWidget);

      // Botón "Anterior" debe estar deshabilitado en el paso 1
      final anteriorBtn = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Anterior'),
      );
      expect(anteriorBtn.onPressed, isNull);

      // Botón "Siguiente" debe estar habilitado
      final siguienteBtn = find.widgetWithText(FilledButton, 'Siguiente');
      expect(siguienteBtn, findsOneWidget);
    });

    testWidgets('Abrir la hoja de ingredientes muestra las cantidades sin salir del paso', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: CookingModeScreen(
            recipe: mockRecipe,
            steps: mockSteps,
            ingredients: mockIngredients,
          ),
        ),
      );

      await tester.pump();

      // Tocar en el botón "Ingredientes" de la barra superior
      await tester.tap(find.text('Ingredientes'));
      await tester.pumpAndSettle();

      // Comprobar que los ingredientes y sus cantidades se muestran en el bottom sheet
      expect(find.text('Ingredientes (2)'), findsOneWidget);
      expect(find.text('Huevos'), findsOneWidget);
      expect(find.text('3 uds'), findsOneWidget);
      expect(find.text('Harina'), findsOneWidget);
      expect(find.text('200g'), findsOneWidget);
    });
  });
}


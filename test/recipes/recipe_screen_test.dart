import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trego/recipes/recipe_screen.dart';
import 'package:trego/recipes/recipe_service.dart';

import '../helpers/test_app.dart';

void main() {
  initTestEnv();

  testWidgets('RecipeScreen builds and shows the recipe list view',
      (tester) async {
    // RecipeScreen constructs AuthService(), which touches
    // FirebaseAuth.instance — Firebase isn't initialized in this test host.
    // We swallow the expected "No Firebase App" build error the same way
    // test/nutrition/nutrition_hub_test.dart does, since it only affects
    // the greeting name, not the rest of the screen.
    final captured = <Object>[];
    final previousOnError = FlutterError.onError;
    FlutterError.onError = (details) => captured.add(details.exception);

    try {
      await tester.pumpWidget(testApp(const RecipeScreen()));
      await tester.pump();

      expect(find.text("What's On Your Plate Today?"), findsOneWidget);
      expect(find.text('Easy AI Recipes'), findsOneWidget);
      expect(find.text('Daily Meal Plan'), findsOneWidget);
    } finally {
      FlutterError.onError = previousOnError;
    }

    for (final e in captured) {
      final msg = e.toString();
      expect(
        msg.contains('No Firebase App'),
        isTrue,
        reason: 'Unexpected exception during RecipeScreen test: $e',
      );
    }
  });

  testWidgets('Cook Now opens the recipe on that card, not a fixed one',
      (tester) async {
    final previousOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      if (!details.exception.toString().contains('No Firebase App')) {
        previousOnError?.call(details);
      }
    };
    try {
      await tester.binding.setSurfaceSize(const Size(500, 1400));
      await tester.pumpWidget(testApp(const RecipeScreen()));
      await tester.pump();

      await tester.tap(find.text('Cook Now').first);
      await tester.pump();

      expect(find.text('Spicy Grilled Chicken with Avocado Salsa'), findsOneWidget);
      expect(find.text('Creamy Mushroom Pasta'), findsNothing);
      expect(find.text('Find a recipe like this'), findsOneWidget);
      expect(find.byTooltip('Back to recipes'), findsOneWidget);
      expect(find.byTooltip('Fewer portions'), findsOneWidget);
      expect(find.byTooltip('More portions'), findsOneWidget);

      await tester.tap(find.byTooltip('Back to recipes'));
      await tester.pump();
      expect(find.text('Easy AI Recipes'), findsOneWidget);
    } finally {
      FlutterError.onError = previousOnError;
      await tester.binding.setSurfaceSize(null);
    }
  });

  group('with a stand-in recipe service', () {
    late _FakeRecipes recipes;
    void Function(FlutterErrorDetails)? previousOnError;

    Future<void> pumpScreen(WidgetTester tester) async {
      previousOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        if (!details.exception.toString().contains('No Firebase App')) {
          previousOnError?.call(details);
        }
      };
      await tester.binding.setSurfaceSize(const Size(500, 1400));
      recipes = _FakeRecipes();
      await tester.pumpWidget(testApp(RecipeScreen(service: recipes)));
      await tester.pump();
    }

    tearDown(() async {
      FlutterError.onError = previousOnError;
    });

    testWidgets('Search opens the recipe it finds', (tester) async {
      await pumpScreen(tester);
      await tester.enterText(find.byType(TextField), 'pasta');
      await tester.tap(find.text('Search'));
      await tester.pump();
      expect(recipes.lastIngredients, ['pasta']);

      recipes.pending!.complete(_recipe('Lemon Garlic Pasta'));
      await tester.pump();
      expect(find.text('Lemon Garlic Pasta'), findsOneWidget);
      expect(find.text('Ingredients'), findsOneWidget);
      await tester.binding.setSurfaceSize(null);
    });

    testWidgets('a recipe that arrives after Back does not reopen',
        (tester) async {
      await pumpScreen(tester);
      await tester.tap(find.text('Cook Now').first);
      await tester.pump();
      await tester.tap(find.text('Find a recipe like this'));
      await tester.pump();
      await tester.tap(find.byTooltip('Back to recipes'));
      await tester.pump();

      recipes.pending!.complete(_recipe('Late Recipe'));
      await tester.pump();
      expect(find.text('Late Recipe'), findsNothing);
      expect(find.text('Easy AI Recipes'), findsOneWidget);
      await tester.binding.setSurfaceSize(null);
    });

    testWidgets('a card opened while a search loads stays open',
        (tester) async {
      await pumpScreen(tester);
      await tester.tap(find.text('Generate new'));
      await tester.pump();
      await tester.tap(find.text('Cook Now').first);
      await tester.pump();

      recipes.pending!.complete(_recipe('Late Recipe'));
      await tester.pump();
      expect(find.text('Late Recipe'), findsNothing);
      expect(find.text('Spicy Grilled Chicken with Avocado Salsa'),
          findsOneWidget);
      await tester.binding.setSurfaceSize(null);
    });

    testWidgets('a failed request shows an error that clears on Back',
        (tester) async {
      await pumpScreen(tester);
      await tester.tap(find.text('Cook Now').first);
      await tester.pump();
      await tester.tap(find.text('Find a recipe like this'));
      await tester.pump();
      recipes.pending!.completeError(Exception('offline'));
      await tester.pump();
      expect(find.text('Failed to generate recipe. Please try again.'),
          findsOneWidget);

      await tester.tap(find.byTooltip('Back to recipes'));
      await tester.pump();
      await tester.tap(find.text('Cook Now').first);
      await tester.pump();
      expect(find.text('Failed to generate recipe. Please try again.'),
          findsNothing);
      await tester.binding.setSurfaceSize(null);
    });
  });
}

Map<String, dynamic> _recipe(String title) => {
      'title': title,
      'time': '20 mins',
      'calories': '400 kcal',
      'description': 'A test recipe.',
      'ingredients': [
        {'name': 'Pasta', 'amount': '100g'},
      ],
    };

class _FakeRecipes implements RecipeService {
  Completer<Map<String, dynamic>>? pending;
  List<String>? lastIngredients;

  @override
  Future<Map<String, dynamic>> generateAIRecipe({
    required String mealType,
    int? maxPrepTime,
    int? targetCalories,
    List<String>? dietaryRestrictions,
    List<String>? availableIngredients,
    String? cuisineType,
    int? servings,
  }) {
    lastIngredients = availableIngredients;
    pending = Completer<Map<String, dynamic>>();
    return pending!.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:camera/camera.dart';

import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

import '../utils/env.dart';

class FoodRecognitionProvider extends ChangeNotifier {
  Interpreter? _interpreter;
  List<String>? _labels; // Kita gunakan lagi variabel ini
  bool _isModelLoaded = false;
  bool _isProcessing = false;
  Map<String, dynamic>? _lastPrediction;
  Map<String, dynamic>? _lastMealData;
  Map<String, dynamic>? _lastNutritionalData;

  bool _isIdentifyingFood = false;
  bool _isFetchingMealData = false;
  bool _isFetchingNutritionalData = false;

  // Public getters for UI
  Map<String, dynamic>? get lastPrediction => _lastPrediction;
  Map<String, dynamic>? get lastMealData => _lastMealData;
  Map<String, dynamic>? get lastNutritionalData => _lastNutritionalData;
  bool get isIdentifyingFood => _isIdentifyingFood;
  bool get isFetchingMealData => _isFetchingMealData;
  bool get isFetchingNutritionalData => _isFetchingNutritionalData;
  bool get isProcessing => _isProcessing;

  FoodRecognitionProvider() {
    loadModel();
  }

  // ========================= REAL-TIME CAMERA INFERENCE =========================
  // Supports Android YUV420 frames. If format/planes unsupported, returns Not food.
  Future<Map<String, dynamic>> classifyCameraImage(CameraImage cameraImage) async {
    if (!_isModelLoaded || _interpreter == null || _labels == null) {
      await loadModel();
      if (!_isModelLoaded) {
        return {'label': '', 'confidence': 0.0, 'isFood': false};
      }
    }

    // Only handle YUV420 with 3 planes for now
    if (cameraImage.planes.length != 3) {
      return {'label': 'Not food', 'confidence': 0.0, 'isFood': false};
    }

    final rgb = _yuv420ToRgbResize(cameraImage, 224, 224);
    final input = rgb.reshape([1, 224, 224, 3]);

    final outputShape = _interpreter!.getOutputTensor(0).shape;
    final output = List.generate(
      outputShape.reduce((a, b) => a * b),
      (_) => 0,
    ).reshape(outputShape);

    _interpreter!.run(input, output);

    final result = output[0] as List<int>;
    double maxConfidence = 0.0;
    int maxIndex = -1;
    for (int i = 0; i < result.length; i++) {
      final c = result[i] / 255.0;
      if (c > maxConfidence) {
        maxConfidence = c;
        maxIndex = i;
      }
    }

    String label = 'Unknown Food';
    if (maxIndex != -1 && maxIndex < _labels!.length) {
      label = _labels![maxIndex];
    }
    final isFood = label != '__background__' && maxConfidence > 0.5;
    final displayLabel = isFood ? label.replaceAll('_', ' ') : 'Not food';
    return {
      'label': displayLabel,
      'confidence': maxConfidence,
      'isFood': isFood,
      'rawIndex': maxIndex,
    };
  }

  // Convert YUV420 to RGB and resize to target dimensions.
  // Returns a flat List<int> of length targetW*targetH*3 (RGB order).
  List<int> _yuv420ToRgbResize(CameraImage image, int targetW, int targetH) {
    final int width = image.width;
    final int height = image.height;

    final Plane yPlane = image.planes[0];
    final Plane uPlane = image.planes[1];
    final Plane vPlane = image.planes[2];

    final int yRowStride = yPlane.bytesPerRow;
    final int uvRowStride = uPlane.bytesPerRow;
    final int uvPixelStride = uPlane.bytesPerPixel ?? 2;

    final List<int> rgb = List.filled(targetW * targetH * 3, 0, growable: false);

    final double xRatio = width / targetW;
    final double yRatio = height / targetH;

    int rgbIndex = 0;
    for (int ty = 0; ty < targetH; ty++) {
      final int sy = (ty * yRatio).floor();
      final int uvRow = (sy >> 1);
      for (int tx = 0; tx < targetW; tx++) {
        final int sx = (tx * xRatio).floor();
        final int yIndex = sy * yRowStride + sx;

        final int uvCol = (sx >> 1);
        final int uvIndex = uvRow * uvRowStride + uvCol * uvPixelStride;

        final int y = yPlane.bytes[yIndex];
        final int u = uPlane.bytes[uvIndex];
        final int v = vPlane.bytes[uvIndex];

        final int c = y - 16;
        final int d = u - 128;
        final int e = v - 128;

        int r = (1.164 * c + 1.596 * e).round();
        int g = (1.164 * c - 0.392 * d - 0.813 * e).round();
        int b = (1.164 * c + 2.017 * d).round();

        if (r < 0) r = 0; else if (r > 255) r = 255;
        if (g < 0) g = 0; else if (g > 255) g = 255;
        if (b < 0) b = 0; else if (b > 255) b = 255;

        rgb[rgbIndex++] = r;
        rgb[rgbIndex++] = g;
        rgb[rgbIndex++] = b;
      }
    }
    return rgb;
  }
  // ========================= END REAL-TIME CAMERA INFERENCE =========================

  // KEMBALIKAN FUNGSI loadModel KE VERSI YANG MEMUAT LABELS.TXT
  Future<void> loadModel() async {
    if (_isModelLoaded) return;
    try {
      _isProcessing = true;
      notifyListeners();

      // Memuat model
      final modelFile = await _getModelFile('assets/aiy.tflite', 'aiy.tflite');
      final options = InterpreterOptions();
      _interpreter = Interpreter.fromFile(modelFile, options: options);

      // Memuat file label yang benar dari assets
      await _loadLabels();

      _isModelLoaded = true;
      debugPrint("LOG: Model and labels loaded successfully from assets.");
    } catch (e) {
      debugPrint('LOG: Error loading model or labels: $e');
      _isModelLoaded = false;
    } finally {
      _isProcessing = false;
      notifyListeners();
    }
  }

  // FUNGSI UNTUK MEMBACA LABELS.TXT
  Future<void> _loadLabels() async {
    final labelsData = await rootBundle.loadString('assets/labels.txt');
    // Langsung split tanpa sorting, menjaga urutan asli
    _labels = labelsData.split('\n').map((label) => label.trim()).where((l) => l.isNotEmpty).toList();
    debugPrint("LOG: Loaded ${_labels?.length ?? 0} labels from file.");
  }

  Future<File> _getModelFile(String assetPath, String fileName) async {
    final appDir = await getApplicationDocumentsDirectory();
    final modelPath = path.join(appDir.path, fileName);
    final modelFile = File(modelPath);

    if (!await modelFile.exists()) {
      final modelData = await rootBundle.load(assetPath);
      await modelFile.writeAsBytes(modelData.buffer.asUint8List());
    }
    return modelFile;
  }

  void clearLastData() {
    _lastPrediction = null;
    _lastMealData = null;
    _lastNutritionalData = null;
    _isIdentifyingFood = false;
    _isFetchingMealData = false;
    _isFetchingNutritionalData = false;
    _isProcessing = false;
    notifyListeners();
  }

  Future<void> processImageAndFetchDetails(String imagePath) async {
    try {
      _isProcessing = true;
      _isIdentifyingFood = true;
      _lastMealData = null;
      _lastNutritionalData = null;
      _lastPrediction = null;
      notifyListeners();
      debugPrint("==================================================");
      debugPrint("LOG: Starting food recognition process...");

      final foodName = await _getFoodNameFromImageWithTFLite(imagePath);
      _isIdentifyingFood = false;

      if (foodName == null || foodName == "Unknown Food") {
        _lastPrediction ??= {'label': 'Unknown Food', 'confidence': _lastPrediction?['confidence'] ?? 0.0};
        debugPrint("LOG: Food not recognized or confidence too low. Ending process.");
        _isProcessing = false;
        notifyListeners();
        debugPrint("==================================================");
        return;
      }
      notifyListeners();

      _isFetchingMealData = true;
      notifyListeners();
      await _fetchMealData(foodName);
      _isFetchingMealData = false;
      notifyListeners();

      final finalFoodNameForNutrition = _lastMealData?['strMeal'] as String? ?? foodName;
      _isFetchingNutritionalData = true;
      notifyListeners();
      await _fetchNutritionalData(finalFoodNameForNutrition);
      _isFetchingNutritionalData = false;
      notifyListeners();

    } catch (e) {
      debugPrint('LOG: ERROR in prediction process: $e');
      _lastPrediction = {'label': 'Error', 'confidence': 0.0, 'error': e.toString()};
    } finally {
      _isIdentifyingFood = false;
      _isFetchingMealData = false;
      _isFetchingNutritionalData = false;
      _isProcessing = false;
      notifyListeners();
      debugPrint("LOG: Food recognition process finished.");
      debugPrint("==================================================");
    }
  }

  Future<void> fetchDetailsForCorrectedName(String correctedName) async {
    _isFetchingMealData = true;
    _isFetchingNutritionalData = true;
    _lastMealData = null;
    _lastNutritionalData = null;
    notifyListeners();

    if (_lastPrediction != null) {
      _lastPrediction!['label'] = correctedName;
    } else {
      _lastPrediction = {'label': correctedName, 'confidence': 1.0};
    }

    debugPrint("LOG: User corrected name to '$correctedName'. Fetching new details...");

    await _fetchMealData(correctedName);
    _isFetchingMealData = false;
    notifyListeners();

    await _fetchNutritionalData(correctedName);
    _isFetchingNutritionalData = false;
    notifyListeners();

    debugPrint("LOG: Process finished for corrected name '$correctedName'.");
  }

  Future<String?> _getFoodNameFromImageWithTFLite(String imagePath) async {
    if (!_isModelLoaded || _interpreter == null || _labels == null) {
      debugPrint("LOG: Model/labels not loaded, attempting to load now...");
      await loadModel();
      if (!_isModelLoaded) return "Error: Model/labels failed to load";
    }

    final imageData = File(imagePath).readAsBytesSync();
    final image = img.decodeImage(imageData)!;
    final resizedImage = img.copyResize(image, width: 224, height: 224);

    final inputBytes = resizedImage.getBytes(order: img.ChannelOrder.rgb);
    final input = inputBytes.reshape([1, 224, 224, 3]);

    final outputShape = _interpreter!.getOutputTensor(0).shape;
    final output = List.generate(
      outputShape.reduce((a, b) => a * b),
      (_) => 0,
    ).reshape(outputShape);

    _interpreter!.run(input, output);

    final result = output[0] as List<int>;
    double maxConfidence = 0.0;
    int maxIndex = -1;

    for (int i = 0; i < result.length; i++) {
      final confidence = result[i] / 255.0;
      if (confidence > maxConfidence) {
        maxConfidence = confidence;
        maxIndex = i;
      }
    }

    if (maxIndex != -1 && maxIndex < _labels!.length && maxConfidence > 0.5) {
      final foodName = _labels![maxIndex].replaceAll('_', ' ');
      _lastPrediction = {'label': foodName, 'confidence': maxConfidence};
      debugPrint("LOG: TFLite recognized index $maxIndex -> '$foodName' with confidence ${(maxConfidence * 100).toStringAsFixed(1)}%");
      return foodName;
    } else {
      _lastPrediction = {'label': 'Unknown Food', 'confidence': maxConfidence};
      debugPrint("LOG: TFLite could not recognize food with high confidence. Max confidence: ${(maxConfidence * 100).toStringAsFixed(1)}%");
      return "Unknown Food";
    }
  }

  Future<void> _fetchMealData(String foodLabel) async {
    final query = foodLabel.replaceAll('_', ' ').trim();
    debugPrint("LOG: Fetching meal data (TheMealDB primary) for: '$query'");

    // 1) Try TheMealDB first
    try {
      final apiFoodLabel = query.replaceAll(' ', '_');
      final uri = Uri.parse('https://www.themealdb.com/api/json/v1/1/search.php?s=$apiFoodLabel');
      debugPrint("LOG: TheMealDB API URL: $uri");
      final response = await http.get(uri);
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['meals'] != null && data['meals'].isNotEmpty) {
          _lastMealData = data['meals'][0];
          debugPrint("LOG: SUCCESS - Meal data found in TheMealDB: ${_lastMealData?['strMeal']}");
          return;
        } else {
          debugPrint("LOG: TheMealDB returned no results for '$query'. Fallback to Spoonacular.");
        }
      } else {
        debugPrint("LOG: TheMealDB status ${response.statusCode}. Fallback to Spoonacular.");
      }
    } catch (e) {
      debugPrint('LOG: ERROR fetching meal data from TheMealDB: $e. Fallback to Spoonacular.');
    }

    // 2) Fallback to Spoonacular
    try {
      final spoonUrl = Uri.parse(
        'https://api.spoonacular.com/recipes/complexSearch?query='
        '${Uri.encodeQueryComponent(query)}&number=1&addRecipeInformation=true&instructionsRequired=true&apiKey=${Env.spoonacularApiKey}',
      );
      debugPrint("LOG: Spoonacular URL: $spoonUrl");
      final res = await http.get(spoonUrl);
      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        final results = (data['results'] as List?) ?? [];
        if (results.isNotEmpty) {
          final r = results.first as Map<String, dynamic>;
          final String title = (r['title'] as String?)?.trim() ?? query;
          final String thumb = (r['image'] as String?) ?? '';
          String instructions = (r['instructions'] as String?) ?? '';
          if (instructions.isEmpty) {
            final analyzed = (r['analyzedInstructions'] as List?) ?? [];
            if (analyzed.isNotEmpty) {
              final steps = ((analyzed.first as Map)['steps'] as List?) ?? [];
              instructions = steps.map((s) => (s['step'] ?? '').toString()).where((s) => s.isNotEmpty).join('\n');
            }
          }

          final ext = (r['extendedIngredients'] as List?) ?? [];
          final Map<String, dynamic> mealData = {
            'strMeal': title,
            'strMealThumb': thumb,
            'strInstructions': instructions,
          };
          final int count = ext.length > 20 ? 20 : ext.length;
          for (int i = 0; i < count; i++) {
            final ing = ext[i] as Map<String, dynamic>;
            final name = (ing['name'] as String?) ?? '';
            final original = (ing['original'] as String?) ?? '';
            mealData['strIngredient${i + 1}'] = name;
            mealData['strMeasure${i + 1}'] = original;
          }
          _lastMealData = mealData;
          debugPrint("LOG: SUCCESS - Spoonacular recipe found: ${mealData['strMeal']}");
        } else {
          _lastMealData = null;
          debugPrint("LOG: Spoonacular returned no results for '$query'.");
        }
      } else {
        _lastMealData = null;
        debugPrint("LOG: Spoonacular status ${res.statusCode}. Body: ${res.body}.");
      }
    } catch (e) {
      debugPrint('LOG: ERROR calling Spoonacular: $e.');
      _lastMealData = null;
    }
  }

  Future<void> _fetchNutritionalData(String foodName) async {
    final query = foodName.replaceAll('_', ' ').trim();
    debugPrint("LOG: Fetching nutritional data for: '$query' using Gemini (primary).");
    // 1) Try Gemini first
    try {
      final model = GenerativeModel(
        model: 'gemini-2.0-flash',
        apiKey: Env.geminiApiKey,
      );
      final prompt =
          'Provide typical nutritional data (calories, carbohydrates, protein, fat, fiber) for a standard serving of $query. Please respond in a clean JSON format. Each value should be a single, static string representing a typical value, not a range. For example: {"calories": "250 kcal", "carbohydrates": "30 g", "protein": "10 g", "fat": "12 g", "fiber": "3 g"}.';
      final content = [Content.text(prompt)];
      final response = await model.generateContent(content);
      if (response.text != null) {
        String jsonString = response.text!.replaceAll('```json', '').replaceAll('```', '').trim();
        _lastNutritionalData = json.decode(jsonString);
        debugPrint("LOG: Nutritional data from Gemini received successfully.");
        return;
      } else {
        debugPrint("LOG: Gemini did not return text. Fallback to API Ninjas.");
      }
    } catch (e) {
      debugPrint('LOG: ERROR fetching nutritional data from Gemini: $e. Fallback to API Ninjas.');
    }

    // 2) Fallback to API Ninjas
    try {
      final uri = Uri.parse('https://api.api-ninjas.com/v1/nutrition?query=${Uri.encodeQueryComponent(query)}');
      final res = await http.get(uri, headers: {
        'X-Api-Key': Env.ninjaApiKey,
      });
      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        if (data is List && data.isNotEmpty) {
          final first = data.first as Map<String, dynamic>;
          _lastNutritionalData = {
            'calories': '${(first['calories'] ?? 0).toString()} kcal',
            'carbohydrates': '${(first['carbohydrates_total_g'] ?? 0).toString()} g',
            'protein': '${(first['protein_g'] ?? 0).toString()} g',
            'fat': '${(first['fat_total_g'] ?? 0).toString()} g',
            'fiber': '${(first['fiber_g'] ?? 0).toString()} g',
          };
          debugPrint("LOG: Nutritional data from API Ninjas received successfully (fallback).");
          return;
        } else {
          debugPrint('LOG: API Ninjas returned empty array.');
        }
      } else {
        debugPrint('LOG: API Ninjas status ${res.statusCode}. Body: ${res.body}.');
      }
    } catch (e) {
      debugPrint('LOG: ERROR calling API Ninjas: $e.');
    }
  }

  // Lookup by barcode using Open Food Facts
  Future<void> fetchDetailsForBarcode(String barcode) async {
    debugPrint("LOG: Fetching product data via Open Food Facts for barcode: $barcode");
    _isProcessing = true;
    _isIdentifyingFood = true;
    _lastMealData = null;
    _lastNutritionalData = null;
    notifyListeners();

    try {
      final uri = Uri.parse('https://world.openfoodfacts.org/api/v2/product/$barcode.json');
      final res = await http.get(uri);
      if (res.statusCode == 200) {
        final data = json.decode(res.body) as Map<String, dynamic>;
        final product = data['product'] as Map<String, dynamic>?;
        if (product != null) {
          final name = (product['product_name'] as String?) ?? 'Unknown Product';
          final image = (product['image_url'] as String?) ?? '';
          final ingredientsText = (product['ingredients_text'] as String?) ?? '';
          final nutriments = (product['nutriments'] as Map<String, dynamic>?) ?? {};

          final Map<String, dynamic> mealData = {
            'strMeal': name,
            'strMealThumb': image,
            'strInstructions': (product['generic_name'] as String?) ?? '',
          };
          if (ingredientsText.isNotEmpty) {
            final parts = ingredientsText.split(',');
            final count = parts.length > 20 ? 20 : parts.length;
            for (int i = 0; i < count; i++) {
              final ing = parts[i].trim();
              mealData['strIngredient${i + 1}'] = ing;
              mealData['strMeasure${i + 1}'] = '';
            }
          }
          _lastMealData = mealData;

          String formatNum(dynamic v) => (v == null) ? '0' : v.toString();
          final kcal = nutriments['energy-kcal_serving'] ?? nutriments['energy-kcal_100g'] ?? nutriments['energy-kcal'];
          final carbs = nutriments['carbohydrates_serving'] ?? nutriments['carbohydrates_100g'] ?? nutriments['carbohydrates'];
          final protein = nutriments['proteins_serving'] ?? nutriments['proteins_100g'] ?? nutriments['proteins'];
          final fat = nutriments['fat_serving'] ?? nutriments['fat_100g'] ?? nutriments['fat'];
          final fiber = nutriments['fiber_serving'] ?? nutriments['fiber_100g'] ?? nutriments['fiber'];
          _lastNutritionalData = {
            'calories': '${formatNum(kcal)} kcal',
            'carbohydrates': '${formatNum(carbs)} g',
            'protein': '${formatNum(protein)} g',
            'fat': '${formatNum(fat)} g',
            'fiber': '${formatNum(fiber)} g',
          };

          _lastPrediction = {'label': name, 'confidence': 1.0};
          debugPrint('LOG: OFF product found: $name');
        } else {
          debugPrint('LOG: OFF product not found.');
        }
      } else {
        debugPrint('LOG: OFF status ${res.statusCode}. Body: ${res.body}');
      }
    } catch (e) {
      debugPrint('LOG: ERROR fetching Open Food Facts data: $e');
    } finally {
      _isIdentifyingFood = false;
      _isProcessing = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _interpreter?.close();
    super.dispose();
  }
}
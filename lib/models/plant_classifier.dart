import 'dart:io';
import 'package:google_mlkit_image_labeling/google_mlkit_image_labeling.dart';

class PlantClassifier {

  late ImageLabeler _labeler;
  bool _loaded = false;

  Future<void> loadModel() async {
    if (_loaded) return;

    final options = LocalLabelerOptions(
      modelPath: 'assets/agroscan_model.tflite',
    );

    _labeler = ImageLabeler(options: options);
    _loaded = true;
  }

  Future<Map<String, dynamic>> predict(String imagePath) async {
    if (!_loaded) await loadModel();

    final inputImage = InputImage.fromFilePath(imagePath);

    final labels = await _labeler.processImage(inputImage);

    if (labels.isEmpty) {
      return {"label": "Aucune prédiction", "confidence": 0};
    }

    final best = labels.first;

    return {
      "label": best.label,
      "confidence": best.confidence * 100,
    };
  }
}

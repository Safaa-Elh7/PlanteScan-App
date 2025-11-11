import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:image/image.dart' as img;
import 'package:flutter/services.dart' show rootBundle;

void main() {
  runApp(const AgroScanApp());
}

class AgroScanApp extends StatelessWidget {
  const AgroScanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AgroScan 🌿',
      theme: ThemeData(primarySwatch: Colors.green),
      home: const AgroScanHomePage(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class AgroScanHomePage extends StatefulWidget {
  const AgroScanHomePage({super.key});

  @override
  State<AgroScanHomePage> createState() => _AgroScanHomePageState();
}

class _AgroScanHomePageState extends State<AgroScanHomePage> {
  File? _image;
  String _result = "Aucune image sélectionnée";
  Interpreter? _interpreter;
  List<String> _labels = [];

  @override
  void initState() {
    super.initState();
    _loadModelAndLabels();
  }

  Future<void> _loadModelAndLabels() async {
    try {
      _interpreter = await Interpreter.fromAsset('assets/agroscan_model.tflite');
      final labelsData = await rootBundle.loadString('assets/labels.txt');
      _labels =
          labelsData.split('\n').where((e) => e.trim().isNotEmpty).toList();

      setState(() =>
          _result = "✅ Modèle chargé (${_labels.length} classes disponibles)");
    } catch (e) {
      setState(() => _result = "❌ Erreur de chargement du modèle : $e");
    }
  }

  Future<void> _pickImage() async {
    File? selectedImage;

    if (Platform.isAndroid || Platform.isIOS) {
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(source: ImageSource.gallery);
      if (pickedFile != null) selectedImage = File(pickedFile.path);
    } else {
      final result = await FilePicker.platform.pickFiles(type: FileType.image);
      if (result != null && result.files.isNotEmpty) {
        selectedImage = File(result.files.single.path!);
      }
    }

    if (selectedImage == null) return;

    setState(() {
      _image = selectedImage;
      _result = "🔍 Analyse en cours...";
    });

    await _predictImage(selectedImage);
  }

  Future<void> _predictImage(File imageFile) async {
    if (_interpreter == null) {
      setState(() => _result = "❌ Modèle non chargé !");
      return;
    }

    try {
      final imageBytes = await imageFile.readAsBytes();
      final decodedImage = img.decodeImage(imageBytes);
      if (decodedImage == null) {
        setState(() => _result = "⚠️ Erreur de lecture de l’image !");
        return;
      }

      // --- Étape 1 : Détection couleur végétale + saturation ---
      int vegetationPixels = 0;
      double totalSaturation = 0;
      int totalPixels = decodedImage.width * decodedImage.height;

      for (int y = 0; y < decodedImage.height; y++) {
        for (int x = 0; x < decodedImage.width; x++) {
          final p = decodedImage.getPixel(x, y);
          double r = p.r / 255.0;
          double g = p.g / 255.0;
          double b = p.b / 255.0;

          double maxRGB = [r, g, b].reduce(max);
          double minRGB = [r, g, b].reduce(min);
          double saturation =
              (maxRGB == 0) ? 0 : (maxRGB - minRGB) / maxRGB;
          totalSaturation += saturation;

          // Couleurs typiques des feuilles (vert, jaune, brun clair)
          bool isVegetation = (g > r * 1.1 && g > b * 1.1) ||
              (r > 0.35 && g > 0.35 && b < 0.25) ||
              (r > 0.3 && g > 0.25 && b < 0.2 && (r - g).abs() < 0.2);

          if (isVegetation) vegetationPixels++;
        }
      }

      double vegetationRatio = vegetationPixels / totalPixels;
      double avgSaturation = totalSaturation / totalPixels;

      // 🔹 Si presque pas de vert et saturation faible → rejeter
if (vegetationRatio < 0.03 || (avgSaturation < 0.15 && vegetationRatio < 0.20)) {
        setState(() {
          _result =
              "🚫 Image rejetée : aucune plante détectée\n(Végétation : ${(vegetationRatio * 100).toStringAsFixed(1)}% | Saturation : ${(avgSaturation * 100).toStringAsFixed(1)}%)";
        });
        return;
      }

      // --- Étape 2 : Préparer image pour le modèle ---
      final resized = img.copyResize(decodedImage, width: 224, height: 224);
      var input = List.generate(
        1,
        (_) => List.generate(
          224,
          (_) => List.generate(224, (_) => List.filled(3, 0.0)),
        ),
      );

      for (int y = 0; y < 224; y++) {
        for (int x = 0; x < 224; x++) {
          final pixel = resized.getPixel(x, y);
          input[0][y][x][0] = pixel.r / 255.0;
          input[0][y][x][1] = pixel.g / 255.0;
          input[0][y][x][2] = pixel.b / 255.0;
        }
      }

      // --- Étape 3 : Prédiction du modèle ---
      var output = List.generate(1, (_) => List.filled(_labels.length, 0.0));
      _interpreter!.run(input, output);
      List<double> scores =
          List<double>.from(output[0].map((e) => (e as num).toDouble()));

      double maxScore = scores.reduce(max);
      int maxIndex = scores.indexOf(maxScore);
      double confidence = maxScore.clamp(0.0, 1.0);

      // --- Étape 4 : Vérif label logique ---
      List<String> plantKeywords = [
        'leaf', 'spot', 'maize', 'corn', 'rice', 'wheat', 'tomato',
        'potato', 'pepper', 'apple', 'grape', 'mango', 'banana',
        'bean', 'soybean', 'plant', 'healthy', 'rust', 'blight'
      ];
      String predictedLabel = _labels[maxIndex].toLowerCase();
      bool looksLikePlant = plantKeywords.any((word) => predictedLabel.contains(word));

      // --- Étape 5 : Vérif statistique ---
      double mean = scores.reduce((a, b) => a + b) / scores.length;
      double variance =
          scores.map((s) => pow(s - mean, 2)).reduce((a, b) => a + b) / scores.length;
      double stddev = sqrt(variance);

      const double REJECT_CONFIDENCE = 0.85;
      const double REJECT_STDDEV = 0.006;

      bool reject = !looksLikePlant ||
          confidence < REJECT_CONFIDENCE ||
          stddev < REJECT_STDDEV;

      // --- Étape 6 : Affichage résultat ---
      setState(() {
        if (reject) {
          _result =
              "🚫 Image rejetée : ce n’est pas une plante connue\n(Végétation : ${(vegetationRatio * 100).toStringAsFixed(1)}% | Confiance : ${(confidence * 100).toStringAsFixed(1)}%)";
        } else {
          _result =
              "🌿 Plante détectée : ${_labels[maxIndex]}\nConfiance : ${(confidence * 100).toStringAsFixed(1)}%";
        }
      });
    } catch (e) {
      setState(() => _result = "❌ Erreur pendant la prédiction : $e");
    }
  }

  // --- Interface utilisateur ---
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AgroScan - Détection des maladies'),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _image == null
                ? const Text('Aucune image sélectionnée',
                    style: TextStyle(fontSize: 16))
                : Image.file(_image!, height: 220),
            const SizedBox(height: 30),
            Text(
              _result,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w500,
                  color: Colors.black87),
            ),
            const SizedBox(height: 40),
            ElevatedButton.icon(
              onPressed: _pickImage,
              icon: const Icon(Icons.image_search),
              label: const Text('Choisir une image'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 30, vertical: 15),
                textStyle: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

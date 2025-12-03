import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models/plant_classifier.dart';

class AgroScanApp extends StatefulWidget {
  const AgroScanApp({super.key});

  @override
  State<AgroScanApp> createState() => _AgroScanAppState();
}

class _AgroScanAppState extends State<AgroScanApp> {
  final classifier = PlantClassifier();
  final ImagePicker _picker = ImagePicker();

  File? _image;
  String _label = "Aucune analyse";
  double _confidence = 0;

  Future<void> takePhoto() async {
    final XFile? file = await _picker.pickImage(source: ImageSource.camera);

    if (file == null) return;

    setState(() {
      _image = File(file.path);
      _label = "Analyse en cours...";
      _confidence = 0;
    });

    final result = await classifier.predict(file.path);

    setState(() {
      _label = result["label"];
      _confidence = result["confidence"];
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("PlanteScan")),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _image != null ? Image.file(_image!) : const Text("Aucune image"),
            const SizedBox(height: 20),
            Text("Résultat : $_label"),
            Text("Confidence : ${_confidence.toStringAsFixed(2)} %"),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: takePhoto,
              child: const Text("Prendre une photo"),
            ),
          ],
        ),
      ),
    );
  }
}

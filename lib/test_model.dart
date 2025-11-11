import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:tflite_flutter/tflite_flutter.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    // Charger le modèle TFLite
final _ = await Interpreter.fromAsset('agroscan_model.tflite');
    print('✅ Modèle chargé avec succès !');

    // Charger les labels
    final labels = await rootBundle.loadString('assets/labels.txt');
    print('🧠 Classes détectées :');
    print(labels);  
  } catch (e) {
    print('❌ Erreur lors du chargement du modèle : $e');
  }

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('AgroScan Test')),
        body: const Center(
          child: Text(
            '✅ Test du modèle TFLite terminé',
            style: TextStyle(fontSize: 18),
          ),
        ),
      ),
    );
  }
}

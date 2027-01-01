import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:makros_nutrition/makros_nutrition.dart';

/// Photographie une étiquette et lit son texte sur le téléphone ; null si la
/// photo est abandonnée. L'image est effacée aussitôt.
Future<List<LabelText>?> photographLabel() async {
  final photo = await ImagePicker().pickImage(source: ImageSource.camera);
  if (photo == null) return null;
  final recognizer = TextRecognizer();
  try {
    final text = await recognizer.processImage(
      InputImage.fromFilePath(photo.path),
    );
    return [
      for (final block in text.blocks)
        for (final line in block.lines)
          LabelText(
            line.text,
            left: line.boundingBox.left,
            top: line.boundingBox.top,
            right: line.boundingBox.right,
            bottom: line.boundingBox.bottom,
          ),
    ];
  } finally {
    await recognizer.close();
    try {
      await File(photo.path).delete();
    } on FileSystemException {
      // Fichier temporaire : Android le nettoiera.
    }
  }
}

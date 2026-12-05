import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// On-Device OCR Engine for Kinetic Notes.
///
/// Fully offline Image-to-Text conversion using Google ML Kit.
/// Extracts typed or handwritten text from images and returns the raw string.
class OcrService {
  OcrService._internal();
  static final OcrService instance = OcrService._internal();

  /// Extracts recognized text from an image at [imagePath].
  ///
  /// Cleans up the [TextRecognizer] immediately after processing.
  /// Returns empty string if the file doesn't exist or no text was recognized.
  Future<String> extractTextFromPath(String imagePath) async {
    if (kIsWeb) return '';
    final file = File(imagePath);
    if (!await file.exists()) {
      debugPrint('[OcrService] File does not exist: $imagePath');
      return '';
    }
    return extractTextFromFile(file);
  }

  /// Extracts recognized text directly from a [File].
  Future<String> extractTextFromFile(File imageFile) async {
    final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final inputImage = InputImage.fromFile(imageFile);
      final RecognizedText recognizedText =
          await textRecognizer.processImage(inputImage);
      return recognizedText.text.trim();
    } catch (e) {
      debugPrint('[OcrService] Error extracting text: $e');
      return '';
    } finally {
      await textRecognizer.close();
    }
  }
}

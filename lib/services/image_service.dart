import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

/// Service for picking, cropping, and persisting local images for notes.
class ImageService {
  ImageService._internal();
  static final ImageService instance = ImageService._internal();

  final ImagePicker _picker = ImagePicker();
  final Uuid _uuid = const Uuid();

  /// Returns the application directory dedicated to note images.
  Future<Directory> getNoteImagesDirectory() async {
    final docsDir = await getApplicationDocumentsDirectory();
    final imagesDir = Directory(p.join(docsDir.path, 'note_images'));
    if (!await imagesDir.exists()) {
      await imagesDir.create(recursive: true);
    }
    return imagesDir;
  }

  /// Picks an image from [ImageSource.camera] or [ImageSource.gallery].
  Future<File?> pickImage(ImageSource source) async {
    if (kIsWeb) return null;
    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: source,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 85,
      );
      if (pickedFile == null) return null;
      return File(pickedFile.path);
    } catch (e) {
      debugPrint('[ImageService] Failed to pick image: $e');
      return null;
    }
  }

  /// Launches the cropper tool on [sourcePath].
  Future<File?> cropImage(String sourcePath) async {
    if (kIsWeb) return null;
    try {
      final CroppedFile? cropped = await ImageCropper().cropImage(
        sourcePath: sourcePath,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Crop & Orient Media',
            toolbarColor: Colors.deepPurple,
            toolbarWidgetColor: Colors.white,
            initAspectRatio: CropAspectRatioPreset.original,
            lockAspectRatio: false,
          ),
          IOSUiSettings(
            title: 'Crop & Orient Media',
          ),
        ],
      );
      if (cropped == null) return null;
      return File(cropped.path);
    } catch (e) {
      debugPrint('[ImageService] Failed to crop image: $e');
      return File(sourcePath); // Fallback to uncropped original
    }
  }

  /// Saves a file permanently in local app directory and returns absolute path.
  Future<String> saveImagePermanently(File sourceFile) async {
    final dir = await getNoteImagesDirectory();
    final ext = p.extension(sourceFile.path).isNotEmpty
        ? p.extension(sourceFile.path)
        : '.jpg';
    final targetPath = p.join(dir.path, 'img_${_uuid.v4()}$ext');
    final savedFile = await sourceFile.copy(targetPath);
    return savedFile.path;
  }

  /// Deletes an image from storage if it exists.
  Future<void> deleteImage(String path) async {
    if (kIsWeb) return;
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      debugPrint('[ImageService] Error deleting image: $e');
    }
  }
}

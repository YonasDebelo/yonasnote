import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

/// Typed exception thrown when image selection, validation, cropping, or
/// persistence fails so callers can surface errors without crashing.
class ImageServiceException implements Exception {
  ImageServiceException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => 'ImageServiceException: $message';
}

typedef ImagePickCallback = Future<XFile?> Function(ImageSource source);
typedef ImageCropCallback = Future<CroppedFile?> Function(String sourcePath);
typedef LostPickerDataCallback = Future<LostDataResponse> Function();
typedef LostCropperDataCallback = Future<CroppedFile?> Function();
typedef DirectoryProvider = Future<Directory> Function();
typedef ImageBytesValidator = Future<bool> Function(Uint8List bytes);

/// Service for picking, validating, cropping, and persisting local images for notes.
class ImageService {
  ImageService._internal({
    this._pickHandler,
    this._cropHandler,
    this._lostPickerHandler,
    this._lostCropperHandler,
    DirectoryProvider? documentsDirectoryProvider,
    DirectoryProvider? tempDirectoryProvider,
    ImageBytesValidator? imageValidator,
  })  : _documentsDirectoryProvider =
            documentsDirectoryProvider ?? getApplicationDocumentsDirectory,
        _tempDirectoryProvider = tempDirectoryProvider ?? getTemporaryDirectory,
        _imageValidator = imageValidator ?? _defaultValidateImageBytes;

  @visibleForTesting
  factory ImageService.forTesting({
    ImagePickCallback? pickHandler,
    ImageCropCallback? cropHandler,
    LostPickerDataCallback? lostPickerHandler,
    LostCropperDataCallback? lostCropperHandler,
    DirectoryProvider? documentsDirectoryProvider,
    DirectoryProvider? tempDirectoryProvider,
    ImageBytesValidator? imageValidator,
  }) {
    return ImageService._internal(
      pickHandler: pickHandler,
      cropHandler: cropHandler,
      lostPickerHandler: lostPickerHandler,
      lostCropperHandler: lostCropperHandler,
      documentsDirectoryProvider: documentsDirectoryProvider,
      tempDirectoryProvider: tempDirectoryProvider,
      imageValidator: imageValidator,
    );
  }

  static final ImageService instance = ImageService._internal();

  final ImagePicker _picker = ImagePicker();
  final Uuid _uuid = const Uuid();
  final ImagePickCallback? _pickHandler;
  final ImageCropCallback? _cropHandler;
  final LostPickerDataCallback? _lostPickerHandler;
  final LostCropperDataCallback? _lostCropperHandler;
  final DirectoryProvider _documentsDirectoryProvider;
  final DirectoryProvider _tempDirectoryProvider;
  final ImageBytesValidator _imageValidator;

  /// Returns the application directory dedicated to note images.
  Future<Directory> getNoteImagesDirectory() async {
    final docsDir = await _documentsDirectoryProvider();
    final imagesDir = Directory(p.join(docsDir.path, 'note_images'));
    if (!await imagesDir.exists()) {
      await imagesDir.create(recursive: true);
    }
    return imagesDir;
  }

  /// Picks an image from [ImageSource.camera] or [ImageSource.gallery].
  ///
  /// Returns `null` only when the user cancels selection.
  /// Throws [ImageServiceException] for permission failures, inaccessible URIs,
  /// empty files, or unsupported/corrupted image data.
  Future<File?> pickImage(ImageSource source) async {
    if (kIsWeb) return null;
    try {
      final XFile? pickedFile = _pickHandler != null
          ? await _pickHandler(source)
          : await _picker.pickImage(
              source: source,
              maxWidth: 2048,
              maxHeight: 2048,
              imageQuality: 85,
            );
      if (pickedFile == null) return null;
      return await _materializeAndValidateXFile(pickedFile);
    } on ImageServiceException {
      rethrow;
    } on PlatformException catch (e) {
      debugPrint('[ImageService] Platform error picking image: $e');
      throw ImageServiceException(_describePlatformError(e), cause: e);
    } catch (e) {
      debugPrint('[ImageService] Failed to pick image: $e');
      throw ImageServiceException(
        'Could not open or read the selected image.',
        cause: e,
      );
    }
  }

  /// Launches the cropper tool on [sourcePath].
  ///
  /// Returns `null` when the user cancels cropping.
  /// Throws [ImageServiceException] if [sourcePath] is inaccessible or
  /// cropping fails with an error.
  Future<File?> cropImage(String sourcePath) async {
    if (kIsWeb) return null;
    final trimmed = sourcePath.trim();
    if (trimmed.isEmpty || trimmed.startsWith('content://')) {
      throw ImageServiceException(
        'Image path is inaccessible for cropping.',
      );
    }
    final sourceFile = File(trimmed);
    if (!await sourceFile.exists() || await sourceFile.length() <= 0) {
      throw ImageServiceException(
        'Selected image file is missing or empty.',
      );
    }

    try {
      final CroppedFile? cropped = _cropHandler != null
          ? await _cropHandler(trimmed)
          : await ImageCropper().cropImage(
              sourcePath: trimmed,
              compressFormat: ImageCompressFormat.jpg,
              compressQuality: 90,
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
      return await _validateReadableFile(
        cropped.path,
        failureMessage: 'Cropped image file could not be read.',
      );
    } on ImageServiceException {
      rethrow;
    } on MissingPluginException catch (e) {
      debugPrint('[ImageService] Cropper plugin unavailable: $e');
      return null;
    } on PlatformException catch (e) {
      debugPrint('[ImageService] Platform error cropping image: $e');
      throw ImageServiceException(
        'Image cropping failed: ${e.message ?? e.code}',
        cause: e,
      );
    } catch (e) {
      debugPrint('[ImageService] Failed to crop image: $e');
      throw ImageServiceException(
        'Image cropping failed unexpectedly.',
        cause: e,
      );
    }
  }

  /// Recovers any pending image lost when Android killed the MainActivity
  /// while the external gallery, camera, or cropper activity was in foreground.
  Future<File?> recoverLostImage() async {
    if (kIsWeb) return null;
    if (_lostCropperHandler == null &&
        _lostPickerHandler == null &&
        defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }

    try {
      final cropped = _lostCropperHandler != null
          ? await _lostCropperHandler()
          : await ImageCropper().recoverImage();
      if (cropped != null && cropped.path.isNotEmpty) {
        return await _validateReadableFile(
          cropped.path,
          failureMessage: 'Recovered cropped image is invalid.',
        );
      }
    } catch (e) {
      debugPrint('[ImageService] Error recovering cropped image: $e');
    }

    try {
      final response = _lostPickerHandler != null
          ? await _lostPickerHandler()
          : await _picker.retrieveLostData();
      if (response.isEmpty) return null;
      if (response.file != null) {
        return await _materializeAndValidateXFile(response.file!);
      }
      if (response.exception != null) {
        throw ImageServiceException(
          _describePlatformError(response.exception!),
          cause: response.exception,
        );
      }
    } on ImageServiceException {
      rethrow;
    } catch (e) {
      debugPrint('[ImageService] Error retrieving lost picker data: $e');
    }
    return null;
  }

  /// Saves a validated image file permanently in local app directory and
  /// returns its absolute path.
  Future<String> saveImagePermanently(File sourceFile) async {
    final validated = await _validateReadableFile(
      sourceFile.path,
      failureMessage: 'Cannot save missing or unreadable image.',
    );
    final dir = await getNoteImagesDirectory();
    final rawExt = p.extension(validated.path).toLowerCase();
    final ext = _isSupportedExtension(rawExt) ? rawExt : '.jpg';
    final targetPath = p.join(dir.path, 'img_${_uuid.v4()}$ext');
    final savedFile = await validated.copy(targetPath);
    if (!await savedFile.exists() || await savedFile.length() <= 0) {
      throw ImageServiceException('Failed to write image to local storage.');
    }
    return savedFile.path;
  }

  /// Deletes an image from storage if it exists.
  Future<void> deleteImage(String path) async {
    if (kIsWeb || path.trim().isEmpty) return;
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      debugPrint('[ImageService] Error deleting image: $e');
    }
  }

  Future<File> _materializeAndValidateXFile(XFile pickedFile) async {
    final rawPath = pickedFile.path.trim();
    if (rawPath.isEmpty) {
      throw ImageServiceException('Selected image path is empty.');
    }

    // If Android returned an unresolved content:// URI or non-existent path,
    // materialize the stream bytes into our temporary directory first.
    if (rawPath.startsWith('content://') || !await File(rawPath).exists()) {
      Uint8List bytes;
      try {
        bytes = await pickedFile.readAsBytes();
      } catch (e) {
        throw ImageServiceException(
          'Selected image URI is inaccessible.',
          cause: e,
        );
      }
      if (bytes.isEmpty) {
        throw ImageServiceException('Selected image is empty.');
      }
      final valid = await _imageValidator(bytes);
      if (!valid) {
        throw ImageServiceException(
          'Unsupported or corrupted image file.',
        );
      }
      final tempDir = await _tempDirectoryProvider();
      if (!await tempDir.exists()) {
        await tempDir.create(recursive: true);
      }
      final rawExt = p.extension(pickedFile.name).toLowerCase();
      final ext = _isSupportedExtension(rawExt) ? rawExt : '.jpg';
      final staged = File(p.join(tempDir.path, 'picked_${_uuid.v4()}$ext'));
      await staged.writeAsBytes(bytes, flush: true);
      return staged;
    }

    return _validateReadableFile(
      rawPath,
      failureMessage: 'Selected image file is inaccessible or empty.',
    );
  }

  Future<File> _validateReadableFile(
    String path, {
    required String failureMessage,
  }) async {
    final trimmed = path.trim();
    if (trimmed.isEmpty || trimmed.startsWith('content://')) {
      throw ImageServiceException(failureMessage);
    }
    final file = File(trimmed);
    if (!await file.exists()) {
      throw ImageServiceException(failureMessage);
    }
    final length = await file.length();
    if (length <= 0) {
      throw ImageServiceException('Selected image file is empty.');
    }
    final Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (e) {
      throw ImageServiceException(failureMessage, cause: e);
    }
    final valid = await _imageValidator(bytes);
    if (!valid) {
      throw ImageServiceException(
        'Unsupported or corrupted image file.',
      );
    }
    return file;
  }

  static bool _isSupportedExtension(String ext) {
    return const {
      '.jpg',
      '.jpeg',
      '.png',
      '.gif',
      '.webp',
      '.bmp',
      '.heic',
      '.heif',
    }.contains(ext);
  }

  static String _describePlatformError(PlatformException e) {
    switch (e.code) {
      case 'camera_access_denied':
        return 'Camera permission was denied.';
      case 'photo_access_denied':
        return 'Photo library permission was denied.';
      case 'no_available_camera':
        return 'No camera is available on this device.';
      case 'no_valid_image_uri':
      case 'missing_valid_image_uri':
        return 'The selected image URI could not be accessed.';
      case 'already_active':
        return 'Image picker is already open.';
      default:
        return e.message?.isNotEmpty == true
            ? e.message!
            : 'Unable to access the selected image (${e.code}).';
    }
  }

  static Future<bool> _defaultValidateImageBytes(Uint8List bytes) async {
    if (bytes.length < 8) return false;
    if (!_hasRecognizedImageSignature(bytes)) return false;
    if (_isHeifSignature(bytes)) return true;

    ui.Codec? codec;
    try {
      codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final valid = frame.image.width > 0 && frame.image.height > 0;
      frame.image.dispose();
      return valid;
    } catch (_) {
      return false;
    } finally {
      codec?.dispose();
    }
  }

  static bool _hasRecognizedImageSignature(Uint8List bytes) {
    // PNG: 89 50 4E 47 0D 0A 1A 0A
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return true;
    }
    // JPEG: FF D8 FF
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return true;
    }
    // GIF: GIF87a / GIF89a
    if (bytes.length >= 6 &&
        bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x38) {
      return true;
    }
    // WebP: RIFF....WEBP
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return true;
    }
    // BMP: BM
    if (bytes.length >= 2 && bytes[0] == 0x42 && bytes[1] == 0x4D) {
      return true;
    }
    if (_isHeifSignature(bytes)) {
      return true;
    }
    return false;
  }

  static bool _isHeifSignature(Uint8List bytes) {
    if (bytes.length < 12) return false;
    // ISO Base Media File Format: bytes 4..7 == 'ftyp'
    if (bytes[4] != 0x66 ||
        bytes[5] != 0x74 ||
        bytes[6] != 0x79 ||
        bytes[7] != 0x70) {
      return false;
    }
    final brand = String.fromCharCodes(bytes.sublist(8, 12)).toLowerCase();
    return const {'heic', 'heix', 'hevc', 'hevx', 'mif1', 'msf1'}.contains(brand);
  }
}

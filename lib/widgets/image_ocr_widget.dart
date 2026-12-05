import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:kinetic_notes/services/ocr_service.dart';

/// Modal dialog or bottom sheet for viewing an image and running on-device OCR.
class ImageOcrModal extends StatefulWidget {
  final String imagePath;
  final ValueChanged<String>? onInsertIntoNote;

  const ImageOcrModal({
    super.key,
    required this.imagePath,
    this.onInsertIntoNote,
  });

  static Future<void> show({
    required BuildContext context,
    required String imagePath,
    ValueChanged<String>? onInsertIntoNote,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ImageOcrModal(
        imagePath: imagePath,
        onInsertIntoNote: onInsertIntoNote,
      ),
    );
  }

  @override
  State<ImageOcrModal> createState() => _ImageOcrModalState();
}

class _ImageOcrModalState extends State<ImageOcrModal> {
  bool _isProcessing = false;
  String? _extractedText;
  String? _error;

  Future<void> _runOcr() async {
    setState(() {
      _isProcessing = true;
      _error = null;
    });

    try {
      final text = await OcrService.instance.extractTextFromPath(widget.imagePath);
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        if (text.isEmpty) {
          _error = 'No legible text detected in this image.';
        } else {
          _extractedText = text;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _error = 'OCR recognition failed: $e';
      });
    }
  }

  void _copyToClipboard() {
    if (_extractedText != null && _extractedText!.isNotEmpty) {
      Clipboard.setData(ClipboardData(text: _extractedText!));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Extracted text copied to clipboard!')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final file = File(widget.imagePath);

    return Container(
      height: MediaQuery.of(context).size.height * 0.8,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.document_scanner, color: colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                'Media OCR & Intelligence',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Image preview container
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              height: 180,
              color: Colors.black12,
              child: file.existsSync()
                  ? Image.file(file, fit: BoxFit.contain)
                  : const Center(child: Text('Image preview not available')),
            ),
          ),
          const SizedBox(height: 16),

          // Action button
          if (_extractedText == null)
            ElevatedButton.icon(
              onPressed: _isProcessing ? null : _runOcr,
              icon: _isProcessing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.text_fields),
              label: Text(_isProcessing
                  ? 'Extracting Text On-Device...'
                  : 'Extract Text with OCR'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),

          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(color: colorScheme.error),
              textAlign: TextAlign.center,
            ),
          ],

          if (_extractedText != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  'Extracted Text',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Copy',
                  icon: const Icon(Icons.copy, size: 20),
                  onPressed: _copyToClipboard,
                ),
                if (widget.onInsertIntoNote != null)
                  ElevatedButton.icon(
                    icon: const Icon(Icons.input, size: 18),
                    label: const Text('Insert into Note'),
                    onPressed: () {
                      widget.onInsertIntoNote!(_extractedText!);
                      Navigator.of(context).pop();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest.withOpacity(0.5),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colorScheme.outlineVariant),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    _extractedText!,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:perfect_freehand/perfect_freehand.dart';
import 'package:uuid/uuid.dart';

class DrawnStroke {
  final List<PointVector> points;
  final Color color;
  final double size;

  DrawnStroke({
    required this.points,
    required this.color,
    required this.size,
  });
}

/// Canvas dialog/screen for drawing sketches to embed inside notes.
class DrawingCanvasDialog extends StatefulWidget {
  const DrawingCanvasDialog({super.key});

  static Future<String?> show(BuildContext context) {
    return Navigator.of(context).push<String>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (ctx) => const DrawingCanvasDialog(),
      ),
    );
  }

  @override
  State<DrawingCanvasDialog> createState() => _DrawingCanvasDialogState();
}

class _DrawingCanvasDialogState extends State<DrawingCanvasDialog> {
  final List<DrawnStroke> _strokes = [];
  final List<DrawnStroke> _undoneStrokes = [];
  List<PointVector> _currentPoints = [];

  Color _selectedColor = Colors.black;
  double _strokeWidth = 6.0;
  bool _isSaving = false;

  final List<Color> _availableColors = [
    Colors.black,
    Colors.red,
    Colors.blue,
    Colors.green,
    Colors.orange,
    Colors.purple,
    Colors.brown,
    Colors.white,
  ];

  void _onPanStart(DragStartDetails details) {
    setState(() {
      _currentPoints = [
        PointVector(details.localPosition.dx, details.localPosition.dy)
      ];
      _undoneStrokes.clear();
    });
  }

  void _onPanUpdate(DragUpdateDetails details) {
    setState(() {
      _currentPoints.add(
        PointVector(details.localPosition.dx, details.localPosition.dy),
      );
    });
  }

  void _onPanEnd(DragEndDetails details) {
    if (_currentPoints.isNotEmpty) {
      setState(() {
        _strokes.add(
          DrawnStroke(
            points: List.from(_currentPoints),
            color: _selectedColor,
            size: _strokeWidth,
          ),
        );
        _currentPoints = [];
      });
    }
  }

  void _undo() {
    if (_strokes.isNotEmpty) {
      setState(() {
        _undoneStrokes.add(_strokes.removeLast());
      });
    }
  }

  void _redo() {
    if (_undoneStrokes.isNotEmpty) {
      setState(() {
        _strokes.add(_undoneStrokes.removeLast());
      });
    }
  }

  void _clear() {
    setState(() {
      _strokes.clear();
      _undoneStrokes.clear();
      _currentPoints.clear();
    });
  }

  Future<void> _saveDrawing() async {
    if (_strokes.isEmpty) {
      Navigator.of(context).pop();
      return;
    }

    setState(() => _isSaving = true);
    try {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final size = MediaQuery.of(context).size;

      // Fill white background
      canvas.drawRect(
        Rect.fromLTWH(0, 0, size.width, size.height),
        Paint()..color = Colors.white,
      );

      final painter = FreehandPainter(
        strokes: _strokes,
        currentPoints: const [],
        currentColor: _selectedColor,
        currentSize: _strokeWidth,
      );
      painter.paint(canvas, size);

      final picture = recorder.endRecording();
      final img =
          await picture.toImage(size.width.toInt(), size.height.toInt());
      final byteData = await img.toByteData(format: ui.ImageByteFormat.png);

      if (byteData != null) {
        final docsDir = await getApplicationDocumentsDirectory();
        final drawingsDir = Directory(p.join(docsDir.path, 'drawings'));
        if (!await drawingsDir.exists()) {
          await drawingsDir.create(recursive: true);
        }

        final filename = 'drawing_${const Uuid().v4()}.png';
        final file = File(p.join(drawingsDir.path, filename));
        await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);

        if (mounted) {
          Navigator.of(context).pop(file.path);
        }
      }
    } catch (e) {
      debugPrint('[DrawingCanvas] Save error: $e');
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Sketch & Draw'),
        backgroundColor: theme.colorScheme.surface,
        actions: [
          IconButton(
            icon: const Icon(Icons.undo),
            onPressed: _strokes.isNotEmpty ? _undo : null,
          ),
          IconButton(
            icon: const Icon(Icons.redo),
            onPressed: _undoneStrokes.isNotEmpty ? _redo : null,
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: _strokes.isNotEmpty ? _clear : null,
          ),
          IconButton(
            icon: _isSaving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check),
            onPressed: _isSaving ? null : _saveDrawing,
          ),
        ],
      ),
      body: Column(
        children: [
          // Color & Size palette bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.5),
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _availableColors.map((c) {
                        final isSelected = _selectedColor == c;
                        return GestureDetector(
                          onTap: () => setState(() => _selectedColor = c),
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: c,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isSelected
                                    ? theme.colorScheme.primary
                                    : Colors.grey.withOpacity(0.5),
                                width: isSelected ? 3 : 1,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 100,
                  child: Slider(
                    value: _strokeWidth,
                    min: 2,
                    max: 20,
                    onChanged: (val) => setState(() => _strokeWidth = val),
                  ),
                ),
              ],
            ),
          ),

          // Canvas
          Expanded(
            child: GestureDetector(
              onPanStart: _onPanStart,
              onPanUpdate: _onPanUpdate,
              onPanEnd: _onPanEnd,
              child: CustomPaint(
                painter: FreehandPainter(
                  strokes: _strokes,
                  currentPoints: _currentPoints,
                  currentColor: _selectedColor,
                  currentSize: _strokeWidth,
                ),
                size: Size.infinite,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class FreehandPainter extends CustomPainter {
  final List<DrawnStroke> strokes;
  final List<PointVector> currentPoints;
  final Color currentColor;
  final double currentSize;

  FreehandPainter({
    required this.strokes,
    required this.currentPoints,
    required this.currentColor,
    required this.currentSize,
  });

  @override
  void paint(Canvas canvas, Size size) {
    for (final stroke in strokes) {
      _drawStroke(canvas, stroke.points, stroke.color, stroke.size);
    }
    if (currentPoints.isNotEmpty) {
      _drawStroke(canvas, currentPoints, currentColor, currentSize);
    }
  }

  void _drawStroke(
      Canvas canvas, List<PointVector> points, Color color, double strokeSize) {
    if (points.isEmpty) return;

    final outline = getStroke(
      points,
      options: StrokeOptions(
        size: strokeSize,
        thinning: 0.5,
        smoothing: 0.5,
        streamline: 0.5,
      ),
    );

    if (outline.isEmpty) return;

    final path = Path();
    path.moveTo(outline.first.dx, outline.first.dy);
    for (int i = 1; i < outline.length; i++) {
      path.lineTo(outline[i].dx, outline[i].dy);
    }
    path.close();

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant FreehandPainter oldDelegate) => true;
}

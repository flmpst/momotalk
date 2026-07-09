import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

class CropPage extends StatefulWidget {
  final String imagePath;
  const CropPage({super.key, required this.imagePath});

  @override
  State<CropPage> createState() => _CropPageState();
}

class _CropPageState extends State<CropPage> {
  final TransformationController _controller = TransformationController();
  double _viewW = 0, _viewH = 0, _cropSize = 0, _cropLeft = 0, _cropTop = 0;

  Future<void> _confirm() async {
    final file = File(widget.imagePath);
    if (!await file.exists()) return;

    final data = await file.readAsBytes();
    final decoded = img.decodeImage(data);
    if (decoded == null) return;

    final aspectRatio = decoded.width / decoded.height;
    double dispW, dispH;
    if (aspectRatio > _viewW / _viewH) {
      dispW = _viewW;
      dispH = dispW / aspectRatio;
    } else {
      dispH = _viewH;
      dispW = dispH * aspectRatio;
    }

    final offsetX = (_viewW - dispW) / 2;
    final offsetY = (_viewH - dispH) / 2;
    final inv = Matrix4.inverted(_controller.value);

    Offset toImage(double vx, double vy) {
      final v = MatrixUtils.transformPoint(inv, Offset(vx, vy));
      return Offset(v.dx - offsetX, v.dy - offsetY);
    }

    final tl = toImage(_cropLeft, _cropTop);
    final br = toImage(_cropLeft + _cropSize, _cropTop + _cropSize);

    final x = (tl.dx * decoded.width / dispW).round();
    final y = (tl.dy * decoded.height / dispH).round();
    int w = ((br.dx - tl.dx) * decoded.width / dispW).round();
    int h = ((br.dy - tl.dy) * decoded.height / dispH).round();

    if (x >= decoded.width || y >= decoded.height || w <= 0 || h <= 0) return;

    if (x + w > decoded.width) w = decoded.width - x;
    if (y + h > decoded.height) h = decoded.height - y;
    final size = min(w, h);
    final cx = x + (w - size) ~/ 2;
    final cy = y + (h - size) ~/ 2;

    final croppedImage = img.copyCrop(decoded, x: cx, y: cy, width: size, height: size);
    final bytes = img.encodePng(croppedImage);

    final outFile = File('${Directory.systemTemp.path}/avatar_cropped.png');
    await outFile.writeAsBytes(bytes);

    if (mounted) Navigator.pop(context, XFile(outFile.path));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          TextButton(
            onPressed: _confirm,
            child: const Text('确定', style: TextStyle(color: Colors.white, fontSize: 16)),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          _viewW = constraints.maxWidth;
          _viewH = constraints.maxHeight;
          _cropSize = min(_viewW, _viewH) * 0.85;
          _cropLeft = (_viewW - _cropSize) / 2;
          _cropTop = (_viewH - _cropSize) / 2;

          return Stack(
            children: [
              InteractiveViewer(
                transformationController: _controller,
                child: Center(
                  child: Image.file(
                    File(widget.imagePath),
                    fit: BoxFit.contain,
                  ),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _CropOverlayPainter(
                      cropRect: Rect.fromLTWH(_cropLeft, _cropTop, _cropSize, _cropSize),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CropOverlayPainter extends CustomPainter {
  final Rect cropRect;
  _CropOverlayPainter({required this.cropRect});

  @override
  void paint(Canvas canvas, Size size) {
    final overlayPaint = Paint()..color = Colors.black54;
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, cropRect.top), overlayPaint);
    canvas.drawRect(Rect.fromLTWH(0, cropRect.bottom, size.width, size.height - cropRect.bottom), overlayPaint);
    canvas.drawRect(Rect.fromLTWH(0, cropRect.top, cropRect.left, cropRect.height), overlayPaint);
    canvas.drawRect(Rect.fromLTWH(cropRect.right, cropRect.top, size.width - cropRect.right, cropRect.height), overlayPaint);

    final borderPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRect(cropRect, borderPaint);
  }

  @override
  bool shouldRepaint(_CropOverlayPainter old) => old.cropRect != cropRect;
}

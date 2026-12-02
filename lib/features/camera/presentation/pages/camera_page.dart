import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:camera/camera.dart';
import 'package:flutter_food_recog/core/providers/camera_provider.dart';
import 'package:flutter_food_recog/core/providers/food_recognition_provider.dart';
import 'package:flutter_food_recog/core/routes/app_router.dart';
import 'package:flutter_food_recog/core/utils/snackbar_utils.dart';

class CameraPage extends StatefulWidget {
  const CameraPage({super.key});

  @override
  State<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends State<CameraPage> {
  late final CameraProvider _cameraProvider;
  bool _isStreaming = false;
  bool _isProcessingFrame = false;
  int _lastInferenceMs = 0;
  String _detectedFoodLabel = "";
  bool _isFood = false;

  @override
  void initState() {
    super.initState();
    _cameraProvider = context.read<CameraProvider>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeStartImageStream();
    });
  }

  Future<void> _onScanBarcode(BuildContext context) async {
    final controller = TextEditingController();
    final cameraProvider = context.read<CameraProvider>();
    final foodProvider = context.read<FoodRecognitionProvider>();

    String? barcode = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Enter Barcode'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(hintText: 'e.g. 8999999999999'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final text = controller.text.trim();
              if (text.isNotEmpty) {
                Navigator.pop(ctx, text);
              }
            },
            child: const Text('Search'),
          ),
        ],
      ),
    );

    if (barcode == null || barcode.isEmpty) return;

    try {
      if (_isStreaming && cameraProvider.controller!.value.isStreamingImages) {
        await cameraProvider.controller!.stopImageStream();
        _isStreaming = false;
      }
      foodProvider.clearLastData();
      // Start fetching before navigating so ResultPage can immediately show data/progress
      unawaited(foodProvider.fetchDetailsForBarcode(barcode));
      if (!context.mounted) return;
      Navigator.pushReplacementNamed(context, AppRouter.result, arguments: '');
    } catch (e) {
      if (!context.mounted) return;
      SnackbarUtils(
        text: 'Barcode lookup failed: $e',
        backgroundColor: Colors.red,
      ).showErrorSnackBar(context);
    }
  }

  @override
  void dispose() {
    if (_cameraProvider.controller != null &&
        _cameraProvider.controller!.value.isStreamingImages) {
      _cameraProvider.controller!.stopImageStream();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cameraProvider = context.watch<CameraProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Take Photo', style: TextStyle(color: Colors.white)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_scanner),
            tooltip: 'Scan Barcode',
            onPressed: () => _onScanBarcode(context),
          ),
        ],
      ),
      extendBodyBehindAppBar: true,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (cameraProvider.isInitialized &&
              cameraProvider.controller!.value.isInitialized)
            CameraPreview(cameraProvider.controller!)
          else
            const Center(child: CircularProgressIndicator()),
          // Green overlay frame when food detected
          if (_isFood)
            IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.greenAccent, width: 4),
                ),
              ),
            ),
          // Centered pill label
          if (_detectedFoodLabel.isNotEmpty)
            Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.only(top: 100),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: _isFood ? Colors.greenAccent : Colors.redAccent, width: 2),
                  ),
                  child: Text(
                    _detectedFoodLabel,
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ),
          if (cameraProvider.isProcessing)
            Container(
              color: Colors.black54,
              child: const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: cameraProvider.isProcessing
            ? null
            : () => _captureAndProcess(context),
        child: const Icon(Icons.camera),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    );
  }

  // ** FUNGSI DIPERBAIKI UNTUK MENGEMBALIKAN CROP **
  Future<void> _captureAndProcess(BuildContext context) async {
    final cameraProvider = context.read<CameraProvider>();

    if (!cameraProvider.isInitialized || cameraProvider.isProcessing) return;

    try {
      // Stop stream during capture on some platforms
      if (_isStreaming && cameraProvider.controller!.value.isStreamingImages) {
        await cameraProvider.controller!.stopImageStream();
        _isStreaming = false;
      }
      // 1. Ambil gambar dari kamera
      final imagePath = await cameraProvider.captureImage();
      if (imagePath == null || !context.mounted) return;

      // 2. Lakukan proses crop pada gambar yang diambil
      final croppedPath = await cameraProvider.cropImage(imagePath);
      if (croppedPath == null || !context.mounted) return;

      // 3. Navigasi ke halaman hasil dengan gambar yang sudah di-crop
      Navigator.pushReplacementNamed(
        context,
        AppRouter.result,
        arguments: croppedPath,
      );
      // Optionally restart stream when returning back to this page in future
    } catch (e) {
      if (!context.mounted) return;
      SnackbarUtils(
        text: 'Error processing image: $e',
        backgroundColor: Colors.red,
      ).showErrorSnackBar(context);
    }
  }

  void _maybeStartImageStream() {
    final controller = _cameraProvider.controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (_isStreaming || controller.value.isStreamingImages) return;

    controller.startImageStream((CameraImage image) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      if (_isProcessingFrame || (now - _lastInferenceMs) < 350) return;
      _isProcessingFrame = true;

      try {
        final foodProvider = context.read<FoodRecognitionProvider>();
        final result = await foodProvider.classifyCameraImage(image);
        _lastInferenceMs = now;
        if (!mounted) return;
        setState(() {
          _isFood = (result['isFood'] as bool?) ?? false;
          final label = (result['label'] as String?) ?? '';
          _detectedFoodLabel = label.isEmpty
              ? ''
              : _isFood
                  ? label.toUpperCase()
                  : 'NOT FOOD';
        });
      } catch (_) {
        // ignore frame errors
      } finally {
        _isProcessingFrame = false;
      }
    });
    _isStreaming = true;
  }
}

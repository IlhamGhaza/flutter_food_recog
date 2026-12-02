import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_food_recog/core/providers/camera_provider.dart';
import 'package:flutter_food_recog/core/routes/app_router.dart';
import 'package:flutter_food_recog/core/utils/snackbar_utils.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('BiteLens')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: Image.asset(
                        'assets/logo/bitelens_icon.png',
                        width: 96,
                        height: 96,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'BiteLens',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Take a photo or select an image to identify food and get ingredients + nutrition.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 28),
                    Card(
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(color: cs.outlineVariant),
                      ),
                      color: cs.surface,
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: () => _navigateToCamera(context),
                                icon: const Icon(Icons.camera_alt_rounded),
                                label: const Text('Take Photo'),
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: () => _selectFromGallery(context),
                                icon: const Icon(Icons.photo_library_rounded),
                                label: const Text('Select from Gallery'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Powered by Gemini + TheMealDB',
                      style: theme.textTheme.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      
    );
  }

  Future<void> _navigateToCamera(BuildContext context) async {
    final cameraProvider = context.read<CameraProvider>();

    try {
      await cameraProvider.initializeCamera();
      if (!context.mounted) return;

      Navigator.pushNamed(context, AppRouter.camera);
    } catch (e) {
      if (!context.mounted) return;
      SnackbarUtils(
        text: 'Failed to initialize camera: $e',
        backgroundColor: Colors.red,
      ).showErrorSnackBar(context);
    }
  }

  Future<void> _selectFromGallery(BuildContext context) async {
    final cameraProvider = context.read<CameraProvider>();
    // final foodRecognitionProvider = context.read<FoodRecognitionProvider>(); // Not used directly here anymore

    try {
      final imagePath = await cameraProvider.pickImageFromGallery();
      if (imagePath == null || !context.mounted) return;

      final croppedPath = await cameraProvider.cropImage(imagePath);
      if (croppedPath == null || !context.mounted) return;
      
      if (!context.mounted) return;
      Navigator.pushNamed(
        context,
        AppRouter.result,
        arguments: croppedPath,
      );
    } catch (e) {
      if (!context.mounted) return;
      SnackbarUtils(
        text: 'Error processing image: $e',
        backgroundColor: Colors.red,
      ).showErrorSnackBar(context);
    }
  }
}

# Custom R8/ProGuard rules for release builds
# Suppress missing TensorFlow Lite GPU delegate classes per AGP suggestion.
# Your app does not use the GPU delegate, and the class is referenced optionally by the library.
-dontwarn org.tensorflow.lite.gpu.GpuDelegateFactory$Options
# (Optional) Broader suppression in case other GPU classes are referenced indirectly.
-dontwarn org.tensorflow.lite.gpu.**

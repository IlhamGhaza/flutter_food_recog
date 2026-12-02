# BiteLens

**BiteLens** (`com.igz.bitelens`) is a Flutter food recognition app powered by TensorFlow Lite, Google Gemini API, and TheMealDB API to identify dishes from photos and display ingredients, cooking steps, and nutritional details.

## Key Features

* **Camera & Gallery Input**: Capture food photos directly with the camera or pick from the device gallery.
* **Image Cropping**: Focus on a specific dish using `image_cropper` before recognition.
* **AI Food Recognition**: Identifies dishes using TensorFlow Lite (`tflite_flutter`) and the Google Gemini API.
* **Recipes & Ingredients**: Retrieves meal details, ingredients, and cooking instructions from TheMealDB API.
* **Nutritional Analysis**: Generates structured nutritional breakdown (calories, protein, fat, carbs, etc.) via Google Gemini API.
* **Native Branding**: Custom BiteLens adaptive launcher icons (`flutter_launcher_icons`) and native splash screen (`flutter_native_splash`, including Android 12+ and dark mode).

## Tech Stack

* **Framework**: Flutter 3.50+ / Dart `^3.14.0`
* **Android Build**: Gradle `9.5.0`, AGP `9.3.1`, Kotlin `2.4.20`, `compileSdk 37`, Java/Kotlin JVM 17
* **AI / ML**: `tflite_flutter`, `google_generative_ai`
* **External APIs**: TheMealDB API, `http`
* **State Management**: `provider`
* **Media & Image**: `camera`, `image_picker`, `image_cropper`, `image`
* **Environment & Tooling**: `envied`, `envied_generator`, `build_runner`, `permission_handler`, `device_info_plus`
* **Assets & Branding**: `flutter_launcher_icons`, `flutter_native_splash`

## How It Works

1. **Image Input** (`HomePage`): Take a photo via `CameraPage` or select an image from the gallery.
2. **Crop** (`CameraProvider`): Crop the image using `image_cropper`.
3. **Recognition** (`FoodRecognitionProvider`): Analyze the cropped image with TFLite / Google Gemini API to identify the dish.
4. **Details & Nutrition**: Fetch recipe details from **TheMealDB API** and nutrition info from **Google Gemini API**.
5. **Results** (`ResultPage`): Present the photo, dish name, ingredients, instructions, and nutrition summary.

## Prerequisites

* Flutter `3.50.0` or higher (Dart `^3.14.0`)
* JDK 17+
* Android SDK `compileSdk 37`
* A **Google Gemini API Key** (and optional Spoonacular API key)

## Setup & Installation

1. **Clone the repository**
   ```bash
   git clone https://github.com/yourusername/flutter_food_recog.git
   cd flutter_food_recog
   ```

2. **Configure `.env`**
   Copy `.env copy` to `.env` in the project root and fill in your keys:
   ```env
   GEMINI_API_KEY=your_gemini_api_key
   SPOONACULAR_API_KEY=your_spoonacular_api_key
   ```

3. **Install dependencies**
   ```bash
   flutter pub get
   ```

4. **Generate environment code**
   ```bash
   dart run build_runner build
   ```

5. **Run the app**
   ```bash
   flutter run
   ```

## Regenerating Icons & Splash Screen

If you update `assets/logo/bitelens_icon.png`, regenerate platform assets with:

```bash
dart run flutter_launcher_icons
dart run flutter_native_splash:create
```

## Android Release Build & Signing

Release builds use `android/key.properties` (excluded from git via `.gitignore`). Create `android/key.properties` pointing to your keystore in `android/app/`:

```properties
storePassword=<your_store_password>
keyPassword=<your_key_password>
keyAlias=upload
storeFile=upload-keystore.jks
```

Build the signed release APK or App Bundle:

```bash
flutter build apk --release
# or for Google Play:
flutter build appbundle --release
```

## Testing & Analysis

```bash
flutter analyze
flutter test
```

## Project Structure

```text
assets/
├── labels.txt
└── logo/
    └── bitelens_icon.png
lib/
├── core/
│   ├── providers/
│   │   ├── camera_provider.dart           # Camera, gallery & cropping
│   │   └── food_recognition_provider.dart # TFLite, Gemini & TheMealDB calls
│   ├── routes/
│   │   └── app_router.dart                # Navigation routes
│   ├── theme/
│   │   └── app_theme.dart                 # Light & dark Material 3 themes
│   ├── utils/
│   │   ├── env.dart                       # Envied environment bindings
│   │   ├── permission.dart                # Runtime permissions
│   │   ├── responsif_helper.dart          # Responsive layout helpers
│   │   └── snackbar_utils.dart            # Snackbar feedback helpers
│   └── variables.dart
├── features/
│   ├── camera/presentation/pages/camera_page.dart
│   ├── home/presentation/pages/home_page.dart
│   └── result/presentation/pages/result_page.dart
└── main.dart
```

## License

This project is licensed under the MIT License - see the `LICENSE` file for details.

import 'package:envied/envied.dart';

part 'env.g.dart';

@Envied(path: '.env')
final class Env {
  @EnviedField(varName: 'GEMINI_API_KEY')
  static const String geminiApiKey = _Env.geminiApiKey;

  @EnviedField(varName: 'SPOONACULAR_API_KEY')
  static const String spoonacularApiKey = _Env.spoonacularApiKey;

  // @EnviedField(varName: 'NINJA_API_KEY')
  // static const String ninjaApiKey = _Env.ninjaApiKey;
}

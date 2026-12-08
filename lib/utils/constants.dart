import 'package:flutter/material.dart';

/// DISCLAIMER: AI-Generated Assets
/// ================================
/// The background images and visual assets referenced in this file were generated
/// using ComfyUI with the model: novaAnimeXL_ilV160.safetensors
/// These images are AI-generated and retain no copyrighted material from third parties.
/// Model source: https://huggingface.co/
/// Created with: ComfyUI (https://github.com/comfyanonymous/ComfyUI)

/// Cleans and formats a raw model ID into a user-friendly display name.
///
/// This removes vendor prefixes, handles special suffixes like ':free',
/// and converts snake_case or kebab-case to Title Case.
String cleanModelName(String rawId) {
  if (rawId.contains("local")) return "Local / Home AI";

  String name = rawId;

  if (name.contains('/')) {
    name = name.split('/').last;
  }

  name = name.replaceAll(':free', ' (Free)');

  name = name.replaceAll('-', ' ').replaceAll('_', ' ').replaceAll('.', ' .');

  List<String> words = name.split(' ');
  for (int i = 0; i < words.length; i++) {
    if (words[i].isNotEmpty) {
      words[i] = words[i][0].toUpperCase() + words[i].substring(1);
    }
  }
  name = words.join(' ');
  name = name.replaceAll(' .', '.');

  return name;
}

/// Default color palette for the application.
class AppColors {
  static const Color defaultAppTheme = Colors.white;
  static const Color defaultUserBubble = Color.fromARGB(204, 0, 70, 70);
  static const Color defaultUserText = Colors.white;
  static const Color defaultAiBubble = Color.fromARGB(204, 44, 44, 44);
  static const Color defaultAiText = Colors.white;
}

/// Default configuration for visual effects.
class AppDefaults {
  static const double backgroundOpacity = 0.7;

  /// Effect amounts are percentages of the fixed particle pools in
  /// `effects_overlay.dart`, so a slider reads as a count rather than a seed.
  static const int motesDensity = 50;
  static const int rainIntensity = 50;
  static const int firefliesCount = 35;
  static const double crtIntensity = 0.35;
  static const double crtScanlines = 0.5;

  /// Legacy raw particle counts, used only to migrate stored values to the
  /// percentage scale introduced in 0.7.28.1.
  static const int legacyMaxMotes = 150;
  static const int legacyMaxRain = 200;
  static const int legacyMaxFireflies = 100;
}

/// Default parameters for AI chat interactions.
class ChatDefaults {
  static const double temperature = 1.0;
  static const double topP = 0.95;
  static const int topK = 40;

  /// Neutral repetition penalty. At this value the field is omitted from the
  /// request, so each provider's own default applies.
  static const double repetitionPenalty = 1.0;
  static const int maxOutputTokens = 8192;
  static const int historyLimit = 500;
  static const int sessionTitleMaxLength = 25;
  static const String localIp = 'http://192.168.1.15:1234/v1';
  static const Duration autoSaveDebounce = Duration(milliseconds: 600);

  /// The service tier value that means "send no `service_tier` field and let
  /// the provider use its standard capacity".
  static const String serviceTier = 'default';
}

/// Default prompts and parameters for the conversation-summarize feature.
///
/// [defaultCompressPrompt] is the OOC compress instruction: given a full
/// conversation transcript it asks the model to produce a third-person
/// narrative summary of events, decisions, and current state.
/// [defaultVoiceSamplesPrompt] asks the model to extract characteristic
/// speech samples for each character that appears.
/// Both prompts are editable in the Summarize drawer; edits persist via the
/// SharedPreferences keys [prefCompressPrompt] / [prefVoiceSamplesPrompt].
class SummarizeDefaults {
  static const String defaultCompressPrompt =
      'You are an out-of-character summarizer. Read the following roleplay conversation transcript and produce a concise, third-person narrative summary of events. Capture: key plot developments, decisions made, relationships and emotional states, the current situation, and any unresolved threads. Do NOT include raw dialogue quotes. Keep it dense and information-rich, aim for 200-400 words. Output ONLY the summary, no preamble.\n\nCONVERSATION TRANSCRIPT:\n';

  static const String defaultVoiceSamplesPrompt =
      'You are an out-of-character character analyst. From the following roleplay conversation transcript, identify each distinct character (including the user persona) and produce 3-5 characteristic short voice samples per character: sentence-length snippets that demonstrate how that character speaks (vocabulary, tone, quirks). Format as Markdown headings per character, with a bulleted list of samples below each heading. Do NOT invent new content; only extract speech patterns already present in the transcript. Output ONLY the voice samples, no preamble.\n\nCONVERSATION TRANSCRIPT:\n';

  static const int minBlocks = 0;
  static const int maxBlocks = 40;
  static const int defaultBlocks = 6;

  /// The heading rendered above a chronicle block in the chat.
  static const String chronicleHeading = 'Chronicle';

  /// The heading for a plain rule-driven compact block.
  static const String compactHeading = 'Compacted Context';

  /// Compaction modes offered by the Summarize drawer's mode selector.
  static const String modeSimple = 'simple';
  static const String modeChronicle = 'chronicle';

  /// Backward compatibility aliases for the 0.7.x pairs API.
  static const int minPairs = 0;
  static const int maxPairs = 40;
  static const int defaultPairs = 6;

  static const String prefCompressPrompt = 'airp_summarize_compress_prompt';
  static const String prefVoiceSamplesPrompt = 'airp_summarize_voice_prompt';
  static const String prefBlockCount = 'airp_summarize_block_count';
  static const String prefPairCount = 'airp_summarize_pair_count';
  static const String prefCompactMode = 'airp_summarize_compact_mode';

  /// The rule list for the original compact system, JSON-encoded.
  ///
  /// Absent on first run after the upgrade, which is the signal to migrate
  /// [prefCompressPrompt] and [prefVoiceSamplesPrompt] into rules 1 and 2 so a
  /// user's edited prompts are not silently replaced by the defaults.
  static const String prefCompactRules = 'airp_summarize_compact_rules';

  /// Whether the compact run shows its shared document in an editable box.
  static const String prefShowLiveDocument = 'airp_summarize_live_document';

  /// Whether a completed compaction waits for Accept/Reject in the diff dialog
  /// before mutating or branching the conversation.
  static const String prefReviewBeforeApply =
      'airp_summarize_review_before_apply';

  static const String ruleNameSummary = 'Story So Far';
  static const String ruleNameVoices = 'Cast and Voices';

  /// Merges the summaries of several conversations into one chronicle.
  static const String defaultMergePrompt =
      'You are an out-of-character chronicler. Below are summaries of several '
      'roleplay conversations from the same ongoing story, in order. Merge them '
      'into ONE continuous chronicle that reads as a single standing reference '
      'document, not a list of separate summaries. Reconcile contradictions in '
      'favour of the later source, fold duplicate characters and threads '
      'together, and keep the chronology straight. Use these Markdown headings: '
      '"Story So Far", "Cast", "Relationships", "World and Setting", "Open '
      'Threads". Record only what the sources establish; invent nothing. Output '
      'ONLY the merged chronicle, no preamble.';

  static const String prefMergePrompt = 'airp_summarize_merge_prompt';
}

/// Default durations and values for UI animations.
class AnimationDefaults {
  static const Duration drawerDuration = Duration(milliseconds: 300);
  static const Duration zoomResetDuration = Duration(milliseconds: 300);
  static const Duration zoomButtonDuration = Duration(milliseconds: 400);
  static const double drawerDragDivisor = 360.0;
  static const double endDrawerDragDivisor = 370.0;
  static const double drawerVelocityThreshold = 365.0;
}

/// API endpoints and configuration keys.
class ApiConstants {
  static const String geminiBaseUrl =
      "https://generativelanguage.googleapis.com/v1beta/models";
  static const String openRouterBaseUrl = "https://openrouter.ai/api/v1/models";
  static const String nanoGptBaseUrl =
      "https://nano-gpt.com/api/v1/models?detailed=true";
  static const String nvidiaBaseUrl =
      "https://integrate.api.nvidia.com/v1/models";
  static const String deepseekBaseUrl = "https://api.deepseek.com/models";

  /// Root of a default local Ollama install. The user-visible endpoint field
  /// stores the server root (no `/v1`); [OllamaStrategy] appends the
  /// OpenAI-compatible suffix, so both forms are accepted on input.
  static const String ollamaDefaultEndpoint = "http://localhost:11434";

  static const String prefListGemini = 'airp_list_gemini';
  static const String prefListOpenRouter = 'airp_list_openrouter';
  static const String prefListNanoGpt = 'airp_list_nanogpt';
  static const String prefListNvidia = 'airp_list_nvidia';
  static const String prefListOpenAiCompatible = 'airp_list_openai_compatible';
  static const String prefListDeepseek = 'airp_list_deepseek';
  static const String prefListOllama = 'airp_list_ollama';
  static const String prefListLocal = 'airp_list_local';

  static const String prefKeyGemini = 'airp_key_gemini';
  static const String prefKeyOpenRouter = 'airp_key_openrouter';
  static const String prefKeyNanoGpt = 'airp_key_nanogpt';
  static const String prefKeyNvidia = 'airp_key_nvidia';
  static const String prefKeyOpenAiCompatible = 'airp_key_openai_compatible';
  static const String prefKeyDeepseek = 'airp_key_deepseek';
  static const String prefKeyOllama = 'airp_key_ollama';

  static const String secureKeyGemini = 'secure_airp_key_gemini';
  static const String secureKeyOpenRouter = 'secure_airp_key_openrouter';
  static const String secureKeyNanoGpt = 'secure_airp_key_nanogpt';
  static const String secureKeyNvidia = 'secure_airp_key_nvidia';
  static const String secureKeyOpenAiCompatible =
      'secure_airp_key_openai_compatible';
  static const String secureKeyDeepseek = 'secure_airp_key_deepseek';
  static const String secureKeyOllama = 'secure_airp_key_ollama';

  static const String prefModelGemini = 'airp_model_gemini';
  static const String prefModelOpenRouter = 'airp_model_openrouter';
  static const String prefModelNanoGpt = 'airp_model_nanogpt';
  static const String prefModelNvidia = 'airp_model_nvidia';
  static const String prefModelOpenAiCompatible =
      'airp_model_openai_compatible';
  static const String prefModelDeepseek = 'airp_model_deepseek';
  static const String prefModelOllama = 'airp_model_ollama';

  static const String prefLocalIp = 'airp_local_ip';
  static const String prefLocalModelName = 'airp_local_model_name';
  static const String prefOpenAiCompatibleEndpoint =
      'airp_openai_compatible_endpoint';
  static const String prefOllamaEndpoint = 'airp_ollama_endpoint';
  static const String prefEnableGrounding = 'airp_enable_grounding';
  static const String prefDisableSafety = 'airp_disable_safety';

  // Web Search (BYOK)
  static const String prefKeySearchProvider = 'airp_search_provider';
  static const String prefKeyBraveApiKey = 'airp_key_brave_search';
  static const String secureKeyBraveApiKey = 'secure_airp_key_brave_search';
  static const String prefKeyTavilyApiKey = 'airp_key_tavily_search';
  static const String secureKeyTavilyApiKey = 'secure_airp_key_tavily_search';
  static const String prefKeySerperApiKey = 'airp_key_serper_search';
  static const String secureKeySerperApiKey = 'secure_airp_key_serper_search';
  static const String prefKeySearXNGUrl = 'airp_searxng_url';
  static const String prefSearchResultCount = 'airp_search_result_count';
  static const String prefMaxSearchRounds = 'airp_max_search_rounds';

  /// Default number of web_search tool round-trips allowed per user message.
  static const int defaultMaxSearchRounds = 2;
  static const int minSearchRounds = 1;
  static const int maxSearchRounds = 5;

  // Config Packs (named settings bundles; exclude conversations + API keys)
  static const String prefKeyConfigPacks = 'airp_config_packs';
}

/// The web search backend to use when the grounding toggle is active.
///
/// - [provider]  : Delegate to the AI provider's native grounding feature
///                 (e.g. Gemini Search, OpenRouter web plugin).
/// - [brave]     : Brave Search API (BYOK).
/// - [tavily]    : Tavily Search API — AI-optimised results (BYOK).
/// - [serper]    : Serper.dev — Google Search results via clean JSON (BYOK).
/// - [searxng]   : Self-hosted SearXNG instance.
/// - [duckduckgo]: DuckDuckGo HTML scraping — free but may be unreliable.
enum SearchProvider { provider, brave, tavily, serper, searxng, duckduckgo }

/// Path to the default background asset.
const String kDefaultBackground =
    'assets/Minimalist_MoonlightBeachAlt_Portrait.png';

/// List of available background image assets.
/// All images are AI-generated using ComfyUI with novaAnimeXL_ilV160.safetensors model.
const List<String> kAssetBackgrounds = [
  'assets/Horror_Mansion_Landscape.png',
  'assets/Horror_Mansion_Portrait.png',
  'assets/Liminal_DarkHallway_Landscape.png',
  'assets/Liminal_DarkHallway_Portrait.png',
  'assets/Minimalist_AnimeSky_Landscape.png',
  'assets/Minimalist_AnimeSky_Portrait.png',
  'assets/Minimalist_BlurredClassroom_Landscape.png',
  'assets/Minimalist_BlurredClassroom_Portrait.png',
  'assets/Minimalist_DarkStarfield_Landscape.png',
  'assets/Minimalist_DarkStarfield_Portrait.png',
  'assets/Minimalist_MoonlightBeachAlt_Landscape.png',
  'assets/Minimalist_MoonlightBeachAlt_Portrait.png',
  'assets/Minimalist_MoonlightBeach_Landscape.png',
  'assets/Minimalist_MoonlightBeach_Portrait.png',
  'assets/Minimalist_PastelFlower_Landscape.png',
  'assets/Minimalist_PastelFlower_Portrait.png',
  'assets/Minimalist_SunsetBeach_Landscape.png',
  'assets/Minimalist_SunsetBeach_Portrait.png',
  'assets/Modern_Bedroom_Landscape.png',
  'assets/Modern_Bedroom_Portrait.png',
  'assets/Modern_SchoolRooftop_Landscape.png',
  'assets/Modern_SchoolRooftop_Portrait.png',
  'assets/Sakura_Tree_Clouds_Landscape.png',
  'assets/Sakura_Tree_Clouds_Portrait.png',
  'assets/Sakura_Tree_Landscape.png',
  'assets/Sakura_Tree_Portrait.png',
];

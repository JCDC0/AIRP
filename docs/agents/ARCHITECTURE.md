# AIRP Code Bible & Agent Guide

Canonical technical reference ("code bible") for any LLM or coding agent working
in this repository. The root `CLAUDE.md`, `AGENTS.md`, and `GEMINI.md` are thin
pointers to this file, so tool-specific entry points stay auto-discoverable
while engineering truth lives in one place. Edit this file, not the pointers.
Keep `README.md` user-facing; put architecture, wire formats, invariants, and
agent pitfalls here.

AIRP is a highly customizable, privacy-focused AI chat client built with Flutter.
It is a unified interface for multiple AI providers (Gemini, OpenRouter, NVIDIA,
Ollama, and others) with a focus on roleplay features and modular architecture.

Current version: `0.8.4` (`pubspec.yaml` `0.8.4+31`).

**Quick map:** [Project overview](#project-overview) |
[Building and running](#building-and-running) |
[Development conventions](#development-conventions) |
[Providers](#providers) |
[Reasoning / thinking handling](#reasoning--thinking-handling) |
[Generation parameters](#generation-parameters) |
[Service tiers](#service-tiers) |
[Stream Replies](#stream-replies) |
[Compaction and the chronicle](#compaction-and-the-chronicle) |
[Character cards, backups, config packs, and updates](#character-cards-backups-config-packs-and-updates) |
[Fonts](#fonts) |
[Markdown colours](#markdown-colours) |
[Token accounting](#token-accounting) |
[Lore recognition](#lore-recognition-formerly-the-lorebook) |
[Key files](#key-files) |
[Open work](#open-work)

## Project overview

*   **Stack:** Flutter (Dart), `Provider` for state management, custom
    REST/streaming for every provider including Gemini. There is deliberately no
    vendor SDK: `google_generative_ai` was dropped in `0.7.30.2` after its last
    real caller disappeared. An SDK concatenates Gemini's `thought` parts into
    the answer text, which is exactly the boundary reasoning display needs.
*   **Orchestration:** `ChatProvider` is the central state hub
    (`lib/providers/chat_provider.dart`, ~3,200 lines).
*   **Services:**
    *   `PromptPipelineService`: stateless prompt assembly (pure functions).
    *   `ChatApiService`: low-level API communication (Gemini raw REST and
        OpenAI-compatible).
    *   `StrategyResolver`: strategy-pattern registry for multi-provider support.
    *   `SessionService`: conversation persistence and background streaming state.
    *   `StreamingCoordinatorService`: owns active stream subscriptions across sessions.
    *   `ModelRegistryService`: provider-specific model discovery and metadata.
    *   `ApiKeyService`: secure storage for API credentials with legacy migration.
    *   `CompactionService`: rule-driven shared compaction document, section adoption,
        `edit_document` tool schemas (`patch`/`replace`/`append`/`remove`), and
        Simple vs Chronicle prompt assembly.
    *   `ConfigPackService`: named settings bundles, SillyTavern preset import.
    *   `CharacterCardService`: SillyTavern V2/V3 PNG (`tEXt`/`iTXt`) and JSON import/export.
    *   `LorebookService`: current-input lore recognition. See "Lore recognition" below.
    *   `LibraryService`: `.airp` backup export/import whitelist and merging.
    *   `WebSearchService`: BYOK web search across 6 backends.
    *   `UpdateService`: GitHub Releases version check (against `appVersion`), APK download with HTTP validation, native installer + unknown-sources check.
    *   `BackgroundExecutionService`: Android `dataSync` foreground service (`AirpGenerationService.kt`) keeping active streams and compactions alive when switching apps.
    *   `StorageInfoService`: measures installed app size (Android `com.airp/storage` channel) and UTF-8 conversation storage sizes for `SettingsHeader`.
*   **Persistence:** `shared_preferences` for settings AND sessions. Sessions are a
    single JSON string under the `airp_sessions` key, not separate files.
    `flutter_secure_storage` for API keys.

## Building and running

*   **Install dependencies:** `flutter pub get`
*   **Run:** `flutter run` (Android, iOS, Web, Windows, macOS, Linux)
*   **Test:** `flutter test` (514 tests, all passing)
*   **Analyze:** `flutter analyze` (clean)
*   **Release APK:** `flutter build apk --release`

Always run `flutter analyze` and `flutter test` before committing. Both are
currently clean and must stay that way.

**Build with the Flutter 3.35 line.** `pubspec.lock` records
`flutter: ">=3.35.6"` and `dart: ">=3.9.0 <4.0.0"`; the SDK here is pinned to
tag `3.35.7` (Dart 3.9.2), so `flutter --version` reports channel
`[user-branch]` and `flutter upgrade` will not work. Switch versions with
`git checkout <tag>` inside the SDK checkout. A much newer Flutter breaks three
things that are not code defects, all seen on `3.47.4`:

*   `FragmentProgram.fromAsset` rejects the framework's own
    `shaders/ink_sparkle.frag` with "Runtime stages buffer failed
    verification", so every widget test that taps a Material ink-splash widget
    fails. Five did, four of them in files unrelated to whatever you changed.
*   The Flutter Gradle plugin enforces a Gradle floor of `8.14.0` against this
    project's `8.11.1` wrapper, so the APK builds only with
    `--android-skip-build-dependency-validation`.
*   `flutter config --jdk-dir` does not survive an SDK reinstall. Flutter then
    searches Android Studio's bundled JBR first, which is Java 25, and Gradle
    `8.11.1` cannot run on it. Re-point it at JDK 17.

## Development conventions

### Architecture and logic

*   **Service isolation:** keep business logic inside services. Services should be
    stateless or managed by a provider.
*   **Prompt construction:** all prompt assembly MUST reside in or be coordinated
    by `PromptPipelineService`.
*   **Provider strategies:** to add an AI provider, implement a new
    `AiProviderStrategy` and register it in `StrategyResolver`.
*   **Streaming:** responses are Dart `Stream<String>`. Use
    `StreamingCoordinatorService` to manage active streams across sessions.

### Coding standards

*   **Linting:** `package:flutter_lints/flutter.yaml`. Verify with `flutter analyze`.
*   **State:** use `context.read<ChatProvider>()` or `Consumer<ChatProvider>`.
*   **Async:** prefer `async`/`await`. Use `Stream` for real-time output.
*   **Safety:** never log or print API keys. Use `ApiKeyService` for all credentials.
*   **Comments:** no single-line explanatory comments unless asked. Doc comments
    (`///`) on public APIs are welcome.
*   **Formatting:** no em dashes in code, comments, or docs.

### Commits

*   Version-prefixed format: `0.7.X: Description`.
*   **Versioning:** `pubspec.yaml` `version:` must be three-component semver `X.Y.Z`
    plus an optional build number (`0.7.19+1`). Four-component like `0.7.19.2` is
    INVALID in pubspec. The human-readable patch label is used ONLY in
    `lib/utils/version.dart` (`appVersion`, a free string in the settings header)
    and in commit messages. When bumping, update BOTH files.

### Testing

*   New features and bug fixes should include tests in `test/`.
*   Service unit tests are well covered. `ChatProvider` is thinly tested against
    ~2,600 lines and is the main coverage gap.
*   **Unit tests cannot detect an unwired service.** The lorebook engine carried
    ~1,400 lines of passing tests for a path with no production caller for nine
    versions. A send-path integration test is the recommended guard.
*   **A resync guard keyed on focus drops external writes.** A panel that
    skips its sync while a field has focus also skips a config pack import or a
    character card load arriving mid-edit, stranding a draft that the next
    keystroke writes back over what just loaded. Compare against the value the
    panel last saw instead: the user's own echo matches it, an external write
    does not. Guarded by `test/regression_0_7_30_5_test.dart`.
*   **One field standing in for many values must repaint when the value it
    stands for changes.** The API key box serves all eight providers. A focus
    guard added to stop a caret jump also froze it across a provider switch, so
    it displayed the previous provider's key while the new provider's slot was
    empty, and the send went out as `Authorization: Bearer ` with nothing after
    it. A provider switch overrides the guard and drops focus. Guarded by
    `test/api_key_panel_provider_switch_test.dart`.
*   **Text fields are a recurring defect site.** Never trim inside `onChanged`
    and never assign `controller.text` while the field has focus. Both feed a
    changed string back through the provider into the panel's resync, and
    assigning that property collapses the selection to the end of the value, so
    the caret jumps mid-edit. Trim on read instead. Never construct a
    `TextEditingController` in `build()`. Persist through
    `ChatProvider.saveSettingsDebounced`, not `saveSettings`, which issues
    around twenty awaited writes plus an autosave. Anything debounced must also
    be drained by `ChatProvider.flushPendingSave`, which the app lifecycle
    observer in `main.dart` calls on pause, or the last edit dies with the
    process. Guarded by
    `test/system_prompt_panel_caret_test.dart`. A handler that writes one
    field of a list item must rebuild from the STORED item, never from the one
    its card captured at build time. `onChanged` runs without a `setState`, so
    that capture is whatever the item looked like at the last build: in the
    Summarize drawer, typing a rule's prompt restored its name and typing its
    name restored its prompt, and only when nothing else had forced a rebuild
    in between, which is why it survived a review and reached a device.
    Guarded by `test/summarize_drawer_test.dart`.
*   **`pumpAndSettle` hangs on a settings drawer scrolled to the model
    list.** A provider switch starts a model fetch that never completes under
    the test clock, so the selector's spinner animates forever and
    `pumpAndSettle` runs to its ten-minute fake timeout. Pump a fixed number of
    frames instead, as `test/service_tier_test.dart` does. `ScrollingText`
    (`lib/widgets/scrolling_text.dart`) is the same hazard by design: a title
    too long for its box scrolls forever. It renders a plain `Text` whenever
    the string fits or the constraints are unbounded, so only an actually
    overflowing title animates. The overflowing case must be LAID OUT at the
    string's full width, not merely painted at an offset: `ClipRect` passes
    the incoming constraints through, so a `SizedBox` was clamped back to
    `maxWidth` and the `Text` inside it was built already truncated. Sliding
    that box moved the same visible words back and forth while the rest of the
    title was never in the tree at all. A `Positioned` inside a `Stack` is laid
    out at the width it is given. That width must be measured with exactly
    what `Text` draws: the style merged into `DefaultTextStyle` (the app font
    arrives through the theme) and `MediaQuery.textScalerOf`. Measuring the
    bare style made the box less than half the real width at 2x text, so the
    slide still stopped short of the end. A Google font loads after first use,
    so the widget also re-measures on `PaintingBinding.systemFonts`. Guarded by `test/scrolling_text_test.dart`.

## Providers

Eight providers ship: `gemini`, `openRouter`, `nanoGpt`, `nvidia`, `deepseek`,
`ollama`, `openAiCompatible`, `local`. `0.7.30` retired ArliAI, Blackbox AI,
Groq, HuggingFace, Minimax, Mistral, OpenAI, Qwen, Vertex AI, Xiaomi MiMo and
Z.ai; `0.7.30.1` retired xAI. Do not reintroduce one without a user asking.

A retired provider name in a stored session or config pack is not an error.
`ChatProvider._providerFromName` maps an unknown name to Gemini, and
`GlobalSettingsService._decodeProviders` skips unknown starred providers, so old
data degrades instead of throwing. Keep that property.

### Adding or changing a provider

Provider state in `ChatProvider` is still duplicated. When touching providers,
check ALL of these or state will silently fail to persist:

1.  `AiProvider` enum in `lib/models/chat_models.dart`
2.  Private field + public getter in `ChatProvider`
3.  `_getProviderModel()` / `_setProviderModel()` switches
4.  `_loadSettings()` prefs read and `saveSettings()` prefs write
5.  `exportSettingsMap()` / `importSettingsMap()`
6.  `_customEndpointFor()`, if the provider talks to a user-owned endpoint
7.  `ApiKeyService._getSecureKeyForAiProvider()` and `_getPrefsKeyForAiProvider()`
8.  `StrategyResolver._strategies` map
9.  `AiProviderInfo.displayName` / `needsApiKey` in `lib/models/chat_models.dart`,
    and `ChatAppBar._buildModelSelector()`
10. `ApiSettingsPanel._getApiKey()` (and the endpoint switches, if applicable)
11. Constants in `lib/utils/constants.dart` (`prefList*`, `prefKey*`, `secureKey*`,
    `prefModel*`, base URL)

This duplication has caused real bugs. See `docs/audits/AUDIT-0.8.md`. Collapsing it
into a map-driven `ProviderState` is still the recommended refactor.

### Endpoints and model discovery

Providers that talk to a server the user owns (`local`, `openAiCompatible`,
`ollama`) resolve their base through `ChatProvider._customEndpointFor`, which
feeds both `AiProviderStrategy.getStreamUrl` and `getModelsUrl`. There is
exactly one copy of that chain; the three inlined copies it replaced were the
reason Ollama streamed against `localhost:11434` no matter what the user typed.
Both endpoint values persist (`airp_ollama_endpoint`,
`airp_openai_compatible_endpoint`), export, and travel in config packs; add new
keys to `LibraryService.importLibrary`'s whitelist as well or an import drops
them.

`OllamaStrategy` accepts a bare root, a `/v1` root, or a full completions URL
and normalizes all three. It lists models over the native `/api/tags`, not
`/v1/models`, because only the former reports family, parameter size and
quantization.

`NvidiaStrategy` filters catalogue entries that have no `/chat/completions`
route (embedding, reranking, `nvclip`, retriever-parse). Selecting one produced
a 404 that looked like an authentication failure.

`local` resolves to `OpenAiCompatibleStrategy`, so it lists models over
`/v1/models` like any other OpenAI-compatible server; llama.cpp and LM Studio
both serve that. A blank Target Model ID means Auto and is resolved by
`ChatProvider.effectiveLocalModel` to the first discovered model, falling back
to `local-model`. Never send the blank string itself: some servers answer a
missing `model` field with a 400.

Read `ChatProvider.activeModelId`, not `_selectedModel`, wherever a model name
is sent, displayed or persisted. `_selectedModel` holds Local's Target Model ID
verbatim, so it is the empty string whenever the user means Auto, and a reply
labelled with nothing saves a session that records nothing.

`ChatProvider.missingCredentialError` runs before every send and reports a
missing key, or a missing endpoint for the providers that need one, into the
reply bubble. Nothing should let an empty credential reach the wire:
`ChatApiService.streamOpenAiCompatible` sets `Authorization: Bearer $cleanKey`
unconditionally, and a gateway answers a bare `Bearer ` with a flat 401 that
reads as a rejected key rather than an absent one. `AiProvider.needsApiKey` is
the single answer to which providers carry a credential; `AiProvider.displayName`
is the single source for the user-facing name. Both live in
`lib/models/chat_models.dart`.

Do not treat a successful model fetch as proof a key works. OpenRouter's
`/api/v1/models` is public and answers in full without any credential.

A 401 or 403 on an OpenAI-compatible path gets `ChatApiService.describeCredential`
appended, which reports the shape of the credential AIRP used and never its
value. A gateway's 401 says what it could not find, not what arrived, so a
rejected key and an absent one read identically without it. OpenRouter returns
`Missing Authentication header` whenever the token cannot be parsed out of the
header at all: a bare `Bearer`, an empty token, no scheme, or any separator
other than a single ASCII space. A real but invalid key returns `User not
found.` instead.

A model fetch that fails records `ModelRegistryService.lastError(provider)` and
the API panel renders it. Do not go back to swallowing the error in a
`debugPrint`: an empty list after entering a key is indistinguishable from the
key having been ignored. Entering a key or endpoint also schedules a debounced
fetch (`ChatProvider._scheduleModelAutoFetch`), so credentials produce a request
without hunting for the refresh button.

### No vendor SDK, and no `initializeModel`

`ChatProvider.initializeModel` built a `GenerativeModel` plus a `ChatSession`
from the full conversation, reading every attached image off disk to do it, and
ran on session load, provider switch, message edit, delete, regenerate and every
send. Nothing consumed the result: `GeminiStrategy.streamResponse` received the
session as `providerSession` and ignored it, streaming over raw REST from
`history` and `systemInstruction` instead. It also appended a prompt telling
Gemini to wrap its thoughts in `<think>` tags, which never reached a request
because the send path builds its own instruction from
`PromptPipelineService`. All of it was removed in `0.7.30.2` along with the
`google_generative_ai` dependency and the `providerSession` parameter.

If Gemini needs per-request state again, add it to the REST builders in
`ChatApiService`, not to a parallel SDK object.

## Reasoning / thinking handling

AIRP normalizes reasoning output by wrapping reasoning content in `<think>` tags,
parsed by `ReasoningUtils` in `lib/services/reasoning_utils.dart`. Provider-specific
request formats live in `AiProviderStrategy.applyReasoningEffort()`:

`ThinkingFormat` selects the request shape for OpenAI-compatible bodies.
`AiProviderStrategy.applyThinkingFormat` is the single implementation;
`ChatApiService` calls it rather than keeping copies of the switch.

*   `reasoningEffort` emits `reasoning_effort` and OMITS the field when the
    user disables reasoning. Correct only where an absent field means off.
*   `reasoningEffortAlways` emits it on every request including the literal
    `none`. Required where an absent field means default-on.
*   `thinkingObject` emits `thinking: {"type": "enabled"|"disabled"}` plus
    `reasoning_effort` when enabled.
*   `none` sends nothing.

Per provider, verified against vendor docs in `0.7.30.1`:

| Provider | Wire field(s) sent | Behavior / ladder |
|---|---|---|
| Gemini / Gemma | `generationConfig.thinkingConfig` (`thinkingLevel` on Gemini 3+, `thinkingBudget` on Gemini 2.x, plus `includeThoughts`) | Never sends `reasoning_effort`; omitted completely when reasoning is off. |
| OpenRouter | `reasoning_effort`, plus `reasoning: {effort}` for `Max` (`xhigh`) | Omitted when disabled. |
| NanoGPT | `reasoning_effort` (`none` through `xhigh`) | Sent always. |
| NVIDIA NIM | `reasoning_effort` (`low`, `medium`, `high` only) | Rejects `xhigh` with 400; Nemotron system-prompt toggle intentionally omitted. |
| DeepSeek | `thinking: {type: enabled\|disabled}` plus `reasoning_effort` (`low`, `high`, `max`) | Defaults on at `high`; no `medium` level. |
| Ollama | `reasoning_effort` (`none`, `low`, `medium`, `high`, `max`) | Sent always; maps onto native `think`; rejects `xhigh`. |
| OpenAI Compatible / Local | `reasoning_effort` | Omitted when disabled (endpoint cannot be introspected). |

Detailed notes:

*   **Gemini / Gemma** do NOT use `reasoning_effort`. Reasoning is requested via
    `generationConfig.thinkingConfig`, built by
    `ChatApiService.buildGeminiThinkingConfig`. Gemini 3+ takes a
    `thinkingLevel` enum (`minimal|low|medium|high`); Gemini 2.x takes a
    `thinkingBudget` in tokens (`0` disables, `-1` is dynamic, and 2.5 Pro
    cannot disable so it gets `-1`). Thought parts are only returned when
    `includeThoughts` is true. Anything that is not a `gemini-<n>` id gets
    `includeThoughts` alone. Nothing is sent at all unless the user has
    reasoning enabled, which preserves each model's own default.
*   **OpenRouter** emits `reasoning_effort`, plus `reasoning: {effort: ...}` for
    the `Max` (`xhigh`) level.
*   **NanoGPT** documents `reasoning_effort` as both the depth control and the
    reasoning-mode signal, `none` through `xhigh`; sent always.
*   **NVIDIA NIM** validates `reasoning_effort` against `low|medium|high` and
    returns 400 for anything else, so `xhigh` is never offered. Nemotron models
    additionally gate reasoning on a `detailed thinking on|off` system prompt,
    which AIRP does not inject because it would overwrite the user's own.
*   **DeepSeek** V4 defaults thinking ON at `high`. It takes
    `thinking: {type: ...}` and a `low|high|max` ladder with no `medium`, so its
    `reasoningEffortOptions` are overridden to match.
*   **Ollama** maps `reasoning_effort` onto its native `think` parameter and
    auto-enables thinking when the field is absent, so it is sent always. It
    accepts `none|low|medium|high|max` and rejects `xhigh`.
*   **OpenAI Compatible / Local** point at endpoints AIRP cannot introspect;
    they use the conservative omit-when-disabled form.

`GenerationSettingsPanel._effectiveReasoningEffort` steps a stored level down to
the nearest one the active provider accepts, so switching providers does not
silently read as Disabled.

**Do not** add a `ThinkingFormat` member without a provider that implements it,
and do not assume a new provider uses `reasoning_effort` without checking its
docs. Three of the eight do not.

Reasoning is persisted in session JSON for redisplay. The thinking tag is stripped
ONLY from the outbound LLM payload, never from displayed or stored text.

When BYOK web search is on, OpenAI-compatible providers go through
`ChatApiService.streamOpenAiCompatibleWithToolDetection`: the tool is attached to
a STREAMED request and the response is classified from its first deltas. Tool
call fragments mean search; content or reasoning means the model answered and the
live socket is handed to `StreamingCoordinatorService` unchanged. Do not put a
non-streaming round back in front of this: that is what made reasoning stop
streaming whenever web search was enabled. Gemini still uses non-streamed
detection (`performGeminiFunctionDetection`), which splits `thought: true` parts
out via `splitGeminiThoughtParts`.

## Generation parameters

The Generation Parameters and Web Search drawer sections carry a trailing
`Switch` on their `ExpansionTile`, as Main System Prompt and Character Card do.
Neither introduces state of its own:

*   Generation Parameters binds `SettingsProvider.enableGenerationSettings`, the
    same flag the panel's inner switch uses, so the two mirror each other. Off,
    temperature, Top P, Top K and the repetition penalty are all omitted from
    the request and the selected provider's own defaults apply. Max Output
    Tokens has its own flag and is NOT gated by it.
*   Web Search binds `enableGrounding`, the same flag as the web search button
    above the chat input, so the drawer and that button are one control. It is
    disabled, with `ChatProvider.webSearchUnsupportedReason` as the subtitle,
    wherever the provider cannot search. Both switches persist through
    `SettingsProvider.saveSettings` immediately rather than waiting on the save
    button, because the chat-input button does the same and a deferred write
    would let the two disagree.

Core Components opens collapsed. Three widget tests reach controls inside it
(`service_tier_test.dart`, `stream_replies_test.dart`,
`core_components_drawer_test.dart`) and tap the section open first.

**Repetition penalty.** `SettingsProvider.repetitionPenalty`
(`airp_repetition_penalty`, `generation.repetitionPenalty`, SillyTavern
`rep_pen`) is sent as a top-level `repetition_penalty`.
`ChatProvider.activeRepetitionPenalty` is the single decision and feeds all four
OpenAI-compatible builders: the plain stream, both web search detection paths,
and the summarize request. It returns null, meaning no field, when Generation
Parameters is off AND at the neutral `1.0`, so a server that does not know the
parameter is never handed a no-op field it might reject. Gemini has no such
field and drops the value; adding one must not map it onto Gemini's
`frequencyPenalty`, which is additive on a different scale. Guarded by
`test/repetition_penalty_test.dart`.

## Service tiers

A provider opts in by overriding `AiProviderStrategy.serviceTierOptions`. An
empty list (the default) hides the setting. Only OpenRouter lists tiers:
`default`, `flex`, `priority`, `ultrafast`, verified against OpenRouter's
service tiers guide in `0.8.2`. The value is a top-level `service_tier`
field on Chat Completions.

*   `AiProviderStrategy.resolveServiceTier` is the single decision. It returns
    null, meaning no field, when the setting is off, the stored tier is
    `default`, or the stored value is not one the provider lists. `default` is
    never sent because an absent field already means it.
*   `ChatProvider.activeServiceTier` feeds that result to all three
    OpenAI-compatible builders: the plain stream, the streamed web search
    detection, and the one-shot summarize request. A new send path must pass
    it too, or one request type ignores the user's tier.
*   `SettingsProvider.serviceTier` keeps the stored choice while the switch
    is off. `effectiveServiceTier` is what the panel shows, so the greyed-out
    dropdown reads Default whenever the switch is off.
*   `ServiceTierOption.notRecommended` (Priority, Ultrafast) gates selection
    behind a confirmation dialog. Turning the switch on with such a tier
    stored asks again, so a higher rate never resumes silently. A config pack
    import applies a stored tier without asking, because applying the pack is
    already confirmed.
*   Flex does not fall back: OpenRouter returns a capacity error when no flex
    endpoint is free. Ultrafast needs `max_tokens` to pass OpenRouter's
    balance check, which is why its warning points at Max Output Tokens.

## Stream Replies

`SettingsProvider.enableStreaming` (default on, `airp_enable_streaming`,
`toggles.enableStreaming`) applies to every provider. Off, the request asks for
one complete reply and the rest of the pipeline is unchanged: the response is
still returned as a `Stream<String>`, so `StreamingCoordinatorService`, think
tags, usage markers and error text behave the same.

*   OpenAI-compatible: `"stream": false`, and `stream_options` is dropped,
    because servers reject it on a non-streamed request. The full JSON body
    goes through the same parser as one event
    (`ChatApiService.asSingleSseLine`); the parser reads `message` where a
    chunk has `delta`.
*   Gemini: `generateContent` (`buildGeminiGenerateUrl`) in place of
    `streamGenerateContent?alt=sse`. Its body has the same shape as one SSE
    event.
*   Web search detection uses `requestOpenAiCompatibleWithToolDetection`
    instead of the streamed variant, and a text answer goes through the
    existing direct-answer branch.
*   A non-streamed 200 with nothing to show yields
    `emptyNonStreamedNotice` rather than a blank bubble.
*   Stop cannot abort a non-streamed request mid-flight. Cancelling discards
    the reply when it arrives; the provider still bills it.

## Compaction and the chronicle

The Summarize drawer no longer runs two hardcoded prompts producing two chat
messages. `ChatProvider.compactWithRules` runs an ordered list of
`CompactRule`s against ONE shared `CompactDocument`, and carries the result as
a single block. `compressAndBranch` and `compactToChronicle` were deleted;
there is one entry point.

*   Each rule is one request carrying the `edit_document` tool
    (`CompactionService.buildToolSpec` / `buildGeminiFunctionDeclarations`,
    split per provider exactly as the web search tool is) plus the document as
    it stands, so a later rule can revise an earlier rule's section instead of
    appending another disconnected answer.
*   **`buildRulePrompt` puts the transcript FIRST, then the document, then the
    rule's instruction.** That order is the only reason a run can hit a
    provider's automatic prompt cache. The transcript is identical for every
    rule and dwarfs everything else; automatic caching matches from the start
    of the message, so leading with the per-rule instruction moves the first
    difference to within a few characters of the start and every rule is billed
    for another full copy of the transcript. AIRP sends no `cache_control`
    markers, so prefix order is the whole mechanism. Guarded by
    `test/compaction_service_test.dart`.
*   **Chronicle runs adopt matching headings in-place and lock existing sections
    to incremental updates.** `CompactionService.adoptMatchingSections` renames
    seeded sections from merged or older chronicles (such as `Story So Far` ->
    `Key Events`, `Cast` -> `Characters`, `Relationships` -> `Relationships and
    Dynamics`, `World and Setting` -> `Established Lore`, `Open Threads` ->
    `Unresolved Threads`) in-place before any rule runs, preserving 100% of
    prior history verbatim instead of flagging them as leftovers to rewrite and
    delete. `CompactionService.systemInstructionFor(asChronicle:)` splits Simple
    Compact from Compact to Chronicle; Chronicle mode uses
    `chronicleSystemInstruction` and `reviseNotice` (Simple mode gets
    `simpleContextNotice`). Whenever a Chronicle rule's section already exists,
    `buildToolSpec(incrementalOnly: true)` and
    `buildGeminiFunctionDeclarations(incrementalOnly: true)` restrict `mode` to
    `patch` (`edits: [{find, replace}]` with exact, trimmed-line, and
    collapsed-whitespace fallbacks plus optional appended `content`) and
    `append`, `applyToolArguments(disallowReplace: true)` refuses destructive
    replacements that shrink an existing section, and prose fallbacks append
    instead of overwriting. `buildRulePrompt` strips legacy trailing
    `CONVERSATION TRANSCRIPT:` headers from rule prompts. Guarded by
    `test/compaction_service_test.dart` and `test/compaction_run_test.dart`.
*   A rule that answers in prose rather than calling the tool is filed under
    its own name, not dropped. Do not make a tool call mandatory: three of the
    eight providers point at endpoints AIRP cannot introspect.
*   `CompactDocument` matches headings case-insensitively and round-trips
    through markdown, which is what lets a chronicle run parse the existing
    block back in and edit it further.
*   **A section is only a `#` or `##` heading.** `parse` used to split on any
    level, so a Cast and Voices section with a `### Name` per character came
    back as one section per character. The rule's replace then overwrote only
    the stub, the old character blocks rode along beside the new ones, and the
    chronicle grew as if appended to. `applyEdit` also demotes `#`/`##` lines
    inside content to `###` and drops a leading line repeating the section's
    own heading, so a model's formatting cannot break the round trip.
*   **A heading that matches no section goes to the rule's own section.**
    `applyToolArguments(ownHeading:)` takes the rule's name
    (`fallbackHeadingFor`). A model writing "Relationships & Dynamics"
    against an existing "Relationships and Dynamics" added a second section
    holding only the new material, which is appending under another name. An
    exact match still edits that section, so a rule can revise another rule's
    work. Rule names are therefore the section headings. Guarded by
    `test/compaction_service_test.dart` and `test/compaction_run_test.dart`.
    A `remove` is never redirected, or removing a heading that does not exist
    would delete the rule's own section.
*   **Sections no rule owns are folded in, then retired.** A chronicle made
    by a merge carries the merge's own headings ("Story So Far", "Cast"), and
    so does one made under rules since renamed. No rule ever replaced those,
    so every rule wrote its own section beside them and the chronicle told the
    story twice. `CompactionService.leftoverSections` lists the seeded
    sections that no rule in the list owns (disabled rules count, so
    switching one off for a run keeps its section). Every rule's prompt gets
    `leftoverNotice`, telling it to fold what belongs to it into its own
    section; a write aimed at a leftover goes to the rule's own section
    (`applyToolArguments(retiring:)`); and the leftovers are removed after
    the last rule. The source conversation keeps the old chronicle, and the
    diff popup shows what was folded and what was dropped.
*   **A run freezes the screen and can be stopped.** `ChatProvider.isCompacting`
    (a compaction or a merge) dims and disables the app bar, message list,
    action bar and conversation and settings drawers, and turns off the edge
    swipes, because switching conversation, provider or model mid-run would
    compact one conversation into another or send half the rules to another
    model. The chat input's Stop routes to `cancelCompaction`, as does the
    drawer's run button, which becomes Stop. The request in flight is raced
    against the cancel (`_unlessStopped`) and its answer discarded; the
    provider still bills it. Nothing is branched or saved after a stop.
*   **Every successful compaction opens a diff, and can be reviewed before
    applying.** `lastCompactBefore` is the seed document rendered by
    `CompactDocument.render`, `lastCompactAfter` the result, and
    `CompactDiffDialog` shows them through `TextDiff`
    (`lib/utils/text_diff.dart`, a line LCS with a word diff inside lines it
    pairs as edits). When `Changes only` is on, it shows only non-blank added,
    removed, and edited lines under their enclosing headings (omitting unchanged
    sections and `···` ellipsis placeholders); when off, it shows the full
    content. Blank-line shifts are excluded from the `+`/`-` chip counts. A
    seeded run that only added lines is called out, and a large word-count drop
    (>=50 words before and >30% shrink) raises a reduction warning. With the
    Summarize drawer's persisted `Review before applying` switch on (default,
    `airp_summarize_review_before_apply`), `compactWithRules(deferCommit: true)`
    stages the result until the user taps **Apply** (`commitPendingCompaction`)
    or **Reject** (`discardPendingCompaction`, gated by a confirmation dialog
    warning that API token costs for the run have already been incurred).
    Merges have no earlier version and show none. Guarded by
    `test/compact_diff_dialog_test.dart` and `test/compaction_run_test.dart`.
*   **View Chronicle** is inside the Summarize / Context drawer for
    conversations with a pinned chronicle. It closes the drawer and calls
    `ChatMessagesList.pointAtChronicle` to scroll to the top and flash the
    chronicle's border for 2.4 s. A compaction or merge that creates a
    chronicle uses `ChatProvider.takePointAtChronicle` to open the new
    conversation at that block.
*   A rule's name sits on its own wrapping line in its card. It shared a row
    with four controls and showed "Key" for "Key Events", and the name is
    now the heading of the section the rule owns.
*   The mode selector is a full-width `SegmentedButton` (Simple / Chronicle)
    above a full-width run button, with every label in a scale-down
    `FittedBox`. It was a dropdown sharing a row with the button, which on a
    phone cut "Simple Compact to New Conversation" to "Simple Compact".
*   Rules persist under `airp_summarize_compact_rules`. When that key is
    absent, the drawer migrates `prefCompressPrompt` and
    `prefVoiceSamplesPrompt` into rules 1 and 2. Those two prompts have been
    user-editable since 0.7.x, so do not reset them on upgrade.
*   Rule ids key the drawer's per-rule `TextEditingController`s. `decodeRules`
    replaces an empty or duplicated id, because two rules sharing one id share
    one controller and edits land in the wrong prompt.
*   `compactDocumentNotifier` carries the live document to the drawer's
    editable box; `overrideCompactDocument` is what the user typed. Every rule
    drains that edit through `ChatProvider.documentForNextRule` before it runs,
    so the edit becomes the base that rule revises and only an edit made during
    the last rule is still pending at the end. Left to sit, it was stale by the
    time it was read: the box is repainted with each later rule's output
    without firing `onChanged`, so the user's older text silently replaced
    every rule that ran after they stopped typing. The box compares against the
    last value it saw rather than guarding on focus, because a focus guard
    would drop the next rule's write.

**The chronicle** is a `ChatMessage` with `isChronicle: true`, pinned at index
0, that accumulates across conversations. It is NOT a `Lorebook`: that is
keyword recognition over the current input (see "Lore recognition").

*   `ChatProvider.pinChronicle` forces the block into the outbound window from
    both `_limitedHistory` and `_estimatePromptTokens`. A tail window drops it
    once the conversation passes `historyLimit`, and drops it immediately when
    Message History is off, which zeroes the limit. Both call the one helper;
    if they ever diverge, `TokenUtils.calibrate` folds the error into the
    per-provider ratio and the meter goes wrong in every conversation.
*   It is undeletable: `deleteMessage` refuses it, the regenerate removals go
    through `_removeRangeKeepingChronicle`, the three `_messages.last`
    overwrite sites check it, and `dropEmptyAssistantPlaceholders` keeps it.
    Detaching it from the conversation drawer is the opt-out.
*   Do not deliver it through `session.systemInstruction`:
    `autoSaveCurrentSession` writes the assembled instruction there and
    `loadSession` reads it back into the raw field, so anything parked there
    grows on every save/load cycle.
*   Do not collapse it by wrapping the body in `<think>` tags. Every outbound
    builder strips think blocks, so it would render and reach the model as
    nothing.
*   The chronicle list in the conversation drawer is DERIVED from the saved
    sessions (`availableChronicles`), not kept in a store of its own, so each
    saved conversation holding one IS a generation. This is why chronicles
    travel in `.airp` exports for free: they ride inside the
    already-whitelisted `sessions` key.
*   **A chronicle run leaves the source conversation untouched.** The new
    block goes only into the branch. `compactWithRules` used to overwrite the
    chronicle in the source in place and save it, which destroyed the
    generation the new one was built from: with the list derived from saved
    conversations, that previous generation existed nowhere else and there was
    no way back to it. The plain compact mode still appends its block to the
    source, because there is no earlier block there to lose.
*   `mergeSessionsIntoChronicle` merges several conversations, preferring each
    one's existing compact blocks and falling back to summarising its full
    transcript. `sessionHasCompactBlock` recognises both `isChronicle` and the
    older `**[Summary]**` style headings, so conversations compacted by any
    earlier version still merge. Sources are ordered by
    `ChatProvider.orderForMerge`, which sorts on the session id, not on the
    saved-session list: `SessionService.saveCurrentSessionData` moves a
    conversation to the head of that list on every autosave, so ordering by it
    meant that opening a conversation to see which generation it was made the
    merge treat it as the newest source, and the merge prompt prefers the later
    source when reconciling contradictions. Session ids are epoch milliseconds
    assigned at creation. Guarded by `test/chronicle_compaction_test.dart`.

## Fonts

`lib/utils/app_fonts.dart` is the font catalogue. `ThemeProvider` resolves
through it and the text designer generates its menu from it; do not add a face
to one without the other, which is the bug the table replaced.

`AppFont.key` is persisted under `app_font_style` and travels in config packs.
Never rename a key or repoint one at a different face: it silently resets a
user's font. `AppFonts.resolve` falls back to the system default for unknown
keys, so a config pack from a newer build degrades instead of crashing.

Faces are fetched by `google_fonts` at first use, not bundled.

## Markdown colours

Only three markdown elements are user-tintable: paragraph, italic and bold.
Roleplay prose is narration plus `"dialogue"` plus `*actions*`, with bold for
emphasis; nothing else appears in it often enough to earn a picker.

Everything else still RENDERS. `markdownStructureColor` (headings, list bullets,
strikethrough) tracks `textColor`, `markdownBlockquoteColor` tracks
`subtitleColor`, and `markdownLinkColor` stays distinct because web search
answers are full of links. Do not remove those getters believing the elements
are unused: the Summarize drawer's default voice-samples prompt asks the model
for "Markdown headings per character, with a bulleted list of samples below each
heading", so first-party output depends on headings and lists painting.

**Bloom shadows come from one helper per widget, never copied per style.**
`MessageBubbleMarkdown` builds a local `glow(color, blurRadius)` and every
entry in its `MarkdownStyleSheet` goes through it; `SettingsDrawer._sectionTitle`
does the same for its nine section headings. Both were hand-written per
element before, and both drifted: `em`, `strong`, `del`, `listBullet` and
`blockquote` never glowed while `p`, `a` and the headings did, and only two of
nine settings headings carried the shadow. Roleplay prose is mostly `*actions*`
and `**emphasis**`, so the markdown gap showed up in precisely the text the
effect exists for. Each markdown element blooms in its own colour, so a
user-tinted bold glows to match instead of haloing in the paragraph colour.

`ThemeProvider.updateMarkdownColor` ignores an unknown type rather than
throwing, so a config pack written while the ten retired pickers existed still
applies. Their `color_md_*` prefs keys are left on disk untouched rather than
deleted.

## Token accounting

`lib/utils/token_utils.dart` is the single source for token math. Nothing else
should hand-roll a heuristic; `LorebookService` and the context meter share it so
a budget is spent in the unit the meter reports.

The context meter is anchored, not measured. `ChatProvider._recordUsage` stores
the `prompt_tokens` the provider actually reported and the message count it
covered; `updateTokenCount` estimates only the text added since that anchor and
scales that delta by a per-provider calibration ratio persisted under
`airp_token_calibration`. The delta is allowed to go negative so deleting a
message shrinks the meter. There is deliberately no local tokenizer and no
`countTokens` round trip: AIRP targets a dozen providers with different
tokenizers, a vocab asset would be correct for only one of them, and the round
trip cost a request per turn and failed silently.

Two rules keep the estimate honest:

*   Estimate the prompt that is actually sent. Use the assembled instruction
    from `PromptPipelineService.buildSystemInstruction`, never the raw
    `_systemInstruction` field, and window messages by `historyLimit` exactly as
    `_limitedHistory` does.
*   Normalize usage at the boundary. Providers disagree on shape: Gemini emits
    camelCase `usageMetadata` whose `candidatesTokenCount` excludes thoughts,
    some gateways emit `input_tokens`/`output_tokens`, and reasoning and cache
    figures sit inside `*_details` objects. `TokenUtils.normalizeUsage` maps all
    of them onto `prompt_tokens` / `completion_tokens` / `total_tokens`, and is
    applied on read as well as on write so older sessions still render.

## Lore recognition (formerly the lorebook)

**Read this before touching anything named "lorebook".**

`0.6.11.1` deliberately replaced history-based lorebook injection with
current-input lore recognition. `0.8.0` purged the machinery that removal
orphaned. What exists now:

*   `ChatProvider.recognizeLoreEntriesFromInput(String input)` scans **only the
    message currently being typed**, not conversation history.
*   `LorebookService.matchEntries()` returns a flat list sorted by
    `LorebookEntry.order`. Matching supports keywords, secondary AND/NOT keys,
    constant entries, probability, character filters, inclusion groups, recursion,
    and a token budget.
*   Matches are injected into the system instruction as a single
    `--- Recognized World Lore ---` block by
    `PromptPipelineService.buildSystemInstruction`.
*   A glow preview under the chat input shows the first match. The colour is
    user-configurable.

What was removed and must NOT be reintroduced casually:

*   Positional injection (`beforeCharDefs`, `afterCharDefs`, `emTop`, `emBottom`,
    `anTop`, `anBottom`, `atDepth`, `outlet`).
*   Timed effects (sticky, cooldown, delay) and `LorebookSessionState`.
*   `LorebookEvalResult`, activation traces, and the diagnostics panel.
*   `PromptPipelineService.evaluateLorebooks`.

**Serialization fields are deliberately retained.** `Lorebook.scanDepth`,
`tokenBudget`, `recursionSteps`, `caseSensitive`, `matchWholeWords` and
`LorebookEntry.position`, `depth`, `role`, `sticky`, `cooldown`, `delay`,
`preventRecursion`, `excludeRecursion` are part of the SillyTavern V2
`character_book` spec. The engine ignores most of them, but they must survive an
import/export cycle. Do not delete them as "unused". `test/prompt_pipeline_test.dart`
guards this.

`collectDepthEntries` now handles only the character card's `depthPromptText` and
`postHistoryInstructions`.

## Character cards, backups, config packs, and updates

*   **Character cards (V2 & V3):** `CharacterCardService` parses PNG (`tEXt`/`iTXt`
    chunks) and JSON cards, flattening V3 wrapper schemas back into V2 fields so
    existing prompt assembly and lorebooks never break, and exports using
    `kCharacterCardV3Schema`. Embedded `character_book` entries load read-only
    under Character Card > World Lore.
*   **Config Packs:** `ConfigPackService` (`airp_config_packs`) snapshots every
    settings-drawer bucket (`chat`, `settings`, `theme`, `vfx`, `scale`) and
    deliberately strips `sessions` and API keys. SillyTavern Chat-Completion
    presets (`sourceFormat: 'sillytavern'`) are import-only.
*   **`.airp` Library backups:** Exported from the Library panel's Snapshots tab
    (conversations-only) and merged on import via `LibraryService.importLibrary`
    (sessions by ID, system prompts by title). Any new persisted settings key
    that should survive backup import must be added to `importLibrary`'s
    whitelist.
*   **In-app Android updater:** `UpdateService` and `UpdateProvider` check
    `https://api.github.com/repos/JCDC0/AIRP/releases/latest` comparing against
    `appVersion` (not `PackageInfo.version`, which lacks 4-part patch labels),
    with a 24-hour auto-check throttle (`airp_update_last_check`) and skip state
    (`airp_update_skipped_version`). Returns a typed `UpdateCheckResult` so
    forced checks surface `Up to date` or exact errors, validates HTTP 200 and
    non-empty bytes during download, always displays download/install errors in
    `UpdateSettingsPanel`, and checks `canRequestPackageInstalls()` in
    `MainActivity.kt` (opening Android's unknown-sources settings screen if
    needed) before launching `ACTION_VIEW` via `FileProvider`.
*   **Windowed chat rendering (`MessageWindow`):** `ChatMessagesList` renders
    a sliding window of messages (`initialCount = 10`, `pageStep = 5`,
    `maxVisible = 15`) so long conversations open cleanly at the bottom via
    `jumpToBottomSettled()` without layout lag. Scrolling near the top/bottom
    edges loads 5 blocks at a time and anchors via `Scrollable.ensureVisible`
    on the overlap boundary; `scrollToTop()`, `scrollToBottom()`,
    `pointAtChronicle()`, and In-Chat Find (`scrollToMessage()`) shift the
    window as needed. Windowing is strictly UI-only and never trims
    `ChatProvider.messages` or outbound JSON payloads. Guarded by
    `test/message_window_test.dart`.
*   **Background execution on Android:** `BackgroundExecutionService` +
    `AirpGenerationService.kt` (`foregroundServiceType="dataSync"`, bounded
    15-minute `PARTIAL_WAKE_LOCK`) are kept in sync from `ChatProvider` while
    any stream, non-streamed generation, or compaction is active, preventing
    Android from suspending network sockets when the user switches apps.
*   **Storage counter & model auto-refresh:** `SettingsHeader` displays live
    `App` / `Chats` / `Current` storage usage via `StorageInfoService`.
    `ModelSelector` auto-refreshes `ChatProvider.refreshCurrentModels()` in the
    background when opened while keeping cached models searchable.
*   **Visual effects & CRT:** Particles run on a single `Ticker` and single
    `Canvas.drawAtlas` call drawing a deterministic prefix of a fixed-seed pool
    (sliders are percentages of the max pool so raising them adds particles
    without reseeding). `CrtScreen` (`_RenderCrtEffect`) rasterizes the chat
    surface into a detached `OffsetLayer` each frame through `shaders/crt.frag`,
    falling back cleanly if the shader cannot compile.

## Key files

*   `lib/main.dart`: entry point, Provider setup, and lifecycle flush observer.
*   `lib/providers/chat_provider.dart`: main state, send path, compaction, and session orchestration.
*   `lib/services/chat_api_service.dart`: raw Gemini REST + OpenAI-compatible streaming and tool detection.
*   `lib/services/compaction_service.dart`: shared `CompactDocument`, section adoption, `patch` tool specs, and rule prompts.
*   `lib/services/prompt_pipeline_service.dart`: prompt engineering core.
*   `lib/services/strategies/`: strategy implementations per provider.
*   `lib/services/model_registry_service.dart`: model discovery, caching, fetch errors.
*   `lib/widgets/summarize_drawer.dart` and `lib/widgets/compact_diff_dialog.dart`: compaction rules UI, review/reject diff popup.
*   `lib/utils/text_diff.dart`: line LCS and word-level diff engine.
*   `lib/models/`: data models for chat, lorebooks, character cards, and config packs.
*   `lib/utils/constants.dart`: pref keys, base URLs, defaults, asset lists.
*   `docs/design/CHRONICLE-COMPACTION.md`: original Chronicle design notes and data-safety invariants.

## Open work

`docs/audits/` holds the 0.8 pre-release audit set:

*   `AUDIT-0.8.md`: original defect audit. Gemini streaming bug, four persistence
    bugs, deferred Android release blockers.
*   `AUDIT-0.8-ADDENDUM.md`: data-integrity bugs, streaming performance profile,
    feature backlog.
*   `DEAD-CODE-AND-DOCS.md`: orphan inventory and documentation state.

`AUDIT-0.8.md` section 1 (the Gemini `alt=sse` bug) was FIXED in `0.7.27` and is
guarded by `test/gemini_stream_url_test.dart`. Everything else in all three
documents remains open.

The highest-priority open item is the remaining cause of permanent,
unrecoverable data loss, in `AUDIT-0.8-ADDENDUM.md` section 2:

*   **2.1** (corrupt `airp_sessions` blob wiping all conversations) was FIXED in
    `0.8.4`: `SessionService.loadSessions()` parses per-session inside
    `try/catch`, backs up any corrupt raw payload to
    `airp_sessions_corrupt_<epochMs>`, and sets `loadFailed` so
    `persistSessions()` refuses to overwrite unread data. Guarded by
    `test/session_service_corrupt_guard_test.dart`.

**2.2** (background stream completions never written to disk) was FIXED in
`0.7.29` and is guarded by `test/session_service_background_persist_test.dart`.

Version history lives in `docs/agents/CHANGELOG.md`.

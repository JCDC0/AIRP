# AIRP

**AIRP** (AI Roleplay) is a customizable, privacy-first AI chat and roleplay app built with Flutter. Bring your own API keys or connect to a local server on your own hardware, keep your conversations and credentials stored locally on your device, and shape both the writing engine and the atmosphere to fit your story.

![Flutter](https://img.shields.io/badge/Flutter-%2302569B.svg?style=for-the-badge&logo=Flutter&logoColor=white)
![Dart](https://img.shields.io/badge/dart-%230175C2.svg?style=for-the-badge&logo=dart&logoColor=white)
![Gemini](https://img.shields.io/badge/Google%20Gemini-8E75B2?style=for-the-badge&logo=google&logoColor=white)

<p align="center">
  <img src="docs/screenshots/airp-text.jpg" width="250" alt="A roleplay reply from Gemma 4 31B through the Gemini provider, with styled text and the message toolbar">
  <img src="docs/screenshots/airp-text2.jpg" width="250" alt="A roleplay reply through OpenRouter showing the context counter and version navigation">
  <img src="docs/screenshots/airp-background-test.jpg" width="250" alt="An empty chat over a beach background with floating dust motes">
</p>

## Why AIRP?

* **Your keys, your device**: AIRP talks directly to the AI providers you choose. Conversations stay on your device, and API keys are stored in platform-encrypted secure storage.
* **One app for cloud and local AI**: Switch between Google Gemini, OpenRouter, NanoGPT, NVIDIA NIM, DeepSeek, Ollama (local or cloud), any OpenAI-compatible server, or a local network server like LM Studio.
* **Built for long-running roleplay**: Import SillyTavern character cards and world lore, compact long chats into persistent multi-chapter Chronicles without losing earlier plot lines, and branch or regenerate replies freely.
* **Make it feel like your story**: Pick from 42 fonts, custom bubble and markdown colors, 26 built-in or custom backgrounds, weather particle overlays, a CRT screen filter, and phone, tablet, or desktop layouts.

---

## Core Features

### Multi-Provider Chat & Model Picker

* **8 built-in backends**: Google Gemini, OpenRouter, NanoGPT, NVIDIA NIM, DeepSeek, Ollama, OpenAI Compatible, and Local.
* **Automatic model discovery**: Entering an API key or server URL loads available models automatically, showing pricing, context limits, or local parameter/quantization details when the provider reports them.
* **Searchable Model Manager**: Opening the model picker automatically refreshes the provider's live model list in the background while keeping cached models searchable, with favorite bookmarking and full model metadata.
* **Background streaming & app switching**: Send a message, switch to another conversation or another Android app, and let AIRP keep generating or compacting in the background with an active status notification until the reply finishes.
* **Flexible delivery**: Toggle **Stream Replies** off if you prefer complete single-shot responses, and choose OpenRouter **Service Tiers** (`Default`, `Flex`, `Priority`, or `Ultrafast`) when supported.
* **Multimodal attachments**: Attach images, PDFs, and text files directly in chat.

### Long-Story Memory: Compaction & Chronicles

Long roleplays eventually outgrow any context window. Tap the **Summarize / Context** (compress) icon in the top bar to condense a conversation cleanly using ordered, customizable compaction rules:

* **Custom Compaction Rules**: Add, rename, reorder, toggle, or edit rules (such as `Key Events`, `Characters`, `Relationships and Dynamics`, `Established Lore`, `Unresolved Threads`, and `Cast and Voices`). Each rule updates one shared document in order, and you can watch or edit the live document as it builds.
* **Simple Compact**: Summarizes the current conversation into a single block and starts a fresh branch with that summary plus `0` to `40` carried recent messages.
* **Compact to Chronicle**: Maintains a long-term **Chronicle** pinned at the top of your story across many conversations. Existing sections are preserved and updated incrementally with targeted patches so earlier chapters and details are kept instead of rewritten from scratch.
* **Review & Reject Before Applying**: With **Review before applying** enabled (on by default), every run opens a side-by-side style diff popup showing `Changes only` or the full document, word count changes, and a large-reduction warning if a model trims too much. You can **Apply** to save and switch to the new branch, or **Reject** to discard the run and keep your original conversation untouched (with a reminder that provider API costs have already been incurred).
* **View, Attach & Merge Chronicles**: Jump to the active conversation's pinned Chronicle from the Summarize drawer, attach or detach any saved Chronicle in the Conversations drawer, or multi-select several conversations to merge them into one unified Chronicle.

### Roleplay Tools: Prompts, Character Cards & World Lore

* **Layered System Prompts**: Write your main system instruction and save reusable prompts to a local library.
* **Character Cards (SillyTavern V2 & V3)**: Import PNG or JSON character cards, edit character fields in-app (name, description, personality, scenario, example dialogue, alternate greetings, depth prompt, post-history instructions, tags), and export back to JSON.
* **Input-Driven Lore Recognition**: Embedded character lorebooks and global lore entries match against the message you are currently typing using keywords, secondary AND/NOT keys, constant entries, probability, inclusion groups, character filters, recursion, and token budgets. A subtle glow strip beneath the input box previews the entry about to activate before you send.

### Reasoning, Web Search & Generation Controls

* **Reasoning / Thinking Models**: Enable reasoning and pick an effort depth supported by your active provider. The model's internal thought process stays tucked behind a collapsible **Show Thought Process** chip on each reply and stays read-only while editing messages.
* **Web Search (BYOK)**: Use native provider search (Gemini, OpenRouter, NanoGPT) or bring your own search backend: **Brave Search**, **Tavily**, **Serper.dev**, **SearXNG**, or **DuckDuckGo**. AIRP shows the exact queries run inline and lets you cap search rounds and result counts.
* **Generation Parameters**: Tune Temperature, Top P, Top K, Repetition Penalty, Max Output Tokens, Message History window, and Gemini safety filters. Each major drawer section has a master switch so you can turn whole groups on or off quickly.

<p align="center">
  <img src="docs/screenshots/airp-parameter-settings.jpg" width="250" alt="Generation Parameters with message history limit, reasoning mode and effort, and temperature">
</p>

### Reading, Navigation & Backups

* **Conversation Management**: Search chats by title, star favorites to pin them to the top, fork from any message, edit/copy/delete messages, and step through regenerated reply versions (`2/3`).
* **In-Chat Find**: Press `Ctrl+F` / `Cmd+F` (or tap the magnifying glass) to search inside a conversation, step through matches (`Ctrl+G` / `Cmd+G`), and highlight hits inline.
* **Fast Long-Chat Viewing**: Opening a long conversation loads the latest 10 blocks straight at the bottom and smoothly pages older blocks as you scroll up (up to 15 shown at once) without hiding any context sent to the AI.
* **Live Context Counter, Token Usage & Storage**: Track estimated context usage in the top bar, per-message token breakdowns, and app/conversation storage space right below the version number in Settings.
* **Backups, Safety & Config Packs**: Export or import conversations as `.airp` files (merged safely without duplicating), protect saved chats with automatic corrupt-data backups, save named **Config Packs**, and import SillyTavern Chat-Completion presets.
* **In-App Updates (Android)**: Tap the version number in Settings (or let the daily check run) to check GitHub Releases, download the latest APK with live progress, and launch the installer directly.

### Visuals, Atmosphere & Multi-Device Scaling

<p align="center">
  <img src="docs/screenshots/airp-backgrounds.jpg" width="250" alt="Environmental effects toggles and the chat background gallery">
  <img src="docs/screenshots/airp-ui-settings.jpg" width="250" alt="Layout and Scaling settings with Phone, Tablet and Desktop presets">
</p>

* **Themes & Text Designer**: Full Light and Dark mode, custom accent color, independent User/AI bubble colors and opacities, 42 Google Fonts across seven categories, and dedicated color pickers for **Narration**, **Italic (actions)**, and **Bold (emphasis)**.
* **Atmosphere & CRT Filter**: Toggle Bloom glow, orbiting border animations, Floating Motes, Rain, Fireflies, and a live CRT post-process with independent Intensity, Scanlines, and Fisheye controls.
* **Backgrounds**: Pick from 26 built-in backgrounds or import your own images, persisted per conversation.
* **Multi-Device Scaling**: Automatic Phone, Tablet, and Desktop presets with sliders for font size, icon size, drawer width, and input height, plus pinch-to-zoom on chat history.

---

## Quick Start

### Running from Source

1. Install the [Flutter SDK](https://docs.flutter.dev/get-started/install) (this repository targets the Flutter `3.35.x` line).
2. Clone and run:

   ```bash
   git clone https://github.com/JCDC0/AIRP
   cd AIRP
   flutter pub get
   flutter run
   ```

### Connecting Your First AI Provider

<p align="center">
  <img src="docs/screenshots/airp-settings.jpg" width="250" alt="Settings drawer showing Core Components, API key field, and model selection">
</p>

1. Tap the provider name in the top bar and pick a provider.
2. Open the **Settings Drawer** (gear icon or swipe from the right) and expand **Core Components**.
3. Paste your API key or server URL. AIRP fetches the provider's model list automatically (or tap **Load Models** / **Refresh Models**).
4. Pick a model from **Model Selection** and tap the **Save** button.

| Provider | What you need | Where to get it |
|---|---|---|
| **Google Gemini** | API key | [Google AI Studio](https://aistudio.google.com/) |
| **OpenRouter** | API key | [OpenRouter](https://openrouter.ai/) |
| **NanoGPT** | API key | [NanoGPT](https://nano-gpt.com/) |
| **NVIDIA NIM** | API key | [build.nvidia.com](https://build.nvidia.com/) |
| **DeepSeek** | API key | [DeepSeek Platform](https://platform.deepseek.com/) |
| **Ollama** | Server URL (optional API key for Ollama Cloud) | [Ollama](https://ollama.com/) (`http://localhost:11434` by default) |
| **OpenAI Compatible** | Base URL (before `/chat/completions`) and optional API key | Any OpenAI-compatible gateway or self-hosted server |
| **Local** | Local server URL (e.g. `http://<PC_IP>:1234/v1`) | [LM Studio](https://lmstudio.ai/), llama.cpp, or similar |

---

## Documentation for Developers & AI Coding Agents

User-facing documentation lives in this README. Technical architecture, code invariants, provider checklists, build rules, and agent handoff notes live in separate engineering documents so both human contributors and AI agents have a single source of truth:

* **[docs/agents/ARCHITECTURE.md](docs/agents/ARCHITECTURE.md)**: The canonical codebase guide ("code bible") covering architecture, services, state persistence, provider wire formats, compaction and chronicle invariants, testing pitfalls, and versioning rules. (`AGENTS.md`, `CLAUDE.md`, and `GEMINI.md` all point here.)
* **[docs/agents/CHANGELOG.md](docs/agents/CHANGELOG.md)**: Detailed version-by-version history and architectural decisions.
* **[docs/design/CHRONICLE-COMPACTION.md](docs/design/CHRONICLE-COMPACTION.md)**: Original design notes and data-safety invariants for the Chronicle feature.
* **[docs/audits/](docs/audits/)**: Known open defects and audit inventory.

---

## Disclaimer

This project was developed with the assistance of AI tools as a personal project. Use at your own risk; the author is not responsible for API usage costs incurred through third-party providers.

## License

AIRP is open-source under the MIT License. See [LICENSE](LICENSE).

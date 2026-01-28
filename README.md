# AI Novel Translator

Multiplatform Flutter app for translating Japanese EPUBs to English with a glossary and export pipeline.

## Windows Setup

- Prerequisites:
	- Install Flutter (stable) and run `flutter doctor`.
	- Install Visual Studio (or Build Tools) with the "Desktop development with C++" workload.
	- Enable Windows Developer Mode to allow plugin symlinks:
		- Open Settings → For Developers → Turn on "Developer Mode".
		- Or run `start ms-settings:developers` in PowerShell.

- First-time project setup:
	- From the project root, run:

		```powershell
		flutter config --enable-windows-desktop
		flutter create --platforms=windows .
		flutter pub get
		```

- Run the app on Windows:

		```powershell
		flutter run -d windows
		```

## Features

- Glossary management backed by Hive (cross-platform).
- Batch translation orchestration and cost estimation.
- EPUB export with images, footnotes, and metadata.

## AI Providers

The app supports multiple AI providers for translation:

- **OpenAI**: GPT-4, GPT-4o, GPT-4.1 models
- **Anthropic**: Claude 3.5 Sonnet, Claude 3.5 Haiku, and other Claude models
- **Venice.ai**: Various open-source models
- **OpenRouter**: Access to multiple AI models through a single API
- **Grok**: xAI's Grok models
- **KoboldCPP**: Local AI models running on localhost:5001 (no API key required)
- **FakeAI**: Mock provider for testing and development (no API key required)

### FakeAI Provider

The FakeAI provider is designed for testing and development purposes. It generates realistic-looking fake translations without making actual API calls or incurring costs.

**Features:**
- Generates mock translations using English words only
- Supports metadata extraction, chapter titles, and full content translation
- Simulates realistic API delays (500-2000ms)
- Provides streaming responses with chunked output
- No API key or internet connection required
- Useful for UI testing, development, and demonstrations

**Models available:**
- `fakeai-fast`: Quick responses with shorter delays
- `fakeai-quality`: Standard fake responses
- `fakeai-creative`: More varied and creative fake content

## Development

- Format, analyze, and test:

		```powershell
		flutter format .
		flutter analyze
		flutter test
		```

- Format, analyze, and test:

		```powershell
		flutter format .
		flutter analyze
		flutter test
		```


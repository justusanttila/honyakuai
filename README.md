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

## Development

- Format, analyze, and test:

		```powershell
		flutter format .
		flutter analyze
		flutter test
		```


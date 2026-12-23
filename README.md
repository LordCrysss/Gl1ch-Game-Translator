<img width="1415" height="821" alt="Screenshot 2026-12-23 at 16 04 57" src="https://github.com/user-attachments/assets/85507667-c16c-459f-b0e6-8a08f8fb5483" />
# 🇺🇦 Gl1ch Overlay Translator UKRAINE

**Real-time Ukrainian game translator for macOS**

Gl1ch Game Translator recognizes English text from game windows and translates it into Ukrainian locally on Apple Silicon Macs.

## What's new in 6.2.1

- Branded Gl1ch macOS application icon for Finder and Dock.
- Gl1ch logo in the main application window.
- Updated installer, version metadata and documentation.
- Compatible preferences can be carried over from version 6.2 and earlier supported releases.
- Existing Ukrainian translation model and overlay features are retained.

## Features

- Real-time English-to-Ukrainian translation and Ukrainian user interface.
- Offline translation without API keys or server rate limits.
- NPC dialogues, quests and item descriptions.
- Floating, resizable overlay with adjustable background transparency and opaque text.
- Customizable font size and light/dark themes.
- Editable capture regions, HUD filtering and automatic overlay hiding.
- Optional local translation cache.

## System requirements

| Component | Requirement |
|---|---|
| Operating system | macOS 15 or later |
| Processor | Apple Silicon M1 or newer |
| RAM | 8 GB recommended |
| Python | Native arm64 Python 3.9 or later |
| Build tools | Xcode Command Line Tools with macOS SDK 15 or later |
| Internet | Required for initial dependency and model downloads |

## Installation

1. Download the ZIP package from [Releases](../../releases) and extract it to Downloads. Ensure all files, including `AppIcon.icns`, are together.
2. If needed, install Xcode Command Line Tools:

   ```bash
   xcode-select --install
   ```

3. Open Terminal and run:

   ```bash
   cd ~/Downloads/Gl1ch_Game_Translator_v6.2.1_Ukrainian_Offline_Private
   bash Install.command
   ```

   If you downloaded the repository rather than the release ZIP, navigate to that extracted directory instead.

4. The installer checks or installs local dependencies, reuses a valid existing Ukrainian model or downloads it, tests translation and builds the native application. Launch it using:

   ```bash
   open ~/Applications/"Gl1ch Game Translator 6.2.1.app"
   ```

5. Grant Screen & System Audio Recording permission in System Settings → Privacy & Security when prompted.

The previous application is not deleted. The local model and Python environment are shared between versions. macOS may require a new screen recording permission.

## How to use

1. Launch the game and the translator.
2. Confirm the required permission from the game's administration.
3. Find and select the game window.
4. Select text capture regions. Close dialogues before starting if background HUD filtering is enabled.
5. Start translation and open an NPC dialogue or item description.
6. Customize the overlay position, size, opacity and font.

Use the translator only where screen capture and overlays are permitted by the game's rules.

## Offline engine and privacy

Apple Vision performs OCR. CTranslate2, SentencePiece and an Argos English-to-Ukrainian model perform local translation. Once dependencies and the model are installed, translation does not require an internet connection. Captured text is not sent to external translation services. The application does not modify game files, inject game code or automate gameplay.

Translation accuracy depends on OCR and model quality.

## Technology stack

Swift, SwiftUI, AppKit, ScreenCaptureKit, Apple Vision, Python, CTranslate2, SentencePiece and Argos Translate.

## Testing and status

Version **6.2.1** is under development. The icon structure, installation scripts and source archive have been checked. Native macOS compilation, the icon's appearance in Dock and real-world translation performance require testing on a Mac.

## License

Copyright © 2026 Gl1ch. **All rights reserved.**

This is a private personal-use project. See [LICENSE.txt](LICENSE.txt) and [COPYRIGHT.txt](COPYRIGHT.txt) for the applicable terms. Third-party components and translation models retain their own licenses.

---

**Developed by Gl1ch 🇺🇦**

*Built for macOS. Designed for gamers.*

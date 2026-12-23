# 🇺🇦 Gl1ch Overley Translator

**Real-Time Ukrainian Game Translator for macOS**

Gl1ch Game Translator is an offline game translation application designed for Apple Silicon Macs. It automatically recognizes English text from game windows and translates it into Ukrainian in real time.

## ✨ Features

- Real-time English-to-Ukrainian translation.
- Fully Ukrainian user interface.
- Offline translation without API keys or server rate limits.
- NPC dialogue, quest and item description translation.
- Floating, resizable translation overlay.
- Adjustable background transparency.
- Customizable text size and dark/light themes.
- Editable screen capture regions.
- HUD filtering.
- Automatic overlay hiding.
- Local translation cache.
- No transmission of captured game text to external services.

## 💻 System Requirements

| Component | Requirement |
|---|---|
| Operating System | macOS 15 or later |
| Processor | Apple Silicon M1 or newer |
| RAM | 8 GB recommended |
| Python | 3.9 or later |
| Internet | Required for initial setup |

## 📦 Installation

### Step 1 — Download

Download the latest release from the GitHub **Releases** section and extract the ZIP archive into your Downloads folder.

### Step 2 — Install Xcode Command Line Tools

Open Terminal and run:

```bash
xcode-select --install
```

Skip this step if Command Line Tools are already installed.

### Step 3 — Install Gl1ch Game Translator

Navigate to the extracted directory:

```bash
cd ~/Downloads/Gl1ch_Game_Translator_v6.2_Ukrainian_Offline_Private
```

Run the installation script:

```bash
bash Install.command
```

The installer will automatically:

- Install the required Python dependencies.
- Download the Ukrainian translation model if needed.
- Verify the local translation engine.
- Build the native macOS application.

### Step 4 — Launch the Application

```bash
open ~/Applications/"Gl1ch Game Translator 6.2.app"
```

### Step 5 — Grant Screen Recording Permission

Navigate to:

**System Settings → Privacy & Security → Screen & System Audio Recording**

Enable permission for Gl1ch Game Translator.

## 🎮 How to Use

1. Launch your game.
2. Open Gl1ch Game Translator.
3. Select the game window.
4. Choose the text capture regions.
5. Start automatic translation.
6. Customize the overlay position, size, transparency and font size.

Use the translator only where screen capture and overlays are permitted by the game's rules.

## 🧠 Offline Translation Engine

The application uses a local English-to-Ukrainian translation model powered by CTranslate2 and SentencePiece.

- No API keys.
- No subscriptions.
- No server rate limits.
- No internet connection required for translation after setup.

Translation accuracy may vary depending on OCR quality and the language model.

## 🛠 Technology Stack

- Swift
- SwiftUI
- AppKit
- Apple Vision OCR
- ScreenCaptureKit
- Python
- CTranslate2
- SentencePiece
- Argos Translate

## 📋 Current Version

**Version 6.2 — Ukrainian Offline Edition**

The project is under active development. Native macOS compatibility and performance require further testing.

## 🔮 Development Roadmap

- Improved OCR accuracy.
- Better gaming terminology translation.
- Optimized Apple Silicon performance.
- Improved automatic dialogue detection.
- Support for additional MMORPGs.
- Enhanced overlay customization.

## 🔒 Privacy

Screen capture, text recognition and translation are processed locally on the user's Mac.

The application does not modify game files, inject code into games or automate gameplay.

## 📄 License

Copyright © 2026 Gl1ch.

**All Rights Reserved.**

This project is distributed under a private personal-use license. Unauthorized copying, modification, redistribution and commercial use are prohibited under the applicable license terms.

Third-party libraries and translation models remain subject to their respective licenses.

---

**Developed by Gl1ch 🇺🇦**

*Built for macOS. Designed for gamers.*

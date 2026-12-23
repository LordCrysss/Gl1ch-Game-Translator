import SwiftUI
import AppKit
import Vision
import ScreenCaptureKit
import CoreGraphics
import Darwin
import UniformTypeIdentifiers

@main
struct ScreenshotTranslatorApp: App {
    init() {
        // Preserve non-sensitive preferences when installing alongside earlier releases.
        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: "didMigrateV621") {
            let keys = ["autoOpenOverlay", "gameGlossary",
                        "autoDetectDialogs", "filterHudCounters", "regionProfilesV49",
                        "lightDialogOnlyV44", "translationFontSize", "overlayFontSize",
                        "overlayOpacity", "overlayTransparencyEnabled", "overlayAutoHide",
                        "overlayDarkTheme", "overlayFrame", "persistLocalCache"]
            for domain in ["local.gl1ch.gametranslator.v62", "local.gl1ch.gametranslator.v61", "local.gl1ch.gametranslator.v601", "local.gl1ch.gametranslator.v60"] {
                guard let source = defaults.persistentDomain(forName: domain) else { continue }
                for key in keys where defaults.object(forKey: key) == nil {
                    if let value = source[key] { defaults.set(value, forKey: key) }
                }
            }
            defaults.set(true, forKey: "didMigrateV621")
        }
    }
    var body: some Scene {
        WindowGroup("Gl1ch Game Translator") {
            ContentView()
                .frame(minWidth: 520, minHeight: 360)
        }
        .defaultSize(width: 670, height: 560)
    }
}

struct ContentView: View {
    private let uiLocale = Locale(identifier: "uk")
    @State private var showLicense = false
    @State private var showDiagnostics = false
    @AppStorage("autoOpenOverlay") private var autoOpenOverlay = true
    @State private var confirmOverlay = false
    @StateObject private var overlay = TranslationOverlayController()
    @State private var original = ""
    @State private var translated = ""
    @State private var statusMessage = "Відкрийте скриншот або вставте його з буфера обміну."
    private var status: String { statusMessage }
    @State private var image: NSImage?
    @State private var busy = false
    @State private var translationPaused = false
    @State private var localCache: [String: String] = [:]
    @AppStorage("persistLocalCache") private var persistLocalCache = false
    @AppStorage("gameGlossary") private var gameGlossary = true
    @AppStorage("autoDetectDialogs") private var autoDetectDialogs = false
    @AppStorage("filterHudCounters") private var filterHudCounters = true
    @State private var regionProfiles: [String: [CGRect]] = loadRegionProfiles()
    @State private var activeProfile: String?
    @State private var diagnosticMessage = ""
    private var diagnostic: String { diagnosticMessage }
    @State private var requestWasLive = false
    @AppStorage("lightDialogOnlyV44") private var lightDialogOnly = false
    private let outputTitle = "Український переклад"
    @State private var windows: [SCWindow] = []
    @State private var selectedWindowID: CGWindowID = 0
    @State private var live = false
    @State private var liveTask: Task<Void, Never>?
    @State private var interval: Double = 2
    @State private var allowed = false
    @State private var lastRecognized = ""
    @State private var discovering = false
    @State private var regionPreview: NSImage?
    @State private var showRegions = false
    @State private var regions: [CGRect] = []
    @State private var preparingRegions = false
    @State private var baseline: Set<String> = []
    @State private var learnBackground = true
    @AppStorage("translationFontSize") private var translationFontSize = 15.0
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                if let iconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
                   let icon = NSImage(contentsOf: iconURL) {
                    Image(nsImage: icon)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 44, height: 44)
                        .accessibilityHidden(true)
                } else {
                    Image(systemName: "character.bubble")
                        .font(.system(size: 28, weight: .medium))
                        .foregroundStyle(.blue)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Gl1ch Game Translator").font(.title2.bold())
                    Text("Версія 6.2.1 · Створено Gl1ch").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Label(live ? (translationPaused ? "Пауза" : "Активний") : "Зупинено",
                      systemImage: "circle.fill")
                    .font(.caption)
                    .foregroundStyle(live ? (translationPaused ? Color.orange : Color.green) : Color.secondary)
            }
            ScrollView {
                settingsArea
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(.trailing, 3)
            }
            Divider()
            HStack(spacing: 8) {
                Button(overlay.isVisible ? "Закрити переклад" : "Відкрити переклад",
                       systemImage: "macwindow.on.rectangle") {
                    if overlay.isVisible { overlay.close() }
                    else { confirmOverlay = true }
                }
                Spacer()
                if live {
                    if translationPaused {
                        Button("Повторити", systemImage: "arrow.clockwise") {
                            startTranslation(test: original.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                        .disabled(busy)
                    }
                    Button("Зупинити", systemImage: "stop.fill") { stopLive() }
                        .buttonStyle(.borderedProminent)
                } else {
                    Button("Почати переклад", systemImage: "play.fill") { startLive() }
                        .buttonStyle(.borderedProminent)
                        .disabled(!allowed || selectedWindowID == 0 || busy || discovering || preparingRegions || (!autoDetectDialogs && regions.isEmpty))
                }
            }
            HStack(spacing: 8) {
                ProgressView().controlSize(.small).opacity(busy ? 1 : 0).frame(width: 18)
                Text(diagnostic.isEmpty ? status : diagnostic)
                    .font(.caption)
                    .foregroundStyle(diagnostic.isEmpty ? Color.secondary : Color.orange)
                    .lineLimit(2)
                    .help(diagnostic.isEmpty ? status : diagnostic)
                    .frame(maxWidth: .infinity, minHeight: 30, maxHeight: 30, alignment: .leading)
            }
        }
        .padding(18)
        .environment(\.locale, uiLocale)
        .safeAreaInset(edge: .bottom) {
            HStack {
                Text("© 2026 Gl1ch").font(.caption)
                Spacer()
                Button("Діагностика") { showDiagnostics = true }.buttonStyle(.plain)
                Button("Ліцензія") { showLicense = true }.buttonStyle(.plain)
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .background(.bar)
        }
        .sheet(isPresented: $showDiagnostics) {
            diagnosticsArea
                .environment(\.locale, uiLocale)
                .frame(minWidth: 580, idealWidth: 760, minHeight: 380, idealHeight: 480)
        }
        .sheet(isPresented: $showLicense) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Gl1ch Game Translator").font(.title2.bold())
                Text("Створено Gl1ch · Версія 6.2.1").foregroundStyle(.secondary)
                ScrollView {
                    Text(licenseContent).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Divider()
                HStack {
                    Text("© 2026 Gl1ch").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Закрити") { showLicense = false }.buttonStyle(.borderedProminent)
                }
            }
            .padding(24)
            .frame(minWidth: 540, minHeight: 420)
            .environment(\.locale, uiLocale)
        }
        .alert("Плаваючий переклад", isPresented: $confirmOverlay) {
            Button("Відкрити") {
                overlay.open(text: translated,
                             fontSize: translationFontSize, live: live,
                             busy: busy, paused: translationPaused)
            }
            Button("Скасувати", role: .cancel) {}
        } message: {
            Text("Використовуйте поверх GemstoneRO лише після дозволу адміністрації. Вікно не змінює файли гри та не керує персонажем.")
        }
        .onDisappear {
            stopLive()
            overlay.close()
        }
        .onChange(of: translated) { _, _ in syncOverlay() }
        .onChange(of: live) { _, _ in syncOverlay() }
        .onChange(of: busy) { _, _ in syncOverlay() }
        .onChange(of: translationPaused) { _, _ in syncOverlay() }
        .onChange(of: selectedWindowID) { _, _ in
            restoreRegions()
        }
        .onChange(of: regions) { _, _ in saveRegions() }
        .onAppear {
            if persistLocalCache {
                localCache = UserDefaults.standard.dictionary(forKey: "offlineCacheV60") as? [String: String] ?? [:]
            }
        }
        .onChange(of: persistLocalCache) { _, enabled in
            if enabled { saveLocalCache() }
            else { UserDefaults.standard.removeObject(forKey: "offlineCacheV60") }
        }
        .onChange(of: gameGlossary) { _, _ in clearLocalCache() }
        .sheet(isPresented: $showRegions) {
            if let preview = regionPreview {
                RegionEditor(image: preview, regions: $regions)
                    .environment(\.locale, uiLocale)
            }
        }
    }

    private var settingsArea: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Мова перекладу: англійська → українська", systemImage: "character.bubble")
                .font(.headline)
            Label("Локальний переклад · без інтернету", systemImage: "checkmark.shield")
                .font(.callout.weight(.medium))
                .foregroundStyle(.green)
            Toggle("Ігровий словник (українська)", isOn: $gameGlossary)
                .disabled(busy || live)
            Toggle("Зберігати кеш перекладів на Mac", isOn: $persistLocalCache)
                .disabled(busy || live)
            HStack {
                Text("Оригінал і переклад зберігаються лише локально.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Очистити кеш") { clearLocalCache() }.disabled(busy || live)
            }
            HStack {
                Button("Перевірити мову", systemImage: "checkmark.circle") { startTranslation(test: true) }
                    .disabled(busy || (live && !translationPaused))
                Button("Повторити", systemImage: "arrow.clockwise") {
                    if original.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        startTranslation(test: true)
                    } else { startTranslation() }
                }
                .disabled(busy || !translationPaused)
                Spacer()
            }
            GroupBox("Автоматичний переклад") {
                VStack(alignment: .leading, spacing: 9) {
                    Toggle("Я отримав дозвіл адміністрації на захоплення та плаваюче вікно", isOn: $allowed)
                        .disabled(live)
                    HStack {
                        Button("Знайти вікна", systemImage: "macwindow") { discoverWindows() }
                            .disabled(!allowed || live || discovering)
                        Picker("Гра", selection: $selectedWindowID) {
                            Text("Виберіть вікно").tag(CGWindowID(0))
                            ForEach(windows, id: \.windowID) { window in
                                Text("\(window.owningApplication?.applicationName ?? "Програма") — \(window.title ?? "Без назви")")
                                    .tag(window.windowID)
                            }
                        }
                        .disabled(!allowed || live || discovering)
                        .frame(minWidth: 140)
                    }
                    HStack {
                        Button("Вибрати області…", systemImage: "selection.pin.in.out") { prepareRegions() }
                            .disabled(!allowed || selectedWindowID == 0 || live || busy || discovering || preparingRegions)
                        Text("\(regions.count)/4").font(.callout.monospacedDigit())
                        Spacer()
                        Button("Скинути") { regions.removeAll(); regionPreview = nil }
                            .disabled(regions.isEmpty || live || preparingRegions)
                    }
                    Text("Області зберігаються окремо для кожної гри.").font(.caption).foregroundStyle(.secondary)
                    Toggle("Автопошук світлих вікон (експеримент)", isOn: $autoDetectDialogs).disabled(live)
                    if autoDetectDialogs {
                        Text("Розпізнає світлі панелі без рамок. Якщо пропускає діалоги, вимкніть і виберіть області вручну.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Toggle("Фільтрувати FPS, координати, HP/SP", isOn: $filterHudCounters).disabled(live)
                    Toggle("Ігнорувати фоновий текст (HUD)", isOn: $learnBackground).disabled(live)
                    Toggle("Тільки світлі діалогові вікна", isOn: $lightDialogOnly).disabled(live || autoDetectDialogs)
                    Text("Відкрийте NPC для вибору області. Закрийте діалог перед стартом, якщо увімкнено ігнорування HUD.")
                        .font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Text("Інтервал")
                        Picker("", selection: $interval) {
                            Text("1 сек").tag(1.0)
                            Text("2 сек").tag(2.0)
                            Text("4 сек").tag(4.0)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 180)
                        .disabled(live)
                        Spacer()
                    }
                    Toggle("Автоматично відкривати плаваюче вікно після старту", isOn: $autoOpenOverlay)
                        .disabled(live)
                }
                .padding(4)
            }
            GroupBox("Плаваюче вікно") {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Приховувати без перекладу", isOn: $overlay.autoHide)
                    Toggle("Пропускати кліки до гри", isOn: $overlay.clickThrough)
                    Toggle("Темний фон плаваючого вікна", isOn: $overlay.darkTheme)
                    Toggle("Прозорий фон", isOn: $overlay.transparencyEnabled)
                    HStack {
                        Text("Непрозорість фону")
                        Slider(value: $overlay.opacity, in: 0...1)
                            .disabled(!overlay.transparencyEnabled)
                            .accessibilityLabel("Непрозорість фону плаваючого вікна")
                        Text("\(Int(overlay.effectiveOpacity * 100))%")
                            .monospacedDigit()
                            .frame(width: 44, alignment: .trailing)
                    }
                    Text("Прозорість змінює лише фон. Текст залишається непрозорим.")
                        .font(.caption).foregroundStyle(.secondary)
                    Text("Щоб знову пересувати або змінювати розмір плаваючого вікна, вимкніть пропускання кліків тут.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }
        }
    }

    private var diagnosticsArea: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Діагностика перекладу").font(.title2.bold())
                Spacer()
                Button("Готово") { showDiagnostics = false }.buttonStyle(.borderedProminent)
            }
            HStack {
                Button("Відкрити зображення…", systemImage: "folder") { chooseFile() }
                Button("Вставити скриншот", systemImage: "clipboard") { pasteImage() }
                Spacer()
                Button("Перекласти") { startTranslation() }
                    .disabled(original.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .disabled(busy || live)
            if let image, !live {
                Image(nsImage: image).resizable().scaledToFit().frame(maxHeight: 100)
            }
            if !diagnostic.isEmpty {
                Text(diagnostic).font(.caption).foregroundStyle(.orange).textSelection(.enabled)
            }
            HSplitView {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Розпізнаний текст").font(.headline)
                    TextEditor(text: $original)
                        .font(.system(size: CGFloat(translationFontSize)))
                        .disabled(busy || live)
                        .border(Color.secondary.opacity(0.25))
                }
                .frame(minWidth: 160)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(outputTitle).font(.headline)
                        Spacer()
                        Button("Копіювати") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(translated, forType: .string)
                        }.disabled(translated.isEmpty)
                    }
                    ScrollView {
                        Text(translated.isEmpty ? "Очікуємо переклад…" : translated)
                            .font(.system(size: CGFloat(translationFontSize)))
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                            .padding(8)
                    }
                    .border(Color.secondary.opacity(0.25))
                }
                .frame(minWidth: 200)
            }
            HStack {
                Text(status).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Очистити") {
                    original = ""; translated = ""; image = nil
                    statusMessage = "Відкрийте новий скриншот."
                }.disabled(busy || live)
            }
        }
        .padding(20)
    }

    private func syncOverlay() {
        overlay.update(text: translated,
                       live: live, busy: busy, paused: translationPaused)
    }

    private func finishTranslation(_ result: String, test: Bool, engine: String) {
        if requestWasLive && !live {
            busy = false
            return
        }
        translationPaused = false
        diagnosticMessage = ""
        if test {
            statusMessage = "Переклад працює (\(engine)): \(result)"
            if live { lastRecognized = "" }
        } else {
            translated = result
            statusMessage = live ? "Автопереклад активний (\(engine))." : "Переклад готовий (\(engine))."
        }
        busy = false
    }

    private func clearLocalCache() {
        localCache.removeAll()
        UserDefaults.standard.removeObject(forKey: "offlineCacheV60")
    }

    private func saveLocalCache() {
        guard persistLocalCache else { return }
        UserDefaults.standard.set(localCache, forKey: "offlineCacheV60")
    }

    private func restoreRegions() {
        regionPreview = nil
        activeProfile = windows.first(where: { $0.windowID == selectedWindowID }).map(windowProfileKey)
        regions = activeProfile.flatMap { regionProfiles[$0] } ?? []
    }

    private func saveRegions() {
        guard let key = activeProfile else { return }
        regionProfiles[key] = Array(regions.prefix(4))
        if let data = try? JSONEncoder().encode(regionProfiles) {
            UserDefaults.standard.set(data, forKey: "regionProfilesV49")
        }
    }

    private func translateLocally(_ input: String, language: String, test: Bool) async throws -> String {
        let key = language + "|" + String(gameGlossary) + "|full|" + input
        if !test, let cached = localCache[key] { return cached }
        let lines = input.components(separatedBy: .newlines)
        var results = lines
        var pending: [String] = []
        var indices: [Int] = []
        for (index, line) in lines.enumerated() {
            if line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                results[index] = ""
            } else if !test && language == "uk" && gameGlossary,
                      let local = ukrainianGameGlossary[normalizeLive(line)] {
                results[index] = local
            } else {
                let lineKey = language + "|" + String(gameGlossary) + "|line|" + line
                if !test, let cached = localCache[lineKey] {
                    results[index] = cached
                } else {
                    pending.append(line)
                    indices.append(index)
                }
            }
        }
        // Batch only unknown lines. Keep output order and preserve empty lines.
        var offset = 0
        while offset < pending.count {
            if requestWasLive && !live { throw CancellationError() }
            let end = min(offset + 16, pending.count)
            let batch = Array(pending[offset..<end])
            let values = try await LocalTranslationWorker.shared.translate(batch, language: language)
            for (position, value) in values.enumerated() {
                let index = indices[offset + position]
                guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw NSError(domain: "Gl1chOffline", code: 2,
                                  userInfo: [NSLocalizedDescriptionKey: "Локальна модель повернула порожній рядок."])
                }
                results[index] = value
                let lineKey = language + "|" + String(gameGlossary) + "|line|" + lines[index]
                if !test && localCache.count < 2000 && lines[index].utf8.count <= 4000 {
                    localCache[lineKey] = value
                }
            }
            offset = end
        }
        let text = results.joined(separator: "\n")
        if !test {
            if localCache.count >= 2000 { localCache.removeAll(keepingCapacity: true) }
            if input.utf8.count <= 16000 { localCache[key] = text }
            saveLocalCache()
        }
        return text
    }

    private var licenseContent: String {
        guard let url = Bundle.main.url(forResource: "LICENSE", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return "© 2026 Gl1ch. Створено Gl1ch. Див. LICENSE.txt в архіві."
        }
        return text
    }

    private func discoverWindows() {
        guard allowed else { return }
        discovering = true
        statusMessage = "Отримуємо список вікон…"
        Task { @MainActor in
            defer { discovering = false }
            if !CGPreflightScreenCaptureAccess() {
                guard CGRequestScreenCaptureAccess() else {
                    statusMessage = "Дозвольте запис екрана в Системних параметрах → Приватність і безпека, потім перезапустіть перекладач."
                    return
                }
            }
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
                let ownPID = ProcessInfo.processInfo.processIdentifier
                let previousID = selectedWindowID
                windows = content.windows.filter {
                    $0.owningApplication?.processID != ownPID &&
                    $0.owningApplication != nil && $0.windowLayer == 0 &&
                    $0.frame.width >= 150 && $0.frame.height >= 100
                }
                selectedWindowID = windows.contains(where: { $0.windowID == previousID }) ? previousID : 0
                statusMessage = windows.isEmpty ? "Немає доступних вікон. Відкрийте вікно й оновіть список." : "Виберіть потрібне вікно й натисніть «Почати переклад»."
            } catch {
                statusMessage = "Помилка доступу до вікон: \(error.localizedDescription)"
            }
        }
    }

    private func prepareRegions() {
        guard allowed, !live, !busy,
              let window = windows.first(where: { $0.windowID == selectedWindowID }) else { return }
        preparingRegions = true
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let cfg = SCStreamConfiguration()
        cfg.showsCursor = false
        let scale = min(2.0, 1800.0 / max(window.frame.width, 1))
        cfg.width = max(1, Int(window.frame.width * scale))
        cfg.height = max(1, Int(window.frame.height * scale))
        Task { @MainActor in
            defer { preparingRegions = false }
            do {
                let frame = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
                regionPreview = NSImage(cgImage: frame, size: NSSize(width: CGFloat(frame.width), height: CGFloat(frame.height)))
                showRegions = true
                statusMessage = "Виділіть текст діалогу. Потім закрийте NPC у грі перед запуском."
            } catch {
                statusMessage = "Не вдалося отримати зображення вікна: \(error.localizedDescription)"
            }
        }
    }

    private func startLive() {
        guard allowed, !live, !busy, (autoDetectDialogs || !regions.isEmpty),
              let window = windows.first(where: { $0.windowID == selectedWindowID }) else { return }
        live = true
        translationPaused = false
        diagnosticMessage = ""
        lastRecognized = ""
        baseline = []
        image = nil
        original = ""
        translated = ""
        statusMessage = learnBackground ? "Запам'ятовуємо фон. Діалоги мають бути закриті." : "Очікуємо текст у вибраних областях."
        if autoOpenOverlay && !overlay.isVisible {
            overlay.open(text: translated,
                         fontSize: translationFontSize, live: live, busy: busy,
                         paused: translationPaused)
        }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let cfg = SCStreamConfiguration()
        let scale = min(2.0, 1800.0 / max(window.frame.width, 1))
        cfg.width = max(1, Int(window.frame.width * scale))
        cfg.height = max(1, Int(window.frame.height * scale))
        cfg.showsCursor = false
        let delay = UInt64(interval * 1_000_000_000)
        let areas = regions
        let ignoreBackground = learnBackground
        let requireLightPanel = lightDialogOnly
        let automatic = autoDetectDialogs
        let filterCounters = filterHudCounters
        liveTask = Task { @MainActor in
            var firstFrame = true
            var emptyFrames = 0
            do {
                while !Task.isCancelled && live {
                    if !busy && !translationPaused {
                        let frame = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
                        if Task.isCancelled || !live { break }
                        let onlyPanels = requireLightPanel && !(firstFrame && ignoreBackground)
                        let lines = try await Task.detached(priority: .utility) {
                            let scanAreas = automatic ? detectLightDialogRegions(frame) : areas
                            return try recognizeRegions(frame, areas: scanAreas, lightOnly: onlyPanels && !automatic)
                        }.value
                        if Task.isCancelled || !live { break }
                        if busy {
                            try await Task.sleep(nanoseconds: delay)
                            continue
                        }
                        if firstFrame && ignoreBackground {
                            baseline = Set(lines.map(normalizeHUD))
                            firstFrame = false
                            statusMessage = "Фон запам'ятовано. Відкрийте NPC або інше вибране вікно."
                        } else {
                            firstFrame = false
                            var seen = Set<String>()
                            let newLines = lines.filter { line in
                                let key = normalizeHUD(line)
                                return !key.isEmpty &&
                                    line.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count >= 3 &&
                                    (!filterCounters || !isHudCounter(line)) &&
                                    (!ignoreBackground || !baseline.contains(key)) &&
                                    seen.insert(normalizeLive(line)).inserted
                            }
                            let text = newLines.joined(separator: "\n")
                            let key = normalizeLive(text)
                            if text.isEmpty {
                                emptyFrames = min(2, emptyFrames + 1)
                                if emptyFrames >= 2 {
                                    if !lastRecognized.isEmpty {
                                        original = ""; translated = ""; lastRecognized = ""
                                    }
                                    statusMessage = "Текст не знайдено. Відкрийте NPC або перевірте обрані області."
                                }
                            } else {
                                emptyFrames = 0
                                // Accept new nonempty OCR immediately; only blank frames are debounced.
                                if key != normalizeLive(lastRecognized) {
                                    lastRecognized = text
                                    original = text
                                    startTranslation()
                                }
                            }
                        }
                    }
                    try await Task.sleep(nanoseconds: delay)
                }
            } catch is CancellationError {
                // The user stopped live capture.
            } catch {
                if !Task.isCancelled && live {
                    live = false
                    statusMessage = "Захоплення зупинено: \(error.localizedDescription)"
                }
            }
        }
    }

    private func stopLive() {
        if live {
            live = false
            liveTask?.cancel()
            liveTask = nil
            statusMessage = "Автозахоплення зупинено."
        }
    }

    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.title = "Відкрити зображення"
        panel.prompt = "Відкрити"
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let input = NSImage(contentsOf: url) else {
            statusMessage = "Не вдалося відкрити зображення."; return
        }
        recognize(input)
    }
    
    private func pasteImage() {
        guard let input = NSImage(pasteboard: .general) else {
            statusMessage = "Немає зображення. Натисніть Control + Shift + Command + 4 та виділіть текст гри."
            return
        }
        recognize(input)
    }
    
    private func recognize(_ input: NSImage) {
        guard let data = input.tiffRepresentation else {
            statusMessage = "Не вдалося прочитати зображення."; return
        }
        image = input
        original = ""; translated = ""
        busy = true
        statusMessage = "Розпізнаємо англійський текст…"
        Task { @MainActor in
            do {
                let text = try await Task.detached(priority: .userInitiated) {
                    let request = VNRecognizeTextRequest()
                    request.recognitionLevel = .accurate
                    request.recognitionLanguages = ["en-US"]
                    request.usesLanguageCorrection = true
                    try VNImageRequestHandler(data: data, options: [:]).perform([request])
                    return (request.results ?? []).compactMap {
                        $0.topCandidates(1).first?.string
                    }.joined(separator: "\n")
                }.value
                original = text
                statusMessage = text.isEmpty
                    ? "Текст не знайдено. Спробуйте виділити більшу область."
                    : "Текст розпізнано. За потреби виправте помилки й натисніть «Перекласти»."
            } catch {
                statusMessage = "Помилка розпізнавання: \(error.localizedDescription)"
            }
            busy = false
        }
    }
    
    private func startTranslation(test: Bool = false) {
        guard !busy else { return }
        let input = test ? "Welcome, adventurer!" : original.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else { return }
        busy = true
        requestWasLive = live
        translationPaused = false
        diagnosticMessage = ""
        statusMessage = test ? "Перевіряємо локальну модель…" : "Перекладаємо на Mac…"
        let code = "uk"
        Task { @MainActor in
            do {
                let result = try await translateLocally(input, language: code, test: test)
                finishTranslation(result, test: test, engine: "офлайн")
            } catch {
                busy = false
                if requestWasLive && !live { return }
                saveLocalCache()
                diagnosticMessage = "Локальний рушій: \(error.localizedDescription)"
                translationPaused = true
                statusMessage = "Локальний переклад призупинено. Перевірте встановлення моделі або повторіть."
            }
        }
    }
}

// Ordinary macOS floating utility panel. No modification of game files,
// process memory, input automation or hooks into the game's renderer.
@MainActor
private final class TranslationOverlayController: NSObject, ObservableObject, NSWindowDelegate {
    @Published private(set) var isVisible = false
    @Published private(set) var text = ""
    @Published private(set) var live = false
    @Published private(set) var busy = false
    @Published private(set) var paused = false
    @Published var fontSize: Double = min(30, max(11, UserDefaults.standard.object(forKey: "overlayFontSize") as? Double ?? 15)) {
        didSet { UserDefaults.standard.set(fontSize, forKey: "overlayFontSize") }
    }
    @Published var opacity: Double = min(1, max(0, UserDefaults.standard.object(forKey: "overlayOpacity") as? Double ?? 0.55)) {
        didSet { UserDefaults.standard.set(opacity, forKey: "overlayOpacity") }
    }
    var effectiveOpacity: Double { transparencyEnabled ? opacity : 1 }
    @Published var transparencyEnabled: Bool = UserDefaults.standard.object(forKey: "overlayTransparencyEnabled") as? Bool ?? true {
        didSet { UserDefaults.standard.set(transparencyEnabled, forKey: "overlayTransparencyEnabled") }
    }
    @Published var autoHide = UserDefaults.standard.bool(forKey: "overlayAutoHide") {
        didSet {
            UserDefaults.standard.set(autoHide, forKey: "overlayAutoHide")
            applyVisibility()
        }
    }
    @Published var clickThrough = false {
        didSet { panel?.ignoresMouseEvents = clickThrough }
    }
    @Published var darkTheme = UserDefaults.standard.object(forKey: "overlayDarkTheme") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(darkTheme, forKey: "overlayDarkTheme")
            panel?.appearance = NSAppearance(named: darkTheme ? .darkAqua : .aqua)
        }
    }
    private func applyVisibility() {
        guard let panel else { return }
        if autoHide && live && text.isEmpty && !paused {
            if panel.isVisible { panel.orderOut(nil) }
        } else if !panel.isVisible {
            panel.orderFrontRegardless()
        }
    }
    private var panel: NSPanel?
    private var savedFrame: NSRect? = UserDefaults.standard.string(forKey: "overlayFrame").map { NSRectFromString($0) }

    func open(text: String, fontSize: Double,
              live: Bool, busy: Bool, paused: Bool) {
        update(text: text, live: live, busy: busy, paused: paused)
        if panel != nil {
            applyVisibility()
            return
        }
        if UserDefaults.standard.object(forKey: "overlayFontSize") == nil {
            self.fontSize = min(30, max(11, fontSize))
        }
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 132),
                            styleMask: [.titled, .closable, .resizable, .utilityWindow, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.title = "Gl1ch · Переклад"
        // Keep the native resizable, draggable title bar, but make the content transparent.
        // Never change whole-window alpha: that also fades the text.
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.titlebarAppearsTransparent = true
        panel.hasShadow = false
        panel.alphaValue = 1
        panel.isReleasedWhenClosed = false
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.contentMinSize = NSSize(width: 300, height: 80)
        panel.contentView = NSHostingView(rootView: TranslationOverlayView(controller: self))
        panel.delegate = self
        panel.appearance = NSAppearance(named: darkTheme ? .darkAqua : .aqua)
        panel.ignoresMouseEvents = clickThrough
        if let savedFrame, savedFrame.width >= 300, savedFrame.height >= 100,
           NSScreen.screens.contains(where: { $0.visibleFrame.intersects(savedFrame) }) {
            panel.setFrame(savedFrame, display: false)
        } else if let screen = NSScreen.main {
            let frame = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: frame.minX + 20,
                                         y: frame.minY + 32))
        } else {
            panel.center()
        }
        self.panel = panel
        isVisible = true
        applyVisibility()
    }

    func update(text: String, live: Bool, busy: Bool, paused: Bool) {
        if self.text != text { self.text = text }
        if self.live != live { self.live = live }
        if self.busy != busy { self.busy = busy }
        if self.paused != paused { self.paused = paused }
        applyVisibility()
    }

    func close() {
        panel?.close()
    }

    private func storeFrame() {
        guard let panel else { return }
        savedFrame = panel.frame
        UserDefaults.standard.set(NSStringFromRect(panel.frame), forKey: "overlayFrame")
    }

    func windowDidMove(_ notification: Notification) { storeFrame() }
    func windowDidResize(_ notification: Notification) { storeFrame() }

    func windowWillClose(_ notification: Notification) {
        storeFrame()
        if let panel {
            panel.delegate = nil
        }
        panel = nil
        isVisible = false
    }
}

private struct TranslationOverlayView: View {
    @ObservedObject var controller: TranslationOverlayController
    @State private var showOpacityControls = false

    private var ink: Color {
        controller.darkTheme ? .white : Color(red: 0.06, green: 0.10, blue: 0.16)
    }
    private var backgroundInk: Color {
        controller.darkTheme ? Color(red: 0.035, green: 0.07, blue: 0.12) : .white
    }
    private var outlineInk: Color { controller.darkTheme ? .black : .white }
    private var stateLabel: String {
        if controller.paused { return "Призупинено · перевірте головне вікно" }
        if controller.busy { return "Перекладаємо…" }
        if controller.live { return "Автопереклад активний" }
        return "Автопереклад вимкнено"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Circle()
                    .fill(controller.paused ? Color.orange : (controller.live ? Color.green : Color.gray))
                    .frame(width: 7, height: 7)
                    .help(stateLabel)
                    .accessibilityLabel(stateLabel)
                Text("🇺🇦 UA")
                    .font(.system(size: 11, weight: .semibold))
                    .help(stateLabel)
                Spacer(minLength: 4)
                Button {
                    controller.fontSize = max(11, controller.fontSize - 1)
                } label: { Image(systemName: "minus") }
                    .disabled(controller.fontSize <= 11)
                    .help("Зменшити шрифт")
                Text("\(Int(controller.fontSize))")
                    .font(.caption.monospacedDigit())
                    .frame(width: 22)
                Button {
                    controller.fontSize = min(30, controller.fontSize + 1)
                } label: { Image(systemName: "plus") }
                    .disabled(controller.fontSize >= 30)
                    .help("Збільшити шрифт")
                Button {
                    controller.transparencyEnabled.toggle()
                } label: {
                    Image(systemName: controller.transparencyEnabled ? "circle.lefthalf.filled" : "circle.fill")
                }
                .help(controller.transparencyEnabled ? "Зробити фон непрозорим" : "Увімкнути прозорість фону")
                .accessibilityLabel("Перемкнути прозорість фону")
                Button {
                    showOpacityControls.toggle()
                } label: { Image(systemName: "slider.horizontal.3") }
                    .help("Непрозорість фону")
                    .popover(isPresented: $showOpacityControls, arrowEdge: .bottom) {
                        VStack(alignment: .leading, spacing: 10) {
                            Toggle("Прозорий фон", isOn: $controller.transparencyEnabled)
                            HStack {
                                Text("Фон")
                                Slider(value: $controller.opacity, in: 0...1)
                                    .disabled(!controller.transparencyEnabled)
                                    .accessibilityLabel("Непрозорість фону")
                                Text("\(Int(controller.effectiveOpacity * 100))%")
                                    .monospacedDigit()
                                    .frame(width: 42, alignment: .trailing)
                            }
                            Text("Текст завжди 100% непрозорий.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(12)
                        .frame(width: 260)
                        .preferredColorScheme(controller.darkTheme ? .dark : .light)
                    }
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(controller.text, forType: .string)
                } label: { Image(systemName: "doc.on.doc") }
                    .disabled(controller.text.isEmpty)
                    .help("Копіювати переклад")
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(ink)
            .shadow(color: outlineInk.opacity(0.85), radius: 1)
            .buttonStyle(.borderless)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            
            Rectangle()
                .fill(ink.opacity(0.24))
                .frame(height: 1)

            ScrollView {
                Text(controller.text.isEmpty ? "Очікуємо переклад…" : controller.text)
                    .font(.system(size: CGFloat(controller.fontSize), weight: .semibold))
                    .foregroundStyle(ink)
                    .shadow(color: outlineInk.opacity(0.95), radius: 1, x: 0, y: 1)
                    .shadow(color: outlineInk.opacity(0.9), radius: 2, x: 0, y: 0)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if controller.paused {
                Label("Переклад на паузі", systemImage: "exclamationmark.circle")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(ink)
                    .shadow(color: outlineInk.opacity(0.9), radius: 1)
                    .lineLimit(1)
                    .padding(.horizontal, 9)
                    .padding(.bottom, 4)
            }
        }
        .frame(minWidth: 300, minHeight: 80)
        // Alpha is applied to this background layer only, NEVER to the text or panel.
        .background(backgroundInk.opacity(controller.effectiveOpacity))
        .overlay {
            Rectangle().strokeBorder(ink.opacity(0.28), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .preferredColorScheme(controller.darkTheme ? .dark : .light)
        .environment(\.locale, Locale(identifier: "uk"))
    }
}

// Private pipe transport to a persistent, local-only Python worker.
// No HTTP server, no cloud credentials and no networking in the translation path.
private final class LocalTranslationWorker {
    static let shared = LocalTranslationWorker()
    private let queue = DispatchQueue(label: "local.gl1ch.offline", qos: .utility)
    private var process: Process?
    private var input: FileHandle?
    private var output: FileHandle?
    private var buffered = Data()

    private struct Request: Encodable {
        let language: String
        let lines: [String]
    }
    private struct Response: Decodable {
        let lines: [String]?
        let error: String?
    }

    private init() {
        // A dead child may close its pipe before the next write.
        signal(SIGPIPE, SIG_IGN)
    }

    private func failure(_ message: String) -> NSError {
        NSError(domain: "Gl1chOffline", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }

    private func stop() {
        if let process, process.isRunning { process.terminate() }
        try? input?.close()
        try? output?.close()
        process = nil
        input = nil
        output = nil
        buffered = Data()
    }

    private func ensureRunning() throws {
        if process?.isRunning == true { return }
        stop()
        let root = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Gl1ch Game Translator/Offline", isDirectory: true)
        let python = root.appendingPathComponent("venv/bin/python3")
        let models = root.appendingPathComponent("models", isDirectory: true)
        guard FileManager.default.isExecutableFile(atPath: python.path),
              let script = Bundle.main.url(forResource: "offline_worker", withExtension: "py") else {
            throw failure("Не встановлено локальний рушій. Запустіть SetupOffline.command з архіву.")
        }
        let child = Process()
        let toChild = Pipe(), fromChild = Pipe()
        child.executableURL = python
        child.arguments = ["-u", script.path, models.path]
        child.standardInput = toChild
        child.standardOutput = fromChild
        child.standardError = FileHandle.nullDevice
        try child.run()
        // Only the child keeps the other pipe endpoints.
        try? toChild.fileHandleForReading.close()
        try? fromChild.fileHandleForWriting.close()
        process = child
        input = toChild.fileHandleForWriting
        output = fromChild.fileHandleForReading
    }

    func translate(_ lines: [String], language: String) async throws -> [String] {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[String], Error>) in
            queue.async {
                do {
                    try self.ensureRunning()
                    guard let child = self.process, let input = self.input, let output = self.output else {
                        throw self.failure("Не вдалося запустити локальний рушій.")
                    }
                    let timeout = DispatchWorkItem {
                        if child.isRunning { child.terminate() }
                    }
                    DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 90, execute: timeout)
                    defer { timeout.cancel() }

                    var data = try JSONEncoder().encode(Request(language: language, lines: lines))
                    data.append(10)
                    try input.write(contentsOf: data)
                    while self.buffered.firstIndex(of: 10) == nil {
                        let bytes = output.availableData
                        guard !bytes.isEmpty else {
                            throw self.failure("Локальний рушій зупинився або перевищив час очікування. Натисніть «Повторити».")
                        }
                        self.buffered.append(bytes)
                        guard self.buffered.count < 8_000_000 else {
                            throw self.failure("Некоректна відповідь локального рушія.")
                        }
                    }
                    guard let end = self.buffered.firstIndex(of: 10) else {
                        throw self.failure("Неповна відповідь.")
                    }
                    let message = Data(self.buffered.prefix(upTo: end))
                    self.buffered.removeSubrange(...end)
                    let response = try JSONDecoder().decode(Response.self, from: message)
                    if let error = response.error { throw self.failure(error) }
                    guard let result = response.lines, result.count == lines.count else {
                        throw self.failure("Невідповідна кількість перекладених рядків.")
                    }
                    continuation.resume(returning: result)
                } catch {
                    self.stop()
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}

private func loadRegionProfiles() -> [String: [CGRect]] {
    guard let data = UserDefaults.standard.data(forKey: "regionProfilesV49"),
          let profiles = try? JSONDecoder().decode([String: [CGRect]].self, from: data) else { return [:] }
    return profiles
}

private func windowProfileKey(_ window: SCWindow) -> String {
    let app = window.owningApplication?.bundleIdentifier ?? "unknown"
    let title = (window.title ?? "")
        .replacingOccurrences(of: #"\s+v?\d+(\.\d+)+\s*$"#, with: "", options: .regularExpression)
    return app + "|" + title
}

private let ukrainianGameGlossary: [String: String] = [
    "buy": "Купити", "sell": "Продати", "cancel": "Скасувати",
    "close": "Закрити", "next": "Далі", "back": "Назад", "ok": "Гаразд",
    "choose an answer": "Оберіть відповідь",
    "please select a deal type.": "Оберіть тип угоди.",
    "inventory": "Інвентар", "inventory items": "Предмети інвентарю",
    "item search": "Пошук предметів", "description": "Опис",
    "equipment": "Спорядження", "equip": "Екіпірувати",
    "weight": "Вага", "zeny": "Зені", "favorite": "Обране",
    "collectible": "Колекційний предмет", "quest": "Завдання",
    "reward": "Нагорода", "level": "Рівень",
    "main facilities": "Основні місця", "[ main facilities ]": "[ Основні місця ]",
    "merchants & helpers": "Торговці та помічники",
    "[ merchants & helpers ]": "[ Торговці та помічники ]",
    "remove marks from mini-map": "Прибрати позначки з мінімапи",
    "navigation services!": "Послуги навігації!",
    "sticky mucus": "Липкий слиз", "mysteriously sticky liquid.": "Дивовижно липка рідина."
]

private func isHudCounter(_ text: String) -> Bool {
    let pattern = #"(?i)^\s*(?:[0-9so]{1,4}\s*fps|fps\s*[:=]?\s*[0-9so]{1,4}|(?:hp|sp)\s*[:=]?\s*[0-9][0-9., ]*(?:[/|]\s*[0-9][0-9., ]*)?|[0-9]{1,5}\s*,\s*[0-9]{1,5})\s*$"#
    return text.range(of: pattern, options: .regularExpression) != nil
}

/// Finds large, nearly white connected panels using a tiny proxy image.
/// The returned coordinates use the same top-left origin as the manual editor.
/// No candidate means no OCR in automatic mode.
private func detectLightDialogRegions(_ frame: CGImage) -> [CGRect] {
    let width = 160
    let height = max(48, min(160, Int(Double(width) * Double(frame.height) / Double(max(1, frame.width)))))
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    let ready = pixels.withUnsafeMutableBytes { buffer -> Bool in
        guard let context = CGContext(data: buffer.baseAddress, width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
        else { return false }
        context.interpolationQuality = .low
        context.draw(frame, in: CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height)))
        return true
    }
    guard ready else { return [] }

    var mask = [Bool](repeating: false, count: width * height)
    for i in mask.indices {
        let r = Int(pixels[i * 4]), g = Int(pixels[i * 4 + 1]), b = Int(pixels[i * 4 + 2])
        mask[i] = min(r, min(g, b)) >= 220 && max(r, max(g, b)) - min(r, min(g, b)) <= 38
    }
    var candidates: [(rect: CGRect, area: Int)] = []
    var queue: [Int] = []
    queue.reserveCapacity(width * height)
    for start in mask.indices {
        guard mask[start] else { continue }
        queue.removeAll(keepingCapacity: true)
        queue.append(start)
        mask[start] = false
        var head = 0
        var minX = start % width, maxX = minX
        var minY = start / width, maxY = minY
        func enqueue(_ i: Int) {
            if mask[i] { mask[i] = false; queue.append(i) }
        }
        while head < queue.count {
            let i = queue[head]; head += 1
            let x = i % width, y = i / width
            minX = min(minX, x); maxX = max(maxX, x)
            minY = min(minY, y); maxY = max(maxY, y)
            if x > 0 { enqueue(i - 1) }
            if x + 1 < width { enqueue(i + 1) }
            if y > 0 { enqueue(i - width) }
            if y + 1 < height { enqueue(i + width) }
        }
        let w = maxX - minX + 1, h = maxY - minY + 1
        let area = w * h
        let ratio = Double(area) / Double(width * height)
        let density = Double(queue.count) / Double(area)
        let centerY = Double(minY + maxY) / (2 * Double(height))
        guard w >= 22, h >= 8, ratio >= 0.012, ratio <= 0.75,
              density >= 0.48, centerY >= 0.12, centerY <= 0.88 else { continue }
        let left = max(0, minX - 2), top = max(0, minY - 3)
        let right = min(width, maxX + 3), bottom = min(height, maxY + 3)
        candidates.append((CGRect(x: CGFloat(left) / CGFloat(width),
                                  y: CGFloat(top) / CGFloat(height),
                                  width: CGFloat(right - left) / CGFloat(width),
                                  height: CGFloat(bottom - top) / CGFloat(height)), area))
    }

    var picked: [CGRect] = []
    for candidate in candidates.sorted(by: { $0.area > $1.area }) {
        guard picked.count < 4 else { break }
        let rect = candidate.rect
        let overlaps = picked.contains { other in
            let intersection = other.intersection(rect)
            return !intersection.isNull && intersection.width * intersection.height >= rect.width * rect.height * 0.65
        }
        if !overlaps { picked.append(rect) }
    }
    return picked.sorted {
        if Int($0.minY * 12) == Int($1.minY * 12) { return $0.minX < $1.minX }
        return $0.minY < $1.minY
    }
}

/// Rectangle coordinates are normalized to the captured window (top-left origin).
private func recognizeRegions(_ frame: CGImage, areas: [CGRect], lightOnly: Bool = false) throws -> [String] {
    var lines: [String] = []
    for region in areas {
        let pixels = CGRect(x: region.minX * CGFloat(frame.width),
                            y: region.minY * CGFloat(frame.height),
                            width: region.width * CGFloat(frame.width),
                            height: region.height * CGFloat(frame.height))
            .integral.intersection(CGRect(x: 0, y: 0, width: CGFloat(frame.width), height: CGFloat(frame.height)))
        guard pixels.width >= 8, pixels.height >= 8, let crop = frame.cropping(to: pixels) else { continue }
        if lightOnly && !looksLikeLightDialog(crop) { continue }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US"]
        request.usesLanguageCorrection = true
        try VNImageRequestHandler(cgImage: crop, options: [:]).perform([request])
        lines += (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
    }
    return lines
}

/// A lightweight visual gate for GemstoneRO's white/pale NPC panels.
private func looksLikeLightDialog(_ image: CGImage) -> Bool {
    let width = 48, height = 32
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    return pixels.withUnsafeMutableBytes { buffer in
        guard let context = CGContext(data: buffer.baseAddress, width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
        else { return true }
        context.interpolationQuality = .low
        context.draw(image, in: CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height)))
        let bytes = buffer.bindMemory(to: UInt8.self)
        var pale = 0
        for i in stride(from: 0, to: bytes.count, by: 4) {
            let r = Int(bytes[i]), g = Int(bytes[i + 1]), b = Int(bytes[i + 2])
            if min(r, min(g, b)) >= 220 && max(r, max(g, b)) - min(r, min(g, b)) <= 38 {
                pale += 1
            }
        }
        return Double(pale) / Double(width * height) >= 0.48
    }
}

/// Ignore cosmetic case and spacing changes but preserve numbers and content.
private func normalizeLive(_ value: String) -> String {
    value.lowercased()
        .replacingOccurrences(of: "[[:space:]]+", with: " ", options: .regularExpression)
        .trimmingCharacters(in: .whitespacesAndNewlines)
}

/// Normalize changing numbers for comparison with the HUD, not for translation.
private func normalizeHUD(_ value: String) -> String {
    value.lowercased()
        .replacingOccurrences(of: "[0-9]+", with: "#", options: .regularExpression)
        .replacingOccurrences(of: "[[:space:]]+", with: " ", options: .regularExpression)
        .trimmingCharacters(in: .whitespacesAndNewlines)
}

private struct RegionEditor: View {
    let image: NSImage
    @Binding var regions: [CGRect]
    @Environment(\.dismiss) private var dismiss
    @State private var editedRegions: [CGRect]
    @State private var selectedIndex: Int?
    @State private var draft: CGRect?
    @State private var action: EditAction?
    @State private var forceNew = false

    init(image: NSImage, regions: Binding<[CGRect]>) {
        self.image = image
        self._regions = regions
        _editedRegions = State(initialValue: regions.wrappedValue)
        _selectedIndex = State(initialValue: regions.wrappedValue.indices.last)
    }

    private enum Handle: CaseIterable, Hashable {
        case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left

        var x: CGFloat {
            switch self {
            case .topLeft, .left, .bottomLeft: return 0
            case .top, .bottom: return 0.5
            default: return 1
            }
        }
        var y: CGFloat {
            switch self {
            case .topLeft, .top, .topRight: return 0
            case .left, .right: return 0.5
            default: return 1
            }
        }
        func point(in rect: CGRect) -> CGPoint {
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }
    }

    private enum EditAction {
        case create
        case move(Int, CGRect)
        case resize(Int, CGRect, Handle)
        case none
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Виберіть області тексту").font(.title2.bold())
            Text("Натисніть на рамку, перетягніть її або змініть розмір за білими маркерами. Для нової області тягніть мишею на вільному місці.")
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Text("Області: \(editedRegions.count)/4").font(.callout)
                ForEach(editedRegions.indices, id: \.self) { index in
                    Button(String(index + 1)) {
                        selectedIndex = index
                        forceNew = false
                    }
                    .buttonStyle(.bordered)
                    .tint(selectedIndex == index ? Color.blue : Color.secondary)
                }
                Spacer()
                Button(forceNew ? "Скасувати нову" : "Нова область", systemImage: forceNew ? "xmark" : "plus") {
                    forceNew.toggle()
                    if forceNew { selectedIndex = nil }
                }
                .buttonStyle(.bordered)
                .disabled(editedRegions.count >= 4)
            }
            GeometryReader { geo in
                let available = CGSize(width: max(1, geo.size.width - 18), height: max(1, geo.size.height - 18))
                let scale = min(available.width / max(1, image.size.width),
                                available.height / max(1, image.size.height))
                let size = CGSize(width: max(1, image.size.width * scale), height: max(1, image.size.height * scale))
                ZStack(alignment: .topLeading) {
                    Image(nsImage: image)
                        .resizable()
                        .frame(width: size.width, height: size.height)
                        .accessibilityLabel("Попередній перегляд вікна гри")
                    ForEach(editedRegions.indices, id: \.self) { index in
                        selectionBox(editedRegions[index], size: size,
                                     color: selectedIndex == index ? Color.cyan : Color.green,
                                     label: String(index + 1))
                    }
                    if let index = selectedIndex, editedRegions.indices.contains(index) {
                        let rectangle = pixelRect(editedRegions[index], size: size)
                        ForEach(Handle.allCases, id: \.self) { handle in
                            Circle()
                                .fill(Color.white)
                                .overlay { Circle().strokeBorder(Color.blue, lineWidth: 2) }
                                .frame(width: 12, height: 12)
                                .position(handle.point(in: rectangle))
                                .allowsHitTesting(false)
                        }
                    }
                    if let draft {
                        selectionBox(draft, size: size, color: .yellow, label: "")
                    }
                    Color.clear.contentShape(Rectangle())
                        .frame(width: size.width, height: size.height)
                        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local)
                            .onChanged { value in
                                updateDrag(start: value.startLocation, location: value.location, size: size)
                            }
                            .onEnded { value in
                                updateDrag(start: value.startLocation, location: value.location, size: size)
                                if case .some(.create) = action,
                                   let draft, editedRegions.count < 4,
                                   draft.width * size.width >= 12 && draft.height * size.height >= 12 {
                                    editedRegions.append(draft)
                                    selectedIndex = editedRegions.indices.last
                                    forceNew = false
                                }
                                action = nil
                                draft = nil
                            })
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
            }
            .frame(minHeight: 410, idealHeight: 490)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
            HStack {
                Button("Видалити вибрану", systemImage: "trash") {
                    guard let index = selectedIndex, editedRegions.indices.contains(index) else { return }
                    editedRegions.remove(at: index)
                    selectedIndex = editedRegions.isEmpty ? nil : min(index, editedRegions.count - 1)
                    forceNew = false
                    draft = nil
                    action = nil
                }.disabled(selectedIndex == nil)
                Button("Скинути всі") {
                    editedRegions.removeAll()
                    selectedIndex = nil
                    forceNew = false
                    action = nil
                    draft = nil
                }.disabled(editedRegions.isEmpty)
                Spacer()
                Button("Скасувати") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Готово") {
                    regions = editedRegions
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(editedRegions.isEmpty)
            }
        }
        .padding(18)
        .frame(minWidth: 760, idealWidth: 980, minHeight: 570, idealHeight: 690)
    }

    private func updateDrag(start: CGPoint, location: CGPoint, size: CGSize) {
        if action == nil {
            action = beginEdit(at: start, size: size)
        }
        guard let action else { return }
        let dx = (location.x - start.x) / max(1, size.width)
        let dy = (location.y - start.y) / max(1, size.height)
        switch action {
        case .create:
            draft = normalizedRect(from: start, to: location, size: size)
        case .move(let index, let rectangle):
            guard editedRegions.indices.contains(index) else { return }
            editedRegions[index] = CGRect(
                x: max(0, min(1 - rectangle.width, rectangle.minX + dx)),
                y: max(0, min(1 - rectangle.height, rectangle.minY + dy)),
                width: rectangle.width, height: rectangle.height)
        case .resize(let index, let rectangle, let handle):
            guard editedRegions.indices.contains(index) else { return }
            let minW = min(rectangle.width, 12 / max(1, size.width))
            let minH = min(rectangle.height, 12 / max(1, size.height))
            var left = rectangle.minX, right = rectangle.maxX
            var top = rectangle.minY, bottom = rectangle.maxY
            if handle.x == 0 { left = max(0, min(right - minW, rectangle.minX + dx)) }
            if handle.x == 1 { right = min(1, max(left + minW, rectangle.maxX + dx)) }
            if handle.y == 0 { top = max(0, min(bottom - minH, rectangle.minY + dy)) }
            if handle.y == 1 { bottom = min(1, max(top + minH, rectangle.maxY + dy)) }
            editedRegions[index] = CGRect(x: left, y: top, width: right - left, height: bottom - top)
        case .none:
            break
        }
    }

    private func beginEdit(at point: CGPoint, size: CGSize) -> EditAction {
        if forceNew && editedRegions.count < 4 { return .create }
        if let index = selectedIndex, editedRegions.indices.contains(index) {
            let rectangle = pixelRect(editedRegions[index], size: size)
            // Pick the nearest visible handle. A radius larger than the drawing is easier to grab.
            var closest: Handle?
            var best: CGFloat = 15 * 15
            for handle in Handle.allCases {
                let anchor = handle.point(in: rectangle)
                let dx = point.x - anchor.x, dy = point.y - anchor.y
                let distance = dx * dx + dy * dy
                if distance <= best { closest = handle; best = distance }
            }
            if let closest { return .resize(index, editedRegions[index], closest) }
        }
        // Prefer the already selected rectangle, then the latest overlapping rectangle.
        var order = Array(editedRegions.indices.reversed())
        if let index = selectedIndex, editedRegions.indices.contains(index) {
            order.removeAll { $0 == index }
            order.insert(index, at: 0)
        }
        for index in order {
            if pixelRect(editedRegions[index], size: size).contains(point) {
                selectedIndex = index
                return .move(index, editedRegions[index])
            }
        }
        if editedRegions.count < 4 {
            selectedIndex = nil
            return .create
        }
        return .none
    }

    private func pixelRect(_ rectangle: CGRect, size: CGSize) -> CGRect {
        CGRect(x: rectangle.minX * size.width, y: rectangle.minY * size.height,
               width: rectangle.width * size.width, height: rectangle.height * size.height)
    }

    private func normalizedRect(from a: CGPoint, to b: CGPoint, size: CGSize) -> CGRect {
        func clamp(_ v: CGFloat, limit: CGFloat) -> CGFloat { max(0, min(v, limit)) }
        let x1 = clamp(a.x, limit: size.width), x2 = clamp(b.x, limit: size.width)
        let y1 = clamp(a.y, limit: size.height), y2 = clamp(b.y, limit: size.height)
        return CGRect(x: min(x1,x2) / max(1,size.width), y: min(y1,y2) / max(1,size.height),
                      width: abs(x2-x1) / max(1,size.width), height: abs(y2-y1) / max(1,size.height))
    }

    private func selectionBox(_ rect: CGRect, size: CGSize, color: Color, label: String) -> some View {
        Rectangle()
            .fill(color.opacity(0.10))
            .overlay { Rectangle().strokeBorder(color, lineWidth: 2) }
            .overlay(alignment: .topLeading) {
                if !label.isEmpty { Text(label).font(.caption.bold()).padding(4).background(color).foregroundStyle(.black) }
            }
            .frame(width: rect.width * size.width, height: rect.height * size.height)
            .offset(x: rect.minX * size.width, y: rect.minY * size.height)
            .allowsHitTesting(false)
    }
}

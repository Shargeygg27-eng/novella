import SwiftUI
import UIKit
import Combine

struct Choice: Codable, Hashable { let text: String; let target: String }
struct StoryScene: Codable, Identifiable {
    let id: String; let art: String; let location: String; let speaker: String; let text: String
    let next: String?; let choices: [Choice]?; let chapter: Int?
    var section: Int { chapter ?? 1 }
}
struct Progress: Codable { var id: String; var trail: [String] }
@main struct GameApp: App { var body: some Scene { WindowGroup { NovelView().preferredColorScheme(.dark) } } }
private let gold = Color(red: 1, green: 0.81, blue: 0.65)
private let crimson = Color(red: 0.82, green: 0.10, blue: 0.15)
private let wine = Color(red: 0.20, green: 0.025, blue: 0.045)

struct NovelView: View {
    private let scenes: [StoryScene]
    @State private var progress = Progress(id: "start", trail: [])
    @State private var menu = true
    @State private var showHistory = false
    @State private var showSettings = false
    @State private var showChapters = false
    @State private var confirmRestart = false
    @State private var saveMessage = false
    @State private var hideUI = false
    @State private var auto = false
    @State private var skip = false
    @State private var visibleCount = Int.max
    @State private var showLibrary = false
    @State private var libraryTab = "gallery"
    @State private var gallerySelection: GallerySelection?
    @State private var chapterCard: Int?
    @State private var showEnding = false
    @State private var menuAppeared = false
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @StateObject private var audio = NovelSound()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("typing04") private var typing = true
    @AppStorage("typingSpeed04") private var typingSpeed = 46.0
    @AppStorage("camera04") private var camera = true
    @AppStorage("particles04") private var particles = true
    @AppStorage("horror04") private var horror = true
    @AppStorage("lighting04") private var lighting = true
    @AppStorage("vignette04") private var vignette = true
    @AppStorage("parallax04") private var parallax = true
    @AppStorage("highlights04") private var highlights = true
    @AppStorage("music04") private var music = true
    @AppStorage("sound04") private var sound = true
    @AppStorage("musicVolume04") private var musicVolume = 0.30
    @AppStorage("soundVolume04") private var soundVolume = 0.50
    @AppStorage("seenScenes04") private var seenRaw = ""
    @AppStorage("readScenes04") private var readRaw = ""
    @AppStorage("playSeconds04") private var playSeconds = 0
    @AppStorage("slots04") private var slotsData = Data()
    @AppStorage("novelProgress") private var stored = Data()
    @AppStorage("dialogueOpacity02") private var dialogueOpacity = 0.56
    @AppStorage("dialogueFont02") private var dialogueFont = 17.0
    @AppStorage("haptics02") private var haptics = true
    @AppStorage("motion02") private var motion = true
    @AppStorage("chapter2Unlocked02") private var chapter2Unlocked = false
    @AppStorage("chapter3Unlocked03") private var chapter3Unlocked = false
    init() {
        if let url = Bundle.main.url(forResource:"Story",withExtension:"json"), let bytes = try? Data(contentsOf:url), let s = try? JSONDecoder().decode([StoryScene].self,from:bytes) { scenes = s } else { scenes = [] }
    }
    private var current: StoryScene? { scenes.first { $0.id == progress.id } }
    private var saved: Progress? { guard let p = try? JSONDecoder().decode(Progress.self,from:stored), scenes.contains(where:{$0.id == p.id}) else {return nil}; return p }
    private var canStartChapter2: Bool { chapter2Unlocked || (saved.map { p in p.id.hasPrefix("c2_") || p.id.hasPrefix("c3_") || p.id.hasPrefix("end") } ?? false) }
    private var canStartChapter3: Bool { chapter3Unlocked || (saved.map { p in p.id.hasPrefix("c3_") || ["c2_true7","c2_trick7","c2_repair7"].contains(p.id) } ?? false) }
    private var animated: Bool { motion && !reduceMotion && !lowPower && scenePhase == .active }
    private var paused: Bool { menu || showHistory || showSettings || showChapters || showLibrary || hideUI || chapterCard != nil || showEnding || scenePhase != .active }
    private var seenIDs: Set<String> { Set(seenRaw.split(separator: "|").map(String.init)) }
    private var readIDs: Set<String> { Set(readRaw.split(separator: "|").map(String.init)) }
    private var allArtwork: Set<String> { Set(scenes.map(\.art)) }
    private var openedArtwork: [String] {
        let seen = seenIDs
        var used = Set<String>()
        return scenes.filter { seen.contains($0.id) && used.insert($0.art).inserted }.map(\.art)
    }
    private var endings: [StoryScene] { scenes.filter { $0.next == nil && ($0.choices?.isEmpty ?? true) } }
    private var foundEndings: Int { endings.filter { seenIDs.contains($0.id) }.count }
    private var slots: [String: Progress] { (try? JSONDecoder().decode([String: Progress].self, from: slotsData)) ?? [:] }
    private func markSeen(_ id: String) {
        var ids = seenIDs
        if ids.insert(id).inserted { seenRaw = ids.sorted().joined(separator: "|") }
    }
    private func markRead(_ id: String) {
        var ids = readIDs
        if ids.insert(id).inserted { readRaw = ids.sorted().joined(separator: "|") }
    }
    private func migrateProgress() {
        guard let old = saved else { return }
        let valid = Set(scenes.map(\.id))
        let trail = old.trail.filter { valid.contains($0) }
        seenRaw = seenIDs.union(trail + [old.id]).sorted().joined(separator: "|")
        readRaw = readIDs.union(trail).sorted().joined(separator: "|")
    }
    private func persist(feedback: Bool = false) {
        if let data = try? JSONEncoder().encode(progress) { stored = data }
        if !menu { markSeen(progress.id) }
        if (current?.section ?? 1) >= 2 { chapter2Unlocked = true }
        if (current?.section ?? 1) >= 3 { chapter3Unlocked = true }
        if feedback {
            saveMessage = true
            if haptics { UINotificationFeedbackGenerator().notificationOccurred(.success) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { saveMessage = false }
        }
    }
    private func syncAudio() {
        if scenePhase != .active { audio.stop(); return }
        audio.music(menu ? .menu : SceneMood.forScene(current), volume: musicVolume, enabled: music)
    }
    private func cue(_ cue: NovelAudioCue) {
        guard !skip && scenePhase == .active else { return }
        audio.play(cue, volume: soundVolume, enabled: sound)
    }
    private func prefetch() {
        let index = Dictionary(uniqueKeysWithValues: scenes.map { ($0.id, $0) })
        guard let current = current else { return }
        var frontier = (current.choices ?? []).map(\.target)
        if let n = current.next { frontier.append(n) }
        var names = [current.art]
        for id in frontier {
            if let next = index[id] {
                names.append(next.art)
                if let following = next.next, let after = index[following] { names.append(after.art) }
            }
        }
        ArtStore.shared.prefetch(names)
    }
    private func refreshScene(previous: StoryScene? = nil) {
        guard let next = current else { return }
        markSeen(next.id); prefetch()
        if !skip { syncAudio() }
        if previous?.art != next.art && !skip {
            let name = next.art
            if name.contains("bell") { cue(.bell) }
            else if name.contains("door") || name.contains("threshold") { cue(.door) }
            else if name.contains("run") || name.contains("stair") { cue(.steps) }
            else if SceneMood.forScene(next) == .cold { cue(.wind) }
            else if SceneMood.forScene(next).dramatic { cue(.tension) }
        }
    }
    private func begin(_ id: String, resume: Bool = false) {
        progress = resume ? (saved ?? Progress(id: "start", trail: [])) : Progress(id: id, trail: [])
        menu = false; hideUI = false; auto = false; skip = false; showEnding = false
        visibleCount = typing ? 0 : Int.max
        chapterCard = resume ? nil : current?.section
        persist(); refreshScene()
    }
    private func move(_ target: String) {
        guard scenes.contains(where: { $0.id == target }) else { return }
        let old = progress.id
        let previous = current
        markRead(old)
        if previous?.choices?.isEmpty == false { cue(.choice) } else { cue(.tap) }
        withAnimation(animated ? .easeInOut(duration: 0.45) : nil) {
            progress.trail.append(old); progress.id = target
        }
        visibleCount = typing && !skip ? 0 : Int.max
        if previous?.section != current?.section {
            skip = false; auto = false; chapterCard = current?.section
        }
        if haptics && !skip {
            UIImpactFeedbackGenerator(style: SceneMood.forScene(current).dramatic && previous?.art != current?.art ? .rigid : .soft).impactOccurred()
        }
        persist(); refreshScene(previous: previous)
    }
    private func advance() {
        guard chapterCard == nil, !showEnding, let scene = current, scene.choices?.isEmpty != false else { return }
        if visibleCount < scene.text.count { visibleCount = Int.max; return }
        if let next = scene.next { move(next) }
        else {
            auto = false; skip = false; markRead(scene.id); persist(); cue(.ending)
            withAnimation(animated ? .easeInOut(duration: 0.5) : nil) { showEnding = true }
        }
    }
    private func back() {
        guard let prev = progress.trail.popLast() else { return }
        auto = false; skip = false; showEnding = false; chapterCard = nil
        withAnimation(animated ? .easeInOut(duration: 0.25) : nil) { progress.id = prev }
        visibleCount = Int.max; persist(); refreshScene()
    }
    private func menuAction() {
        persist(); auto = false; skip = false; hideUI = false; showEnding = false; chapterCard = nil
        withAnimation(animated ? .easeInOut(duration: 0.25) : nil) { menu = true }
        syncAudio()
    }
    private func openLibrary(_ tab: String = "gallery") {
        auto = false; skip = false; libraryTab = tab; showLibrary = true
    }
    private func storeSlot(_ key: String) {
        guard let value = menu ? saved : Optional(progress) else { return }
        var values = slots; values[key] = value
        if let data = try? JSONEncoder().encode(values) { slotsData = data }
        cue(.choice)
        if haptics { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    }
    private func loadSlot(_ key: String) {
        guard let p = slots[key], scenes.contains(where: { $0.id == p.id }) else { return }
        progress = p; menu = false; showLibrary = false; hideUI = false
        skip = false; auto = false; showEnding = false; chapterCard = nil; visibleCount = Int.max
        persist(); refreshScene()
    }
    private func revealText() async {
        guard let scene = current, !menu, typing, !skip else { visibleCount = Int.max; return }
        if visibleCount == Int.max { return }
        let total = scene.text.count
        while visibleCount < total && !Task.isCancelled {
            try? await Task.sleep(nanoseconds: UInt64(1_000_000_000 / max(20, typingSpeed)))
            if Task.isCancelled || progress.id != scene.id || visibleCount == Int.max { return }
            visibleCount = min(total, visibleCount + 1)
        }
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.ignoresSafeArea()
                if menu { menuBackground; menuContent(size:geo.size) }
                else if let scene = current {
                    sceneBackground(scene.art)
                    if hideUI {
                        Color.clear.contentShape(Rectangle()).onTapGesture { hideUI = false }
                        VStack { Spacer(); Text("Коснитесь экрана, чтобы вернуть диалог").font(.caption).foregroundStyle(gold.opacity(0.7)).padding(.bottom,5) }.allowsHitTesting(false)
                    } else { gameContent(scene,size:geo.size) }
                } else { Text("Не удалось загрузить историю").foregroundStyle(gold) }
                if let chapter = chapterCard, !menu { chapterOverlay(chapter).zIndex(3) }
                if showEnding, let scene = current, !menu { endingOverlay(scene).zIndex(4) }
                if saveMessage { VStack { Text("✦  Прогресс сохранён").font(.system(size:14,weight:.medium,design:.serif)).foregroundStyle(gold).padding(.horizontal,18).padding(.vertical,8).background(wine,in:Capsule()); Spacer() }.padding(.top,43).allowsHitTesting(false) }
            }
            .frame(width:geo.size.width,height:geo.size.height)
        }
        .statusBarHidden(true)
        .sheet(isPresented: $showHistory) { historySheet }
        .sheet(isPresented: $showSettings) { settingsSheet }
        .sheet(isPresented: $showChapters) { chaptersSheet }
        .sheet(isPresented: $showLibrary) { librarySheet }
        .confirmationDialog("Начать заново? Текущее автосохранение будет заменено. Ручные слоты останутся.", isPresented: $confirmRestart, titleVisibility: .visible) {
            Button("Новая игра", role: .destructive) { begin("start") }
            Button("Отмена", role: .cancel) {}
        }
        .onAppear { migrateProgress(); ArtStore.shared.prefetch(["cover_clean"]); syncAudio() }
        .onReceive(Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()) { _ in
            let power = ProcessInfo.processInfo.isLowPowerModeEnabled
            if power != lowPower { lowPower = power }
            if !paused { playSeconds += 1 }
            guard auto, !paused, let scene = current, scene.choices?.isEmpty != false else { return }
            autoTick(scene: scene)
        }
        .onReceive(Timer.publish(every: 0.35, on: .main, in: .common).autoconnect()) { _ in
            guard skip, !paused, let scene = current else { return }
            guard readIDs.contains(scene.id), scene.choices?.isEmpty != false, scene.next != nil else { skip = false; return }
            visibleCount = Int.max; advance()
        }
        .task(id: "\(progress.id)-\(typing)-\(skip)-\(menu)") { await revealText() }
        .onChange(of: progress.id) { _ in autoElapsed = 0 }
        .onChange(of: menu) { _ in syncAudio() }
        .onChange(of: skip) { active in if active { auto = false; visibleCount = Int.max } else { syncAudio() } }
        .onChange(of: music) { _ in syncAudio() }
        .onChange(of: musicVolume) { _ in syncAudio() }
        .onChange(of: scenePhase) { phase in if phase != .active { audio.stop(); if !menu { persist() } } else { syncAudio() } }
    }
    @State private var autoElapsed = 0
    private func autoTick(scene: StoryScene) {
        guard visibleCount >= scene.text.count else { autoElapsed = 0; return }
        autoElapsed += 1
        let secs = max(3, Int(Double(scene.text.count) / 22.0))
        if autoElapsed >= secs { autoElapsed = 0; advance() }
    }

    private var menuBackground: some View {
        PolishedBackdrop(name: "cover_clean", mood: .menu, isMenu: true,
                         animated: animated, camera: false, particles: particles,
                         lighting: lighting, horror: false, parallax: parallax, vignette: vignette)
    }
    private func menuContent(size: CGSize) -> some View {
        let h = max(165, size.height - 12)
        let column = max(150, min(310, size.width * 0.44))
        let margin = max(8, min(22, size.width * 0.024))
        let gap = max(3, min(7, h * 0.018))
        let titleHeight = max(42, min(76, h * 0.23))
        let labelHeight = max(9, min(13, h * 0.04))
        let footerHeight: CGFloat = 12
        let rowHeight = max(22, min(36, (h - titleHeight - labelHeight - footerHeight - gap * 7 - 6) / 5))
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: gap) {
                Text("ТЁМНАЯ РОМАНТИКА / ВИЗУАЛЬНАЯ НОВЕЛЛА")
                    .font(.system(size: max(7, min(10, h * 0.028)), weight: .semibold, design: .monospaced))
                    .tracking(0.35).foregroundStyle(gold.opacity(0.75))
                    .lineLimit(1).minimumScaleFactor(0.65).frame(height: labelHeight)
                VStack(alignment: .leading, spacing: -2) {
                    Text("Жанна и").font(.system(size: titleHeight * 0.43, weight: .semibold, design: .serif)).italic().foregroundStyle(gold)
                    Text("Шарлей").font(.system(size: titleHeight * 0.54, weight: .heavy, design: .serif)).italic().foregroundStyle(crimson).shadow(color: crimson.opacity(0.3), radius: 8)
                }.lineLimit(1).minimumScaleFactor(0.7).frame(height: titleHeight, alignment: .leading)
                CompactMenuButton(title: "Начать", symbol: "play.fill", height: rowHeight) { if saved != nil { confirmRestart = true } else { begin("start") } }
                CompactMenuButton(title: "Продолжить", symbol: "bookmark", height: rowHeight) { begin("start", resume: true) }.disabled(saved == nil).opacity(saved == nil ? 0.4 : 1)
                CompactMenuButton(title: "Главы", symbol: "book.closed", height: rowHeight) { showChapters = true }
                CompactMenuButton(title: "Коллекция", symbol: "photo.on.rectangle.angled", height: rowHeight) { openLibrary() }
                CompactMenuButton(title: "Настройки", symbol: "gearshape", height: rowHeight) { showSettings = true }
                Text("v0.4  •  Три главы  •  Три финала")
                    .font(.system(size: 10, design: .serif)).foregroundStyle(gold.opacity(0.7))
                    .lineLimit(1).minimumScaleFactor(0.7).frame(height: footerHeight)
            }.frame(width: column, alignment: .leading).padding(.leading, margin)
                .opacity(menuAppeared || !animated ? 1 : 0)
                .offset(y: menuAppeared || !animated ? 0 : 7)
                .onAppear {
                    menuAppeared = false
                    withAnimation(animated ? .easeOut(duration: 0.5) : nil) { menuAppeared = true }
                }
            Spacer(minLength: 0)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).padding(.vertical, 4)
    }
    private func sceneBackground(_ name: String) -> some View {
        PolishedBackdrop(name: name, mood: SceneMood.forScene(current), isMenu: false,
                         animated: animated && !hideUI, camera: camera,
                         particles: particles && !hideUI, lighting: lighting && !hideUI,
                         horror: horror, parallax: false, vignette: vignette && !hideUI)
            .id(name).transition(.opacity)
    }
    private func gameContent(_ s:StoryScene,size:CGSize) -> some View {
        VStack(spacing:4) {
            HStack(spacing:7) {
                HStack(spacing:7) { Text("◇").foregroundStyle(crimson); Text("Глава \(s.section)").fontWeight(.semibold); Text("•").foregroundStyle(crimson); Text(s.location).lineLimit(1).minimumScaleFactor(0.7) }.font(.system(size:12,weight:.medium,design:.serif)).foregroundStyle(gold).padding(.horizontal,12).padding(.vertical,8).background(.black.opacity(0.46),in:Capsule()).overlay(Capsule().stroke(crimson.opacity(0.6),lineWidth:0.8))
                Spacer(minLength:0)
                ToolItem(symbol:"arrow.uturn.backward",label:"Назад",action:back).disabled(progress.trail.isEmpty).opacity(progress.trail.isEmpty ? 0.35:1)
                ToolItem(symbol:auto ? "pause.fill":"play.fill",label:auto ? "Остановить авточтение":"Авточтение") { skip=false; auto.toggle(); autoElapsed=0 }
                ToolItem(symbol:"book",label:"История") { showHistory=true; auto=false; skip=false }
                ToolItem(symbol:skip ? "stop.fill" : "forward.end.fill",label:"Пропустить прочитанное") {
                    skip.toggle(); auto = false
                }
                ToolItem(symbol:"bookmark",label:"Сохранения") { persist(feedback:true); openLibrary("slots") }
                ToolItem(symbol:"eye.slash",label:"Скрыть интерфейс") { hideUI=true; auto=false; skip=false }
                ToolItem(symbol:"gearshape",label:"Настройки") { showSettings=true; auto=false; skip=false }
                ToolItem(symbol:"house",label:"Главное меню",action:menuAction)
            }.padding(.horizontal, max(8,min(16,size.width*0.018))).padding(.top,4)
            Spacer(minLength:0)
            if let choices=s.choices, !choices.isEmpty {
                VStack(spacing:5) {
                    ForEach(choices,id:\.self) { choice in Button { auto=false;skip=false;move(choice.target) } label: { HStack { Text("◇").foregroundStyle(crimson); Text(choice.text).lineLimit(2); Spacer(); Image(systemName:"chevron.right").font(.caption2) }.frame(maxWidth:.infinity,alignment:.leading) }.buttonStyle(OrnateButton(compact:true)) }
                }.frame(maxWidth:min(490,size.width*0.78)).padding(.horizontal,16).padding(.bottom,2)
            }
            dialogue(s,size:size)
        }.padding(.bottom,5)
    }
    private func dialogue(_ s:StoryScene,size:CGSize) -> some View {
        let width = max(160, size.width - 92)
        let estimated = ceil(CGFloat(s.text.count) * CGFloat(dialogueFont) * 0.53 / width)
        let lines = max(2, estimated + 1)
        let limit = size.height * (s.choices?.isEmpty == false ? 0.21 : 0.36)
        let textHeight = max(34, min(limit, lines * CGFloat(dialogueFont + 5)))
        return VStack(alignment:.leading,spacing:0) {
            HStack {
                HStack(spacing:7) { Text("◇").font(.caption2); Text(s.speaker).font(.system(size:17,weight:.semibold,design:.serif)).italic(); Text("◇").font(.caption2) }.foregroundStyle(speakerTint(s.speaker)).padding(.horizontal,18).padding(.vertical,6).background(LinearGradient(colors:[wine,Color.black.opacity(0.7)],startPoint:.leading,endPoint:.trailing),in:Capsule()).overlay(Capsule().stroke(crimson,lineWidth:0.8)).shadow(color:crimson.opacity(0.35),radius:5).id(s.speaker).transition(.opacity).animation(animated ? .easeInOut(duration:0.24) : nil,value:s.speaker)
                Spacer()
                if s.choices?.isEmpty != false { Text(skip ? "ПРОПУСК ПРОЧИТАННОГО" : (s.next == nil ? "ФИНАЛ" : (visibleCount < s.text.count ? "КОСНИТЕСЬ ДЛЯ ПОКАЗА ТЕКСТА" : "КОСНИТЕСЬ, ЧТОБЫ ПРОДОЛЖИТЬ"))).font(.system(size:8,weight:.medium,design:.monospaced)).tracking(0.5).foregroundStyle(gold.opacity(0.7)) }
            }.padding(.horizontal,19).padding(.bottom,-1).zIndex(1)
            HStack(alignment:.bottom,spacing:10) {
                ScrollView(showsIndicators:false) { styledDialogue(String(s.text.prefix(visibleCount))).font(.system(size:dialogueFont,weight:.regular,design:.serif)).foregroundStyle(Color(red:1,green:0.92,blue:0.82)).lineSpacing(3).frame(maxWidth:.infinity,alignment:.leading).fixedSize(horizontal:false,vertical:true) }.frame(height:textHeight)
                if s.choices?.isEmpty != false { Image(systemName:s.next == nil ? "house.fill":"chevron.down").font(.system(size:17,weight:.semibold)).foregroundStyle(gold).shadow(color:crimson,radius:5).padding(.bottom,1).accessibilityHidden(true) }
            }.padding(.horizontal, max(12,min(22,size.width*0.028))).padding(.vertical,size.height < 340 ? 8 : 13)
                .frame(maxWidth:.infinity,alignment:.leading)
                .background {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16).fill(.ultraThinMaterial).opacity(0.15)
                        RoundedRectangle(cornerRadius: 16).fill(LinearGradient(colors: [wine.opacity(dialogueOpacity), Color.black.opacity(min(0.95, dialogueOpacity + 0.10))], startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
                }
                .overlay(RoundedRectangle(cornerRadius:16).stroke(LinearGradient(colors:[crimson,gold.opacity(0.64),crimson.opacity(0.82)],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:1))
                .overlay(alignment:.bottom) { Text("◇").font(.system(size:12)).foregroundStyle(gold).offset(y:6) }
                .shadow(color:.black.opacity(0.42),radius:8,y:4)
                .contentShape(Rectangle()).onTapGesture { if visibleCount < s.text.count { visibleCount = Int.max } else { advance() } }
                .accessibilityAddTraits(s.choices?.isEmpty == false ? [] : .isButton)
        }.padding(.horizontal,12).padding(.bottom,4)
    }
    private var historySheet:some View {
        NavigationStack { ScrollView { LazyVStack(alignment:.leading,spacing:15) { ForEach(Array((progress.trail+[progress.id]).enumerated()),id:\.offset) { entry in if let s=scenes.first(where:{$0.id==entry.element}) { VStack(alignment:.leading,spacing:4) { Text(s.speaker).font(.system(.headline,design:.serif)).foregroundStyle(gold); Text(s.text).font(.body).foregroundStyle(.white.opacity(0.9)); Divider() } } } }.padding(20) }.background(wine.opacity(0.4)).navigationTitle("История диалогов").toolbar { ToolbarItem(placement:.confirmationAction) { Button("Закрыть") { showHistory=false }.foregroundStyle(gold) } } }
    }
    private func speakerTint(_ name: String) -> Color {
        switch name {
        case "Жанна": return Color(red: 1, green: 0.68, blue: 0.72)
        case "Шарлей": return Color(red: 1, green: 0.78, blue: 0.55)
        case "Аня": return Color(red: 0.85, green: 0.75, blue: 0.97)
        case "Рома": return Color(red: 0.65, green: 0.85, blue: 0.91)
        case "Двойник": return Color(red: 1, green: 0.44, blue: 0.44)
        default: return gold
        }
    }
    private func styledDialogue(_ text: String) -> Text {
        guard highlights else { return Text(text) }
        for word in ["НЕ ОГЛЯДЫВАЙСЯ", "ПРОДОЛЖЕНИЕ СЛЕДУЕТ", "ФИНАЛ:", "двойник", "колокольчик", "бежим", "никогда"] {
            if let r = text.range(of: word, options: .caseInsensitive) {
                return Text(String(text[..<r.lowerBound])) + Text(String(text[r])).foregroundColor(gold).bold() + Text(String(text[r.upperBound...]))
            }
        }
        return Text(text)
    }
    private func chapterTitle(_ chapter: Int) -> String {
        switch chapter { case 1: return "Любовь до первого удара"; case 2: return "Микроволновая месть"; default: return "Новогодний маскарад" }
    }
    private func chapterOverlay(_ chapter: Int) -> some View {
        VStack(spacing: 12) {
            Text("ГЛАВА \(chapter)").font(.system(size: 12, weight: .medium, design: .monospaced)).tracking(3).foregroundStyle(gold)
            Text(chapterTitle(chapter)).font(.system(size: 30, weight: .semibold, design: .serif)).italic().foregroundStyle(gold).multilineTextAlignment(.center).minimumScaleFactor(0.6)
            Text("◇ ───── ◇ ───── ◇").foregroundStyle(crimson)
            Button("Продолжить") { withAnimation(animated ? .easeOut(duration: 0.3) : nil) { chapterCard = nil }; cue(.tap) }.buttonStyle(OrnateButton(compact: true))
        }.padding(20).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.black.opacity(0.89)).transition(.opacity)
    }
    private func endingOverlay(_ scene: StoryScene) -> some View {
        let name = scene.text.components(separatedBy: "«").dropFirst().first?.components(separatedBy: "»").first ?? "Финал"
        return VStack(spacing: 10) {
            Text("ИСТОРИЯ ЗАВЕРШЕНА").font(.system(size: 11, weight: .medium, design: .monospaced)).tracking(3).foregroundStyle(gold)
            Text(name).font(.system(size: 34, weight: .heavy, design: .serif)).italic().foregroundStyle(gold).minimumScaleFactor(0.6)
            Text("Открыто концовок: \(foundEndings) / \(endings.count)").font(.system(.subheadline, design: .serif)).foregroundStyle(gold.opacity(0.8))
            HStack(spacing: 12) {
                Button("Коллекция") { openLibrary("stats") }.buttonStyle(OrnateButton(compact: true))
                Button("В меню", action: menuAction).buttonStyle(OrnateButton(compact: true))
            }.padding(.top, 8)
            Text("ЖАННА И ШАРЛЕЙ  •  v0.4").font(.caption2).tracking(2).foregroundStyle(gold.opacity(0.55))
        }.padding(20).frame(maxWidth: .infinity, maxHeight: .infinity).background(.black.opacity(0.87)).transition(.opacity)
    }
    private var librarySheet: some View {
        NavigationStack {
            VStack(spacing: 8) {
                Picker("Раздел", selection: $libraryTab) {
                    Text("Галерея").tag("gallery")
                    Text("Сохранения").tag("slots")
                    Text("Статистика").tag("stats")
                }.pickerStyle(.segmented).padding(.horizontal, 16)
                ScrollView {
                    if libraryTab == "gallery" {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Открыто \(openedArtwork.count) из \(allArtwork.count) иллюстраций").font(.headline).foregroundStyle(gold)
                            if openedArtwork.isEmpty {
                                Text("Иллюстрации открываются по мере прохождения.").foregroundStyle(.secondary)
                            }
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                                ForEach(openedArtwork, id: \.self) { name in
                                    Button {
                                        gallerySelection = GallerySelection(id: name, title: scenes.first(where: { $0.art == name })?.location ?? "")
                                    } label: {
                                        CachedArt(name: name).scaledToFit().frame(maxWidth: .infinity)
                                            .background(.black).clipShape(RoundedRectangle(cornerRadius: 9))
                                            .overlay(RoundedRectangle(cornerRadius: 9).stroke(crimson.opacity(0.55), lineWidth: 0.7))
                                    }.buttonStyle(.plain)
                                }
                            }
                        }.padding(16)
                    } else if libraryTab == "slots" {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Автосохранение остаётся отдельным.").font(.caption).foregroundStyle(gold.opacity(0.8))
                            ForEach(1...3, id: \.self) { i in
                                let key = String(i)
                                let entry = slots[key]
                                let scene = scenes.first { $0.id == entry?.id }
                                HStack(spacing: 12) {
                                    if let scene = scene { CachedArt(name: scene.art).scaledToFit().frame(width: 92, height: 55).clipped() }
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("Слот \(i)").font(.headline).foregroundStyle(gold)
                                        Text(scene.map { "Глава \($0.section) • \($0.location)" } ?? "Пусто").font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                    }
                                    Spacer(minLength: 4)
                                    Button(entry == nil ? "Сохранить" : "Перезаписать") { storeSlot(key) }.buttonStyle(.bordered).tint(crimson).disabled(menu && saved == nil)
                                    Button("Загрузить") { loadSlot(key) }.buttonStyle(.bordered).tint(gold).disabled(scene == nil)
                                }.padding(10).background(wine.opacity(0.7), in: RoundedRectangle(cornerRadius: 12))
                            }
                        }.padding(16)
                    } else { statisticsContent.padding(16) }
                }
            }.navigationTitle("Коллекция").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Закрыть") { showLibrary = false }.foregroundStyle(gold) } }
                .fullScreenCover(item: $gallerySelection) { item in
                    ZStack(alignment: .topTrailing) {
                        Color.black.ignoresSafeArea()
                        CachedArt(name: item.id).scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity)
                        Button { gallerySelection = nil } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 30)).foregroundStyle(gold).padding(14).background(.black.opacity(0.4), in: Circle()) }.buttonStyle(.plain).accessibilityLabel("Закрыть иллюстрацию")
                    }
                }
        }
    }
    private var statisticsContent: some View {
        let seen = seenIDs.intersection(Set(scenes.map(\.id))).count
        let pct = scenes.isEmpty ? 0 : Int(Double(seen) / Double(scenes.count) * 100)
        let awards: [(String, String, Bool)] = [
            ("Начало истории", "book.fill", seen > 0),
            ("Микроволновая месть", "flame", canStartChapter2),
            ("Новогодний маскарад", "sparkles", canStartChapter3),
            ("Коллекционер", "photo.on.rectangle", openedArtwork.count >= 20),
            ("Первый финал", "flag.checkered", foundEndings > 0),
            ("Все концовки", "crown", !endings.isEmpty && foundEndings == endings.count),
            ("Полная галерея", "photo.stack", !allArtwork.isEmpty && openedArtwork.count == allArtwork.count),
            ("Пятнадцать минут", "clock", playSeconds >= 900)
        ]
        return VStack(alignment: .leading, spacing: 12) {
            Text("Пройдено \(pct)% • \(seen)/\(scenes.count) сюжетных блоков").font(.headline).foregroundStyle(gold)
            ProgressView(value: Double(seen), total: Double(max(1, scenes.count))).tint(crimson)
            Text("Иллюстрации: \(openedArtwork.count)/\(allArtwork.count)   •   Финалы: \(foundEndings)/\(endings.count)").font(.subheadline)
            Text("Игровое время с v0.4: \(playSeconds / 3600) ч \(playSeconds / 60 % 60) мин").font(.subheadline)
            Divider()
            Text("Достижения").font(.headline).foregroundStyle(gold)
            ForEach(awards.indices, id: \.self) { index in
                let award = awards[index]
                HStack { Image(systemName: award.2 ? award.1 : "lock").frame(width: 26).foregroundStyle(award.2 ? gold : .gray); Text(award.0); Spacer(); Image(systemName: award.2 ? "checkmark.circle.fill" : "circle").foregroundStyle(award.2 ? gold : .gray) }.padding(.vertical, 4)
            }
        }
    }
    private var settingsSheet: some View {
        NavigationStack {
            Form {
                Section("Диалоги") {
                    VStack(alignment: .leading) { Text("Прозрачность окна"); Slider(value: $dialogueOpacity, in: 0.35...0.85).tint(crimson) }
                    VStack(alignment: .leading) { Text("Размер текста: \(Int(dialogueFont))"); Slider(value: $dialogueFont, in: 14...21, step: 1).tint(crimson) }
                    Toggle("Печатание текста", isOn: $typing)
                    if typing { VStack(alignment: .leading) { Text("Скорость: \(Int(typingSpeed)) символов/сек"); Slider(value: $typingSpeed, in: 20...90, step: 2).tint(crimson) } }
                    Toggle("Акценты в диалогах", isOn: $highlights)
                }
                Section("Визуальные эффекты") {
                    Toggle("Анимации и переходы", isOn: $motion)
                    Toggle("Медленное движение камеры", isOn: $camera)
                    Toggle("Атмосферные частицы", isOn: $particles)
                    Toggle("Лёгкая тряска в хоррор-сценах", isOn: $horror)
                    Toggle("Освещение и воспоминания", isOn: $lighting)
                    Toggle("Виньетка", isOn: $vignette)
                    Toggle("Параллакс меню", isOn: $parallax)
                    Text("Движение автоматически отключается при энергосбережении и системном уменьшении движения. Безопасные мягкие эффекты без резких вспышек.").font(.caption).foregroundStyle(.secondary)
                }.tint(crimson)
                Section("Звук") {
                    Toggle("Атмосферная музыка", isOn: $music)
                    if music { Slider(value: $musicVolume, in: 0...1).tint(crimson) }
                    Toggle("Звуки событий и интерфейса", isOn: $sound)
                    if sound { Slider(value: $soundVolume, in: 0...1).tint(crimson) }
                    Toggle("Динамическая вибрация", isOn: $haptics)
                }.tint(crimson)
                Section {
                    Button("Вернуть настройки по умолчанию") {
                        dialogueOpacity = 0.56; dialogueFont = 17; motion = true; haptics = true; typing = true; typingSpeed = 46
                        camera = true; particles = true; horror = true; lighting = true; vignette = true; parallax = true; highlights = true
                        music = true; sound = true; musicVolume = 0.30; soundVolume = 0.50
                    }.foregroundStyle(gold)
                }
            }.navigationTitle("Настройки").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { showSettings = false }.foregroundStyle(gold) } }
        }
    }
    private var chaptersSheet:some View {
        NavigationStack {
            ScrollView {
                VStack(spacing:12) {
                    MenuItem(title:"1. Любовь до первого удара",symbol:"book") { showChapters=false;begin("start") }
                    MenuItem(title:"2. Микроволновая месть",symbol:canStartChapter2 ? "flame":"lock") { showChapters=false;begin("c2_start") }.disabled(!canStartChapter2).opacity(canStartChapter2 ? 1:0.4)
                    MenuItem(title:"3. Новогодний маскарад",symbol:canStartChapter3 ? "sparkles":"lock") { showChapters=false;begin("c3_start") }.disabled(!canStartChapter3).opacity(canStartChapter3 ? 1:0.4)
                    Text("Новые главы открываются по мере прохождения истории.").foregroundStyle(gold.opacity(0.7)).font(.caption)
                }.padding(20)
            }.navigationTitle("Главы").toolbar { ToolbarItem(placement:.confirmationAction) { Button("Закрыть") { showChapters=false }.foregroundStyle(gold) } }
        }
    }

}
struct MenuItem:View { let title:String; let symbol:String; var compact:Bool = false; let action:()->Void; var body:some View { Button(action:action) { HStack(spacing:12) { Image(systemName:symbol).frame(width:21); Text(title).lineLimit(2).minimumScaleFactor(0.8); Spacer(minLength:0) }.frame(maxWidth:.infinity,alignment:.leading) }.buttonStyle(OrnateButton(compact:compact)) } }
struct ToolItem:View { let symbol:String; let label:String; let action:()->Void; var body:some View { Button(action:action) { Image(systemName:symbol).font(.system(size:14,weight:.semibold)).foregroundStyle(gold).frame(width:32,height:29).background(wine.opacity(0.65),in:RoundedRectangle(cornerRadius:9)).overlay(RoundedRectangle(cornerRadius:9).stroke(crimson.opacity(0.72),lineWidth:0.8)) }.buttonStyle(.plain).accessibilityLabel(label) } }
struct OrnateButton:ButtonStyle { let compact:Bool; func makeBody(configuration:Configuration)->some View { configuration.label.font(.system(size:compact ? 14:17,weight:.medium,design:.serif)).foregroundStyle(gold).padding(.horizontal,16).padding(.vertical,compact ? 7:9).background(LinearGradient(colors:[crimson.opacity(configuration.isPressed ? 0.74:0.23),wine.opacity(0.90)],startPoint:.top,endPoint:.bottom),in:RoundedRectangle(cornerRadius:12)).overlay(RoundedRectangle(cornerRadius:12).stroke(LinearGradient(colors:[crimson,gold.opacity(0.66),crimson],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:0.85)).shadow(color:crimson.opacity(configuration.isPressed ? 0.45:0.13),radius:6).scaleEffect(configuration.isPressed ? 0.98:1).animation(.easeOut(duration:0.14),value:configuration.isPressed) } }

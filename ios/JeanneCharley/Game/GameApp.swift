import SwiftUI
import Combine
import UIKit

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
    private let portraits = ["jeanne", "charley", "anya", "roma"]
    @State private var progress = Progress(id: "start", trail: [])
    @State private var menu = true
    @State private var showHistory = false
    @State private var showSettings = false
    @State private var showChapters = false
    @State private var confirmRestart = false
    @State private var saveMessage = false
    @State private var hideUI = false
    @State private var auto = false
    @AppStorage("novelProgress") private var stored = Data()
    @AppStorage("dialogueOpacity02") private var dialogueOpacity = 0.56
    @AppStorage("dialogueFont02") private var dialogueFont = 17.0
    @AppStorage("haptics02") private var haptics = true
    @AppStorage("motion02") private var motion = true
    @AppStorage("chapter2Unlocked02") private var chapter2Unlocked = false
    init() {
        if let url = Bundle.main.url(forResource:"Story",withExtension:"json"), let bytes = try? Data(contentsOf:url), let s = try? JSONDecoder().decode([StoryScene].self,from:bytes) { scenes = s } else { scenes = [] }
    }
    private var current: StoryScene? { scenes.first { $0.id == progress.id } }
    private var saved: Progress? { guard let p = try? JSONDecoder().decode(Progress.self,from:stored), scenes.contains(where:{$0.id == p.id}) else {return nil}; return p }
    private var canStartChapter2: Bool { chapter2Unlocked || (saved.map { p in p.id.hasPrefix("c2_") || p.id.hasPrefix("end") } ?? false) }
    private func persist(feedback: Bool = false) {
        if let data = try? JSONEncoder().encode(progress) { stored = data }
        if current?.section == 2 { chapter2Unlocked = true }
        if feedback { saveMessage = true; if haptics { UINotificationFeedbackGenerator().notificationOccurred(.success) }; DispatchQueue.main.asyncAfter(deadline:.now()+1.5) { saveMessage = false } }
    }
    private func begin(_ id: String, resume: Bool = false) {
        progress = resume ? (saved ?? Progress(id:"start",trail:[])) : Progress(id:id,trail:[])
        menu = false; hideUI = false; auto = false; persist()
    }
    private func move(_ target: String) {
        guard scenes.contains(where:{$0.id == target}) else { return }
        let old = progress.id
        withAnimation(motion ? .easeInOut(duration:0.32) : nil) { progress.trail.append(old); progress.id = target }
        if haptics { UIImpactFeedbackGenerator(style:.soft).impactOccurred() }; persist()
    }
    private func advance() { guard let scene = current, scene.choices?.isEmpty != false else { return }; if let next = scene.next { move(next) } else { auto = false; persist(); withAnimation(.easeInOut(duration:0.3)) { menu = true } } }
    private func back() { guard let prev = progress.trail.popLast() else { return }; auto = false; withAnimation(.easeInOut(duration:0.2)) { progress.id = prev }; persist() }
    private func menuAction() { persist(); auto = false; hideUI = false; withAnimation(.easeInOut(duration:0.25)) { menu = true } }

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
                if saveMessage { VStack { Text("✦  Прогресс сохранён").font(.system(size:14,weight:.medium,design:.serif)).foregroundStyle(gold).padding(.horizontal,18).padding(.vertical,8).background(wine,in:Capsule()); Spacer() }.padding(.top,43).allowsHitTesting(false) }
            }
            .frame(width:geo.size.width,height:geo.size.height)
        }
        .statusBarHidden(true)
        .sheet(isPresented:$showHistory) { historySheet }
        .sheet(isPresented:$showSettings) { settingsSheet }
        .sheet(isPresented:$showChapters) { chaptersSheet }
        .confirmationDialog("Начать заново? Текущее сохранение будет заменено.",isPresented:$confirmRestart,titleVisibility:.visible) {
            Button("Новая игра",role:.destructive) { begin("start") }; Button("Отмена",role:.cancel) {}
        }
        .onReceive(Timer.publish(every:1.0,on:.main,in:.common).autoconnect()) { _ in
            guard auto, !menu, !showHistory, !showSettings, !hideUI, let s = current, s.choices?.isEmpty != false else { return }
            autoTick(scene:s)
        }
        .onChange(of:progress.id) { _ in autoElapsed = 0 }
    }
    @State private var autoElapsed = 0
    private func autoTick(scene: StoryScene) { autoElapsed += 1; let secs = max(4,Int(Double(scene.text.count)/15.0)); if autoElapsed >= secs { autoElapsed = 0; advance() } }

    private var menuBackground: some View {
        GeometryReader { g in
            ZStack(alignment:.trailing) {
                Image("cover").resizable().scaledToFill().frame(width:g.size.width,height:g.size.height).clipped().blur(radius:22).opacity(0.35)
                Image("cover").resizable().scaledToFill().frame(width:g.size.width*0.68,height:g.size.height,alignment:.top).clipped()
                LinearGradient(stops:[.init(color:.black,location:0),.init(color:.black.opacity(0.93),location:0.22),.init(color:wine.opacity(0.55),location:0.43),.init(color:.clear,location:0.68)],startPoint:.leading,endPoint:.trailing)
                LinearGradient(colors:[.black.opacity(0.26),.clear,.black.opacity(0.5)],startPoint:.top,endPoint:.bottom)
            }.frame(width:g.size.width,height:g.size.height).clipped()
        }.ignoresSafeArea()
    }
    private func menuContent(size:CGSize) -> some View {
        HStack {
            VStack(alignment:.leading,spacing:9) {
                Text("ТЁМНАЯ РОМАНТИКА  /  ВИЗУАЛЬНАЯ НОВЕЛЛА").font(.system(size:9,weight:.semibold,design:.monospaced)).tracking(1).foregroundStyle(gold.opacity(0.75))
                VStack(alignment:.leading,spacing:-7) {
                    Text("Жанна и").font(.system(size: min(45,size.height*0.125),weight:.semibold,design:.serif)).italic().foregroundStyle(gold)
                    Text("Шарлей").font(.system(size:min(58,size.height*0.16),weight:.heavy,design:.serif)).italic().foregroundStyle(crimson).shadow(color:crimson.opacity(0.35),radius:12)
                }
                HStack(spacing:6) { Rectangle().fill(crimson).frame(width:36,height:1); Text("◇").foregroundStyle(gold); Rectangle().fill(crimson).frame(width:68,height:1) }.padding(.bottom,4)
                MenuItem(title:"Начать",symbol:"play.fill") { if saved != nil { confirmRestart = true } else { begin("start") } }
                MenuItem(title:"Продолжить",symbol:"bookmark") { begin("start",resume:true) }.disabled(saved == nil).opacity(saved == nil ? 0.36 : 1)
                MenuItem(title:"Главы",symbol:"book.closed") { showChapters = true }
                MenuItem(title:"Настройки",symbol:"gearshape") { showSettings = true }
                Text("v0.2  •  Две главы  •  Три финала").font(.system(size:11,weight:.regular,design:.serif)).foregroundStyle(gold.opacity(0.58)).padding(.top,1)
            }.frame(width:min(300,size.width*0.42),alignment:.leading).padding(.leading,16)
            Spacer(minLength:0)
        }.padding(.vertical,8)
    }
    private func sceneBackground(_ name:String) -> some View {
        GeometryReader { g in
            ZStack(alignment:.top) {
                Image(name).resizable().scaledToFill().frame(width:g.size.width,height:g.size.height).clipped().blur(radius:22).opacity(0.5)
                Image(name).resizable().scaledToFit().frame(width:g.size.width,height:g.size.height,alignment:.top).clipped()
                LinearGradient(stops:[.init(color:.black.opacity(0.25),location:0),.init(color:.clear,location:0.18),.init(color:.clear,location:0.62),.init(color:.black.opacity(0.55),location:1)],startPoint:.top,endPoint:.bottom)
            }.frame(width:g.size.width,height:g.size.height).clipped()
        }.ignoresSafeArea().id(name).transition(.opacity)
    }
    private func gameContent(_ s:StoryScene,size:CGSize) -> some View {
        VStack(spacing:4) {
            HStack(spacing:7) {
                HStack(spacing:7) { Text("◇").foregroundStyle(crimson); Text("Глава \(s.section)").fontWeight(.semibold); Text("•").foregroundStyle(crimson); Text(s.location).lineLimit(1) }.font(.system(size:12,weight:.medium,design:.serif)).foregroundStyle(gold).padding(.horizontal,12).padding(.vertical,8).background(.black.opacity(0.46),in:Capsule()).overlay(Capsule().stroke(crimson.opacity(0.6),lineWidth:0.8))
                Spacer(minLength:0)
                ToolItem(symbol:"arrow.uturn.backward",label:"Назад",action:back).disabled(progress.trail.isEmpty).opacity(progress.trail.isEmpty ? 0.35:1)
                ToolItem(symbol:auto ? "pause.fill":"play.fill",label:auto ? "Остановить авточтение":"Авточтение") { auto.toggle(); autoElapsed=0 }
                ToolItem(symbol:"book",label:"История") { showHistory=true; auto=false }
                ToolItem(symbol:"bookmark",label:"Сохранить") { persist(feedback:true) }
                ToolItem(symbol:"eye.slash",label:"Скрыть интерфейс") { hideUI=true; auto=false }
                ToolItem(symbol:"gearshape",label:"Настройки") { showSettings=true; auto=false }
                ToolItem(symbol:"house",label:"Главное меню",action:menuAction)
            }.padding(.horizontal,12).padding(.top,4)
            Spacer(minLength:0)
            if let choices=s.choices, !choices.isEmpty {
                VStack(spacing:5) {
                    ForEach(choices,id:\.self) { choice in Button { auto=false;move(choice.target) } label: { HStack { Text("◇").foregroundStyle(crimson); Text(choice.text).lineLimit(2); Spacer(); Image(systemName:"chevron.right").font(.caption2) }.frame(maxWidth:.infinity,alignment:.leading) }.buttonStyle(OrnateButton(compact:true)) }
                }.frame(maxWidth:min(490,size.width*0.78)).padding(.horizontal,16).padding(.bottom,2)
            }
            dialogue(s,size:size)
        }.padding(.bottom,5)
    }
    private func dialogue(_ s:StoryScene,size:CGSize) -> some View {
        VStack(alignment:.leading,spacing:0) {
            HStack {
                HStack(spacing:7) { Text("◇").font(.caption2); Text(s.speaker).font(.system(size:17,weight:.semibold,design:.serif)).italic(); Text("◇").font(.caption2) }.foregroundStyle(gold).padding(.horizontal,18).padding(.vertical,6).background(LinearGradient(colors:[wine,Color.black.opacity(0.7)],startPoint:.leading,endPoint:.trailing),in:Capsule()).overlay(Capsule().stroke(crimson,lineWidth:0.8)).shadow(color:crimson.opacity(0.35),radius:5)
                Spacer()
                if s.choices?.isEmpty != false { Text(s.next == nil ? "ФИНАЛ":"КОСНИТЕСЬ, ЧТОБЫ ПРОДОЛЖИТЬ").font(.system(size:8,weight:.medium,design:.monospaced)).tracking(0.5).foregroundStyle(gold.opacity(0.7)) }
            }.padding(.horizontal,19).padding(.bottom,-1).zIndex(1)
            HStack(alignment:.bottom,spacing:10) {
                ScrollView(showsIndicators:false) { Text(s.text).font(.system(size:dialogueFont,weight:.regular,design:.serif)).foregroundStyle(Color(red:1,green:0.92,blue:0.82)).lineSpacing(3).frame(maxWidth:.infinity,alignment:.leading).fixedSize(horizontal:false,vertical:true) }.frame(maxHeight:min(83,size.height*0.26)).fixedSize(horizontal:false,vertical:true)
                if s.choices?.isEmpty != false { Image(systemName:s.next == nil ? "house.fill":"chevron.down").font(.system(size:17,weight:.semibold)).foregroundStyle(gold).shadow(color:crimson,radius:5).padding(.bottom,1).accessibilityHidden(true) }
            }.padding(.horizontal,22).padding(.vertical,13)
                .frame(maxWidth:.infinity,alignment:.leading)
                .background(LinearGradient(colors:[wine.opacity(dialogueOpacity),Color.black.opacity(min(0.95,dialogueOpacity+0.12))],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:16))
                .overlay(RoundedRectangle(cornerRadius:16).stroke(LinearGradient(colors:[crimson,gold.opacity(0.64),crimson.opacity(0.82)],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:1))
                .overlay(alignment:.bottom) { Text("◇").font(.system(size:12)).foregroundStyle(gold).offset(y:6) }
                .shadow(color:.black.opacity(0.42),radius:8,y:4)
                .contentShape(Rectangle()).onTapGesture { advance() }
                .accessibilityAddTraits(s.choices?.isEmpty == false ? [] : .isButton)
        }.padding(.horizontal,12).padding(.bottom,4)
    }
    private var historySheet:some View {
        NavigationStack { ScrollView { LazyVStack(alignment:.leading,spacing:15) { ForEach(Array((progress.trail+[progress.id]).enumerated()),id:\.offset) { entry in if let s=scenes.first(where:{$0.id==entry.element}) { VStack(alignment:.leading,spacing:4) { Text(s.speaker).font(.system(.headline,design:.serif)).foregroundStyle(gold); Text(s.text).font(.body).foregroundStyle(.white.opacity(0.9)); Divider() } } } }.padding(20) }.background(wine.opacity(0.4)).navigationTitle("История диалогов").toolbar { ToolbarItem(placement:.confirmationAction) { Button("Закрыть") { showHistory=false }.foregroundStyle(gold) } } }
    }
    private var settingsSheet:some View {
        NavigationStack { Form {
            Section("Диалоги") { VStack(alignment:.leading) { Text("Прозрачность окна"); Slider(value:$dialogueOpacity,in:0.35...0.85).tint(crimson) }; VStack(alignment:.leading) { Text("Размер текста: \(Int(dialogueFont))"); Slider(value:$dialogueFont,in:14...21,step:1).tint(crimson) } }
            Section("Эффекты") { Toggle("Плавная смена сцен",isOn:$motion); Toggle("Вибрация при выборе",isOn:$haptics) }.tint(crimson)
            Section { Button("Вернуть настройки по умолчанию") { dialogueOpacity=0.56; dialogueFont=17;motion=true;haptics=true }.foregroundStyle(gold) }
        }.navigationTitle("Настройки").toolbar { ToolbarItem(placement:.confirmationAction) { Button("Готово") { showSettings=false }.foregroundStyle(gold) } } }
    }
    private var chaptersSheet:some View {
        NavigationStack { VStack(spacing:16) { MenuItem(title:"1. Любовь до первого удара",symbol:"book") { showChapters=false;begin("start") }; MenuItem(title:"2. Микроволновая месть",symbol:canStartChapter2 ? "flame":"lock") { showChapters=false;begin("c2_start") }.disabled(!canStartChapter2).opacity(canStartChapter2 ? 1:0.4); if !canStartChapter2 { Text("Вторая глава откроется после первого прохождения.").foregroundStyle(gold.opacity(0.7)).font(.caption) }; Spacer() }.padding(24).navigationTitle("Главы").toolbar { ToolbarItem(placement:.confirmationAction) { Button("Закрыть") {showChapters=false}.foregroundStyle(gold) } } }
    }
}
struct MenuItem:View { let title:String; let symbol:String; let action:()->Void; var body:some View { Button(action:action) { HStack(spacing:12) { Image(systemName:symbol).frame(width:21); Text(title); Spacer(minLength:0) }.frame(maxWidth:.infinity,alignment:.leading) }.buttonStyle(OrnateButton(compact:false)) } }
struct ToolItem:View { let symbol:String; let label:String; let action:()->Void; var body:some View { Button(action:action) { Image(systemName:symbol).font(.system(size:13,weight:.semibold)).foregroundStyle(gold).frame(width:32,height:29).background(wine.opacity(0.65),in:RoundedRectangle(cornerRadius:9)).overlay(RoundedRectangle(cornerRadius:9).stroke(crimson.opacity(0.72),lineWidth:0.8)) }.buttonStyle(.plain).accessibilityLabel(label) } }
struct OrnateButton:ButtonStyle { let compact:Bool; func makeBody(configuration:Configuration)->some View { configuration.label.font(.system(size:compact ? 14:17,weight:.medium,design:.serif)).foregroundStyle(gold).padding(.horizontal,16).padding(.vertical,compact ? 7:9).background(LinearGradient(colors:[crimson.opacity(configuration.isPressed ? 0.74:0.23),wine.opacity(0.90)],startPoint:.top,endPoint:.bottom),in:RoundedRectangle(cornerRadius:12)).overlay(RoundedRectangle(cornerRadius:12).stroke(LinearGradient(colors:[crimson,gold.opacity(0.66),crimson],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:0.85)).shadow(color:crimson.opacity(configuration.isPressed ? 0.45:0.13),radius:6).scaleEffect(configuration.isPressed ? 0.98:1) } }

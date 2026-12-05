import SwiftUI

struct Choice: Codable, Hashable { let text: String; let target: String }
struct StoryScene: Codable, Identifiable { let id: String; let art: String; let location: String; let speaker: String; let text: String; let next: String?; let choices: [Choice]? }
struct Progress: Codable { var id: String; var trail: [String] }
@main struct GameApp: App { var body: some Scene { WindowGroup { NovelView().preferredColorScheme(.dark) } } }
struct NovelView: View {
    private let scenes: [StoryScene]
    @State private var progress = Progress(id: "start", trail: [])
    @State private var menu = true
    @State private var showHistory = false
    @State private var saveMessage = ""
    @AppStorage("novelProgress") private var stored = Data()
    init() {
        if let url = Bundle.main.url(forResource: "Story", withExtension: "json"), let data = try? Data(contentsOf: url), let parsed = try? JSONDecoder().decode([StoryScene].self, from: data) { scenes = parsed } else { scenes = [] }
    }
    var current: StoryScene? { scenes.first { $0.id == progress.id } }
    var saved: Progress? {
        guard let p = try? JSONDecoder().decode(Progress.self, from: stored), scenes.contains(where: { $0.id == p.id }) else { return nil }
        return p
    }
    func save() { if let data = try? JSONEncoder().encode(progress) { stored = data; saveMessage = "Сохранено" } }
    func move(_ target: String) { guard scenes.contains(where: {$0.id == target}) else { return }; progress.trail.append(progress.id); progress.id = target; save(); saveMessage = "" }
    func begin(_ resume: Bool) { progress = resume ? (saved ?? Progress(id:"start",trail:[])) : Progress(id:"start",trail:[]); menu = false; save(); saveMessage = "" }
    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.ignoresSafeArea()
                if let scene = current {
                    GeometryReader { imageGeo in
                        Image(menu ? "roof" : scene.art).resizable().scaledToFill().frame(width: imageGeo.size.width,height:imageGeo.size.height).clipped()
                    }.ignoresSafeArea()
                    LinearGradient(colors:[.black.opacity(0.55),.clear,.black.opacity(0.9)],startPoint:.top,endPoint:.bottom).ignoresSafeArea()
                    if menu {
                        HStack { VStack(alignment:.leading,spacing:10) {
                            Text("ЖАННА И ШАРЛЕЙ").font(.system(size:36,weight:.heavy,design:.serif)).foregroundStyle(Color(red:0.87,green:0.22,blue:0.26))
                            Text("Глава 1 · Любовь до первого удара").font(.subheadline)
                            Button("Новая игра") { begin(false) }.buttonStyle(GameButton())
                            Button("Продолжить") { begin(true) }.buttonStyle(GameButton()).disabled(saved == nil).opacity(saved == nil ? 0.4 : 1)
                        }.padding(24).background(.black.opacity(0.72),in:RoundedRectangle(cornerRadius:16)); Spacer() }.padding(24)
                    } else {
                        VStack(spacing:5) {
                            HStack { Text(scene.location).font(.caption); Spacer(); Button("Сохранить") { save() }; Button("История") { showHistory = true }; Button("Меню") { save(); menu = true } }.buttonStyle(GameButton()).padding(.top,5)
                            Spacer(minLength:0)
                            ScrollView {
                                VStack(alignment:.leading,spacing:6) {
                                    Text(scene.speaker).font(.headline).padding(.horizontal,15).padding(.vertical,4).background(Color(red:0.45,green:0.09,blue:0.13),in:Capsule())
                                    Text(scene.text).font(.system(size:16)).fixedSize(horizontal:false,vertical:true)
                                    if let choices = scene.choices { ForEach(choices,id:\.self) { choice in Button { move(choice.target) } label: { Text(choice.text).frame(maxWidth:.infinity,alignment:.leading) }.buttonStyle(GameButton()) } }
                                    else { HStack { Text(saveMessage.isEmpty ? "Глава 1" : saveMessage).font(.caption).foregroundStyle(.secondary); Spacer(); Button(scene.next == nil ? "В меню" : "Далее ▸") { if let target = scene.next { move(target) } else { save(); menu = true } }.buttonStyle(GameButton()) } }
                                }.frame(maxWidth:.infinity, alignment:.leading).padding(12)
                            }.frame(maxHeight:geo.size.height * (scene.choices == nil ? 0.46 : 0.70)).fixedSize(horizontal:false,vertical:true).background(.black.opacity(0.89),in:RoundedRectangle(cornerRadius:12)).overlay(RoundedRectangle(cornerRadius:12).stroke(Color(red:0.58,green:0.35,blue:0.32)))
                        }.padding(.horizontal,12).padding(.bottom,5)
                    }
                } else { Text("Не удалось загрузить Story.json") }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
        }.sheet(isPresented:$showHistory) {
            NavigationStack { ScrollView { VStack(alignment:.leading,spacing:12) { ForEach(Array((progress.trail + [progress.id]).enumerated()),id:\.offset) { entry in if let s = scenes.first(where: {$0.id == entry.element}) { Text(s.speaker).font(.headline); Text(s.text); Divider() } } }.padding() }.navigationTitle("История").toolbar { ToolbarItem(placement:.confirmationAction) { Button("Закрыть") { showHistory = false } } } }
        }
    }
}
struct GameButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.font(.system(size:14,weight:.semibold)).padding(.horizontal,12).padding(.vertical,7).background(configuration.isPressed ? Color.red.opacity(0.65) : Color(red:0.25,green:0.11,blue:0.14),in:RoundedRectangle(cornerRadius:8)).overlay(RoundedRectangle(cornerRadius:8).stroke(Color(red:0.56,green:0.30,blue:0.31))).foregroundStyle(.white) }
}

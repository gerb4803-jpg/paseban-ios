import SwiftUI
import SwiftData

struct ChatView: View {
    @State private var chat = ChatSession()
    @Query(filter: #Predicate<Engine> { $0.enabled }, sort: \Engine.code) private var engines: [Engine]
    @AppStorage("engine") private var selection = ""
    @Environment(\.modelContext) private var db
    @Environment(\.scenePhase) private var phase
    @Query(sort:\Conversation.modified, order:.reverse) private var history: [Conversation]
    @State private var compare = false
    @State private var showHistory = false
    @State private var instructions = false
    @State private var drawer = false
    @State private var settings = false
    @State private var choosing = false
    @FocusState private var typing: Bool

    private var current: Engine? {
        engines.first { $0.uuid.uuidString == selection } ?? engines.first
    }
    private var target: Target? {
        if let current { return Target(current) }
        return nil
    }

    var body: some View {
        ZStack(alignment: .leading) {
            VStack(spacing: 0) {
                header
                if chat.lines.isEmpty { welcome } else { transcript }
                composer
            }
            if drawer { sidebar }
        }
        .onAppear { chat.db = db }
        .onChange(of: phase) { if phase == .background { chat.persist() } }
        .sheet(isPresented:$compare) { CompareView() }
        .sheet(isPresented:$showHistory) { HistoryView(chat:chat) }
        .sheet(isPresented:$instructions) { PromptView(chat:chat) }
        .animation(.easeInOut(duration:0.2), value: drawer)
        .sheet(isPresented: $settings) {
            NavigationStack {
                SettingsView().toolbar { Button("Done") { settings = false } }
            }
        }
        .sheet(isPresented: $choosing) {
            NavigationStack {
                List {
                    ForEach(engines) { engine in
                        Button {
                            selection = engine.uuid.uuidString
                            choosing = false
                        } label: {
                            HStack {
                                Text(engine.label)
                                Spacer()
                                if engine.uuid == current?.uuid { Image(systemName: "checkmark") }
                            }
                        }
                    }
                    Button("Manage providers", systemImage: "gearshape") {
                        choosing = false
                        Task { try? await Task.sleep(for: .milliseconds(350)); settings = true }
                    }
                }.navigationTitle("Choose model")
            }.presentationDetents([.medium,.large])
        }
        .tint(.primary)
        .onChange(of: chat.pending) { if chat.pending != nil { typing = false } }
    }

    private var header: some View {
        HStack(spacing: 4) {
            Button("Menu", systemImage:"line.3.horizontal") { typing = false; drawer = true }
                .labelStyle(.iconOnly).frame(width:44,height:44)
            Button { choosing = true } label: {
                HStack(spacing: 5) {
                    if let current { Text(current.code) } else { Text("Choose model") }
                    Image(systemName:"chevron.down").font(.caption2)
                }.lineLimit(1).font(.headline)
            }
            Spacer()
            Button("New chat", systemImage:"square.and.pencil") { chat.clear() }
                .labelStyle(.iconOnly).frame(width:44,height:44)
            Menu {
                Button("Compare",systemImage:"rectangle.split.2x1") { compare = true }
                Button("Chat instructions",systemImage:"text.bubble") { instructions = true }
                if let conversation = chat.conversation {
                    ShareLink(item:MarkdownExport(conversation.title,chat.lines),
                              preview:SharePreview(conversation.title)) {
                        Label("Export Markdown",systemImage:"square.and.arrow.up")
                    }
                }
                Button("Settings", systemImage:"gearshape") { settings = true }
            } label: { Image(systemName:"ellipsis").frame(width:44,height:44) }
                .accessibilityLabel("More")
        }.padding(.horizontal, 8)
    }

    private var sidebar: some View {
        ZStack(alignment: .leading) {
            Color.black.opacity(0.24).ignoresSafeArea().onTapGesture { drawer = false }
            VStack(alignment: .leading, spacing: 22) {
                Text(verbatim: "Paseban").font(.title2.bold())
                Button("New chat", systemImage:"square.and.pencil") { drawer = false; chat.clear() }
                ScrollView {
                    LazyVStack(alignment:.leading, spacing:18) {
                        ForEach(Array(history.prefix(20))) { conversation in
                            Button { chat.open(conversation); drawer = false } label: {
                                Text(conversation.title).lineLimit(1).frame(maxWidth:.infinity,alignment:.leading)
                            }
                        }
                        Button("See all",systemImage:"clock") { drawer = false; showHistory = true }
                    }
                }
                Button("Settings", systemImage:"gearshape") { drawer = false; settings = true }
            }
            .padding(24).frame(width: 296, alignment:.leading)
            .background(Color.canvas.ignoresSafeArea()).transition(.move(edge:.leading))
        }
    }

    private var welcome: some View {
        ScrollView {
            VStack(alignment: .leading, spacing:12) {
                Text("How can I help?").font(.system(.largeTitle, design:.serif, weight:.medium)).padding(.bottom,16)
                suggestion("lightbulb",Language.text("Explain a tricky idea in simple terms"))
                suggestion("pencil",Language.text("Help me write a short email"))
                suggestion("calendar",Language.text("Plan my week"))
                suggestion("chevron.left.forwardslash.chevron.right",Language.text("Help me debug some code"))
            }.padding(.horizontal,22).padding(.top,typing ? 12 : 100)
        }.scrollDismissesKeyboard(.interactively)
    }

    private func suggestion(_ symbol: String, _ text: String) -> some View {
        Button { chat.draft = text; typing = true } label: {
            Label(text, systemImage:symbol).multilineTextAlignment(.leading)
                .padding(15).frame(maxWidth:.infinity,alignment:.leading)
                .background(Color.quiet,in:RoundedRectangle(cornerRadius:18))
        }
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 22) {
                    ForEach(chat.lines) { line in
                        if line.user {
                            if let files = line.files, !files.isEmpty { FileStrip(items:files) }
                            Text(line.text).textSelection(.enabled).padding(.horizontal,16).padding(.vertical,12)
                                .background(Color.quiet,in: RoundedRectangle(cornerRadius:20))
                                .padding(.leading,42).frame(maxWidth:.infinity,alignment:.trailing)
                        } else {
                            ReplyView(line:line, streaming:chat.pending == line.id,
                                      regenerate: line.id == chat.lines.last?.id && chat.pending == nil ? {
                                chat.send(to: target,regenerate:true)
                            } : nil)
                        }
                    }
                    Color.clear.frame(height:1).id("end")
                }.padding(18)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: chat.lines.last?.text, initial:true) { proxy.scrollTo("end", anchor:.bottom) }
        }
    }

    private var composer: some View {
        VStack {
            if !chat.attachments.isEmpty {
                FileStrip(items:chat.attachments) { id in chat.attachments.removeAll { $0.id == id } }
                if chat.attachments.contains(where: { !$0.images.isEmpty }) && target?.flags.contains("vision") != true {
                    Button("Choose a vision model",systemImage:"eye") { choosing = true }
                        .font(.footnote)
                }
            }
            if !chat.notice.isEmpty { Text(chat.notice).font(.footnote) }
            HStack(alignment:.bottom, spacing:8) {
                AttachButton(chat:chat)
                TextField("Message",text:$chat.draft,axis:.vertical)
                    .lineLimit(1...6).focused($typing).padding(.vertical,9).padding(.leading,10)
                if chat.pending == nil {
                    Button {
                        if target == nil { choosing = true } else { typing = false; chat.send(to: target) }
                    } label: {
                        Image(systemName:"arrow.up").font(.headline).foregroundStyle(Color.canvas)
                            .frame(width:40,height:40).background(Color.copper,in:Circle())
                    }.accessibilityLabel("Send").disabled(chat.draft.clean.isEmpty && chat.attachments.isEmpty)
                } else {
                    Button("Stop",systemImage:"stop.circle.fill") { chat.stop() }
                        .labelStyle(.iconOnly).font(.largeTitle).frame(width:40,height:40)
                }
            }
            .padding(8).background(Color(uiColor:.secondarySystemGroupedBackground),in:RoundedRectangle(cornerRadius:28))
            .overlay(RoundedRectangle(cornerRadius:28).stroke(.primary.opacity(0.12)))
            .shadow(color:.black.opacity(0.06),radius:10,y:3)
        }.padding(.horizontal,14).padding(.bottom,10)
    }
}

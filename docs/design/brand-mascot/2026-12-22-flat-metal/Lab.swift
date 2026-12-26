import SwiftUI
import MetalKit

@MainActor
final class Clock: NSObject, MTKViewDelegate {
    private let painter: Painter
    private let origin = CACurrentMediaTime()
    private var now: Float { Float(CACurrentMediaTime()-origin) }
    private var live = Live(study:.expressive)
    private var study = Study.expressive
    private var marks = true
    private var dark = false
    private var wasActive = false
    private var reduce = false
    private weak var canvas: MTKView?

    init(device: MTLDevice, url: URL) throws {
        painter = try Painter(device:device,libraryURL:url)
        super.init()
    }

    func makeCanvas() -> MTKView {
        let view = MTKView(frame:.zero,device:painter.queue.device)
        view.isPaused = true
        view.colorPixelFormat = .bgra8Unorm
        view.layer?.isOpaque = false
        view.preferredFramesPerSecond = 30
        view.delegate = self
        canvas = view
        return view
    }

    func configure(style: Study, dark: Bool, active: Bool, reduce: Bool, editing: Bool, marks: Bool = true) {
        let reset = reduce != self.reduce || active != wasActive
        if style != study { live.select(style) }
        study = style
        self.dark = dark
        self.reduce = reduce
        self.marks = marks
        if reset {
            live = Live(study:style)
            if editing { live.edit(now,writing:false) }
            else { live.rest(now) }
        }
        wasActive = active
        canvas?.enableSetNeedsDisplay = reduce
        canvas?.isPaused = !active || reduce
        if active && reduce { canvas?.draw() }
    }

    func performSequence(story: Bool = false) {
        if !reduce { live.playSequence(now,story:story) }
    }
    func pose(_ action: Live.Action) {
        if reduce { live = Live(study:study) }
        live.respond(action,at:now)
        if reduce { canvas?.draw() }
    }
    func pen(_ writing: Bool) {
        live.edit(now,writing:writing && !reduce)
        if reduce { canvas?.draw() }
    }
    func endEditing() {
        if live.mode == .hold || live.mode == .writing { home() }
    }
    func home() {
        live.rest(now)
        if reduce { canvas?.draw() }
    }
    func look(_ position: CGPoint, side: CGFloat) {
        guard !reduce else { return }
        live.follow(x:Float(2*position.x/side-1),y:Float(1-2*position.y/side),at:now)
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        if reduce && wasActive { view.needsDisplay = true }
    }
    func draw(in view: MTKView) {
        guard wasActive, let surface = view.currentDrawable else { return }
        let t = now
        if !reduce { live.advance(t) }
        var frame = live.motion.frame(at:reduce ? t+0.95 : t,size:surface.texture.width,dark:dark)
        frame.beats.w = marks ? 1 : 0
        if reduce {
            frame.beats = SIMD4(0.65,0.32,1.0,marks ? 1 : 0)
            frame.canvas.w = 0
            frame.clocks = SIMD4(0,0.55,1,0.3)
            frame.accent.z = 1.36
            frame.activity.y = 0
            frame.hands.y = 0
        }
        let command = painter.encode(frame,into:surface.texture)
        command.present(surface)
        command.commit()
    }
}

struct Surface: NSViewRepresentable {
    let clock: Clock
    let study: Study
    let dark: Bool
    let active: Bool
    let reduced: Bool
    let editing: Bool
    let marks: Bool
    func makeNSView(context: Context) -> MTKView { clock.makeCanvas() }
    func updateNSView(_ view: MTKView, context: Context) {
        clock.configure(style:study,dark:dark,active:active,reduce:reduced,editing:editing,marks:marks)
    }
    static func dismantleNSView(_ view: MTKView, coordinator: ()) {
        view.isPaused = true
        view.delegate = nil
    }
}

struct Studio: View {
    let clock: Clock
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.colorScheme) private var scheme
    @State private var theme: ColorScheme?
    @State private var study: Study = .expressive
    @State private var marks = true
    @State private var diameter = 208
    @State private var draft = ""
    @FocusState private var editing: Bool

    private func play(_ action: Live.Action) {
        editing = false
        clock.pose(action)
    }

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Text("OneTwo").font(.system(size: 25, weight: .bold, design: .rounded))
                Text("表情试演").font(.title3).foregroundStyle(.secondary)
                Spacer()
                Toggle("漫画符号",isOn:$marks)
                    .toggleStyle(.switch)
                    .disabled(study != .expressive)
                    .help("显示眼尾星芒、思考气泡、脸颊和落笔短线")
                Button {
                    theme = scheme == .dark ? .light : .dark
                } label: {
                    Label(scheme == .dark ? "浅色模式" : "深色模式",
                          systemImage: scheme == .dark ? "sun.max" : "moon")
                }
                .buttonStyle(.bordered)
            }
            Picker("版本",selection:$study) {
                Text("C　上一版").tag(Study.lively)
                Text("C2　新动作").tag(Study.expressive)
            }
            .pickerStyle(.segmented).labelsHidden().controlSize(.large)
            Surface(clock:clock, study:study, dark:scheme == .dark, active:phase == .active,
                    reduced:reduce, editing:editing, marks:marks)
                .frame(width:CGFloat(diameter)*512/368,height:CGFloat(diameter)*512/368)
                .frame(width:310,height:310)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance:0).onChanged { value in
                    guard hypot(value.translation.width,value.translation.height)>4 else { return }
                    editing = false
                    clock.look(value.location,side:310)
                }.onEnded { value in
                    if hypot(value.translation.width,value.translation.height)<=4 { play(.celebrate) }
                })
                .accessibilityElement(children:.ignore)
                .accessibilityLabel("小球，点按庆祝")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { play(.celebrate) }
            HStack(spacing:16) {
                Picker("尺寸", selection:$diameter) {
                    Text("放大").tag(208)
                    Text("首页 40pt").tag(40)
                    Text("编辑 30pt").tag(30)
                }
                .labelsHidden().pickerStyle(.segmented).frame(width:285)
                Button {
                    editing = false
                    clock.performSequence()
                } label: {
                    Label("全部动作",systemImage:"play.fill")
                }
                .disabled(reduce)
                Button {
                    editing = false
                    clock.performSequence(story:true)
                } label: {
                    Label("小剧场",systemImage:"film")
                }
                .disabled(reduce)
            }
            Text(reduce ? "已开启减少动态效果，点击动作查看静态姿势。" : "在小球周围拖动，引导它的视线。点一下小球，让它庆祝。")
                .foregroundStyle(.secondary).font(.callout)
            Divider()
            HStack(spacing: 8) {
                ForEach(Live.Action.allCases,id:\.self) { action in
                    Button(action.rawValue) { play(action) }.controlSize(.large)
                }
            }
            HStack(spacing: 10) {
                TextField("在这里打字，停一停，再接着写", text:$draft)
                    .textFieldStyle(.roundedBorder).controlSize(.large)
                    .focused($editing)
                    .onSubmit { play(.celebrate) }
                    .onChange(of:draft) { _,_ in if editing { clock.pen(true) } }
                    .onChange(of:editing) { _,value in
                        if value { clock.pen(false) } else { clock.endEditing() }
                    }
                Button("收笔") { editing = false; clock.home() }
                    .controlSize(.large).keyboardShortcut(.cancelAction)
            }
            Text("按回车触发庆祝。文字仅用于试演，不会保存或创建任务。")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(.horizontal,32).padding(.bottom,26).padding(.top,12)
        .frame(minWidth:590)
        .background(scheme == .dark ? Color(white:0.082) : .white)
        .preferredColorScheme(theme)
        .defaultFocus($editing, false)
        .onAppear { editing = false }
    }
}

@main
struct Demo: App {
    private let clock: Clock? = {
        guard let device = MTLCreateSystemDefaultDevice(),
              let url = Bundle.main.url(forResource:"flat",withExtension:"metallib") else { return nil }
        return try? Clock(device:device,url:url)
    }()
    var body: some Scene {
        Window("OneTwo · 表情试演 C2", id:"study") {
            if let clock { Studio(clock:clock) }
            else { Text("未能载入 Metal，请检查试用版资源。").padding() }
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(.presented)
        .restorationBehavior(.disabled)
    }
}

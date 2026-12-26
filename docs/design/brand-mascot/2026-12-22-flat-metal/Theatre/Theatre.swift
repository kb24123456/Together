import SwiftUI
import MetalKit

struct Theatre: View {
    let projector: Projector
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.colorScheme) private var scheme
    @State private var theme: ColorScheme?
    @State private var detail = true
    @State private var diameter = 222
    private let side: CGFloat = 322
    private var pet: Bool { projector.playback.selection == .pet }
    private var mirror: Bool { projector.playback.selection == .duet }
    private var playing: Bool { !pet && !projector.playback.paused && !reduced }

    private var hint: String {
        if reduced {
            return pet ? "已开启减少动态效果，按住小球查看笑脸。" : "已开启减少动态效果，选择下方动作查看静态姿势。"
        }
        if pet { return "移动指针，轻点或按住来回揉一揉。也可以安静地陪它一会儿。" }
        if mirror { return "镜子慢了半拍　·　点画面或按空格暂停和继续。" }
        return "点画面或按空格暂停和继续。选中一段可以从头重看。"
    }

    private func point(_ p: CGPoint) -> SIMD2<Float> {
        let radius = max(57, CGFloat(diameter)/2)
        return SIMD2(Float((p.x-side/2)/radius), Float((p.y-side/2)/radius))
    }

    private var performance: some View {
        let edge = mirror ? min(288, (CGFloat(diameter)*512/368).rounded()) : CGFloat(diameter)*512/368
        return Screen(projector: projector, dark: scheme == .dark, detail: detail)
            .frame(width: mirror ? edge*2 : edge, height: edge)
            .frame(width: mirror ? 584 : side, height: side)
            .contentShape(Rectangle())
            .onContinuousHover { event in
                switch event {
                case .active(let p): projector.look(point(p))
                case .ended: projector.look(nil)
                }
            }
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                projector.press(point(value.location))
            }.onEnded { value in
                if pet { projector.release() }
                else if hypot(value.translation.width,value.translation.height) < 5 { projector.pause() }
            })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(pet ? "摸摸小球" : (playing ? "暂停" : "播放"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { projector.activate() }
    }

    private var controls: some View {
        HStack(spacing: 12) {
            Picker("尺寸", selection: $diameter) {
                Text("放大").tag(222)
                Text("首页 40pt").tag(40)
                Text("编辑 30pt").tag(30)
            }
            .labelsHidden().pickerStyle(.segmented).frame(width: 264)
            Spacer()
            Button { projector.changeSpeed() } label: {
                Text(projector.playback.slow ? "0.5×" : "1×")
                    .monospacedDigit().frame(minWidth: 32)
            }
            .disabled(pet || reduced).help("切换半速和原速")
            Button { projector.pause() } label: {
                Label(playing ? "暂停" : "播放", systemImage: playing ? "pause.fill" : "play.fill")
            }
            .disabled(pet || reduced).keyboardShortcut(.space, modifiers: [])
            Button { projector.select(.film) } label: {
                Label("全部连播", systemImage: "play.rectangle")
            }.disabled(reduced)
        }
        .controlSize(.large)
    }

    var body: some View {
        VStack(spacing: 15) {
            HStack(spacing: 12) {
                Text("OneTwo").font(.system(size: 24, weight: .bold, design: .rounded))
                Text("小小奇遇").foregroundStyle(.secondary).font(.title3)
                Spacer()
                Toggle("点缀", isOn: $detail).toggleStyle(.switch)
                    .help("显示动作短线、音符、星芒和小爱心")
                Button { theme = scheme == .dark ? .light : .dark } label: {
                    Label(scheme == .dark ? "浅色" : "深色", systemImage: scheme == .dark ? "sun.max" : "moon")
                }.controlSize(.large)
            }
            performance
            Text(hint).font(.callout).foregroundStyle(.secondary).frame(minHeight: 18)
            controls
            Divider()
            HStack {
                Text(reduced ? "动作定格" : "单段播放").font(.headline)
                Spacer()
                Button { projector.select(.duet) } label: {
                    Label("镜子慢了半拍", systemImage: "circle.lefthalf.filled")
                }
                .controlSize(.large)
                .accessibilityAddTraits(mirror ? .isSelected : [])
                Button { projector.select(.pet) } label: {
                    Label(pet ? "正在互动" : "摸摸头", systemImage: "hand.tap")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large).disabled(pet)
            }
            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                ForEach(0..<2) { row in
                    GridRow {
                        ForEach(0..<4) { col in
                            let index = row*4 + col
                            let selected = projector.playback.selection == .single(index)
                            let name = Programme.chapters[index].title
                            Button { projector.select(.single(index)) } label: {
                                HStack(spacing: 9) {
                                    Text("0\(index+1)").font(.system(.callout, design: .rounded))
                                        .monospacedDigit().foregroundStyle(.secondary)
                                    Text(name).frame(maxWidth: .infinity, alignment: .leading)
                                    if selected { Image(systemName: "checkmark").font(.caption.bold()) }
                                }.padding(.horizontal, 3)
                            }
                            .controlSize(.large)
                            .accessibilityLabel(name)
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 30).padding(.bottom, 26).padding(.top, 10)
        .frame(width: 644)
        .background(scheme == .dark ? Color(white: 0.082) : .white)
        .preferredColorScheme(theme)
        .onChange(of: phase, initial: true) { _, value in
            projector.configure(active: value == .active, reduced: reduced)
        }
        .onChange(of: reduced) { _, value in
            projector.configure(active: phase == .active, reduced: value)
        }
        .onDisappear { projector.configure(active: false, reduced: reduced) }
    }
}

@main
struct Show: App {
    private let projector: Projector? = {
        guard let device = MTLCreateSystemDefaultDevice(),
              let url = Bundle.main.url(forResource: "show", withExtension: "metallib") else { return nil }
        return try? Projector(device: device, url: url)
    }()
    var body: some Scene {
        Window("OneTwo · 小小奇遇", id: "theatre") {
            if let projector { Theatre(projector: projector) }
            else { Text("未能载入 Metal，请检查试用版资源。").padding() }
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(.presented)
        .restorationBehavior(.disabled)
    }
}

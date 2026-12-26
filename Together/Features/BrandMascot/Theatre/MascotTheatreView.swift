import SwiftUI

/// The navigation character pauses before this stage is shown, either from
/// the home title or from About. One stage supports both entry points.
struct MascotTheatreView: View {
    @Environment(\.allowsMascotMotion) private var motionAllowed
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var verticalSize
    @State private var player = MascotTheatrePlayer()

    private var selection: MascotPerformance { player.clock.selection }

    var body: some View {
        GeometryReader { geometry in
            let landscape = verticalSize == .compact
            let layout = landscape ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(spacing: 0))
            layout {
                TheatreStage(player: player)
                    .frame(maxWidth: .infinity)
                    .frame(width: landscape ? geometry.size.width * 0.46 : nil,
                           height: landscape ? nil : min(296, geometry.size.height * (typeSize.isAccessibilitySize ? 0.29 : 0.40)))
                    .contentShape(Rectangle())
                    .accessibilityRepresentation {
                        if motionAllowed {
                            Button(stageDescription) {
                                player.press(.zero)
                                player.release()
                            }
                            .accessibilityHint("轻点和小球打招呼")
                            .accessibilityIdentifier("together.mascot.theatre.stage")
                        } else {
                            Image(selection.poster)
                                .accessibilityLabel(selection == .touch ? "小球" : stageDescription)
                                .accessibilityIdentifier("together.mascot.theatre.stage")
                        }
                    }
                    .padding(.horizontal, 16)
                ScrollView {
                    VStack(spacing: 16) {
                        if motionAllowed { controls }
                        else {
                            Text("当前显示静态表情，可选择下方的故事。")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        stories
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .background(AppTheme.colors.background.ignoresSafeArea())
        .navigationTitle("小球剧场")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { updatePlayback() }
        .onChange(of: motionAllowed) { _, _ in updatePlayback() }
        .onChange(of: scheme) { _, _ in updatePlayback() }
        .onDisappear { player.update(active: false, dark: scheme == .dark) }
    }

    private func updatePlayback() {
        player.update(active: motionAllowed, dark: scheme == .dark)
    }

    private var stageDescription: String {
        switch selection {
        case .touch: "小球，轻点会眨眼，也可以用下方按钮和它玩"
        case .film: "小小奇遇，八段连播"
        case .story(let story): story.title
        }
    }

    private var controls: some View {
        VStack(spacing: 8) {
            if selection == .touch {
                Text("轻点、长按，或揉揉它")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { buttons }.fixedSize(horizontal: true, vertical: false)
                VStack(spacing: 8) { buttons }
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .font(.subheadline.weight(.medium))
            .tint(.primary)
        }
    }

    @ViewBuilder private var buttons: some View {
        if selection == .touch {
            Button("贴贴") { player.pet(rub: false) }
            Button("揉一揉") { player.pet(rub: true) }
        } else {
            Button("摸摸头") { player.pet(rub: false) }
            Button(player.clock.ended ? "重播" : (player.clock.paused ? "继续" : "暂停")) {
                player.pauseOrReplay()
            }
        }
        Button("连播", systemImage: "play.fill") { player.select(.film) }
            .accessibilityLabel("连播八段小小奇遇")
    }

    private var stories: some View {
        let columns = [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 150 : 98), spacing: 8)]
        return LazyVGrid(columns: columns, spacing: 10) {
            ForEach(MascotStory.allCases) { story in
                let selected = selection == .story(story)
                Button {
                    player.select(.story(story))
                } label: {
                    VStack(spacing: 0) {
                        Image(story.asset)
                            .renderingMode(.original)
                            .resizable()
                            .scaledToFit()
                            .frame(width: story == .mirror ? 90 : 76, height: 76)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .accessibilityHidden(true)
                        Text(story.title)
                            .font(.footnote.weight(selected ? .semibold : .regular))
                            .fixedSize(horizontal: false, vertical: true)
                            .multilineTextAlignment(.center)
                            .padding(.bottom, 9)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 3)
                    .background(selected ? Color.primary.opacity(0.075) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 19, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("together.mascot.story.\(story.rawValue)")
            }
        }
    }
}

private struct TheatreStage: UIViewRepresentable {
    let player: MascotTheatrePlayer

    func makeUIView(context: Context) -> MascotTheatreScreen {
        let screen = MascotTheatreScreen()
        player.attach(to: screen)
        return screen
    }

    func updateUIView(_ view: MascotTheatreScreen, context: Context) {}

    static func dismantleUIView(_ view: MascotTheatreScreen, coordinator: ()) {
        view.player?.detach(view)
    }
}

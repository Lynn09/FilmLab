// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import UniformTypeIdentifiers
import FilmLabCore

@main
struct FilmLabCameraApp: App {
    var body: some Scene { WindowGroup { CameraScreen() } }
}

struct CameraScreen: View {
    @StateObject private var camera = CameraModel()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var looks: [Look] = []
    @State private var selection: UUID?
    @State private var exposure = 0.0
    @State private var showingExposure = false
    @State private var showingFocalDial = false
    @State private var zoom = 1.0
    @State private var pinchOrigin: Double?
    @State private var savedFrame: Int?
    private var cameraZoom: Binding<Double> {
        Binding(get: { zoom }, set: { value in
            let clamped = FocalZoom.clamp(value)
            guard zoom != clamped else { return }
            zoom = clamped
            camera.setZoom(clamped)
        })
    }
    @State private var showingFilmPicker = false
    @State private var importAfterFilmPicker = false
    @State private var importing = false
    @State private var reviewing = false
    @State private var albumButtonFrame = CGRect.zero
    @State private var notice: String?
    @State private var showingSettings = false
    @AppStorage("filmFormat") private var format: FilmFormat = .film135
    private let accent = Color(red: 0.92, green: 0.73, blue: 0.43)

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if !reviewing {
                    cameraHeader.transition(.opacity).zIndex(2)
                }
                VStack(spacing: 0) {
                    ZStack {
                        reviewing ? lightTableSurface : Color(white: 0.035)
                        if reviewing {
                            AlbumLightTable(album: camera.album, returnButtonFrame: albumButtonFrame) { setReviewing(false) }
                                .transition(.opacity)
                        } else {
                            lightTable.transition(.opacity)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .contentShape(Rectangle())
                    if !reviewing {
                        cameraControls.transition(.opacity)
                    }
                }
            }
            .onPreferenceChange(AlbumSwitchLocation.self) { frame in
                if !reviewing && frame.width > 0 { albumButtonFrame = frame }
            }
            .toolbar(.hidden, for: .navigationBar)
            .background(reviewing ? lightTableSurface : Color(white: 0.035))
            .tint(reviewing ? Color(white: 0.18) : accent)
            .preferredColorScheme(.dark)
            .statusBarHidden(reviewing)
            .onAppear {
                loadLooks()
                camera.album.start()
                if !reviewing { camera.start() }
            }
            .onDisappear {
                camera.stop()
            }
            .task(id: camera.archivedFrame) {
                guard let frame = camera.archivedFrame else { return }
                savedFrame = frame.frame
                do { try await Task.sleep(for: .milliseconds(1000)) } catch { return }
                savedFrame = nil
            }
            .onChange(of: format) { _, _ in updateLook() }
            .onChange(of: exposure) { _, _ in updateLook() }
            .onChange(of: selection) { _, _ in updateLook() }
            .onChange(of: showingFocalDial) { _, showing in
                if showing { showingExposure = false }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active && !reviewing { camera.start() } else { camera.stop() }
            }
            .onChange(of: reviewing) { _, showing in
                if showing { camera.stop() }
                else if scenePhase == .active { camera.start() }
            }
            .sheet(isPresented: $showingFilmPicker, onDismiss: {
                if importAfterFilmPicker {
                    importAfterFilmPicker = false
                    importing = true
                }
            }) {
                filmPickerSheet
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [UTType(filenameExtension: "cube") ?? .plainText]) { result in
                do {
                    let url = try result.get(); let access = url.startAccessingSecurityScopedResource(); defer { if access { url.stopAccessingSecurityScopedResource() } }
                    let data = try Data(contentsOf: url, options: .mappedIfSafe)
                    guard data.count < 12_000_000, let text = String(data: data, encoding: .utf8) else { throw CubeError.invalid("请选择小于 12 MB 的文本 .cube 文件") }
                    let cube = try CubeLUT(text: text)
                    let directory = try lookDirectory()
                    let destination = directory.appendingPathComponent(url.deletingPathExtension().lastPathComponent + "-" + UUID().uuidString.prefix(6) + ".cube")
                    try data.write(to: destination, options: .atomic)
                    let look = Look(name: destination.deletingPathExtension().lastPathComponent, cube: cube)
                    looks.append(look); selection = look.id
                } catch { notice = error.localizedDescription }
            }
            .sheet(isPresented: $showingSettings) { cameraSettings }
            .alert("FilmLab", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) { Button("好") { notice = nil } } message: { Text(notice ?? "") }
        }
        .coordinateSpace(name: "camera-stage")
    }
    private func setReviewing(_ showing: Bool) {
        guard reviewing != showing else { return }
        showingExposure = false
        showingFocalDial = false
        let animation: Animation = reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.48, dampingFraction: 0.9)
        withAnimation(animation) { reviewing = showing }
    }

    private var cameraHeader: some View {
        HStack(spacing: 7) {
            Text("FILMLAB").font(.system(size: 16, weight: .semibold, design: .monospaced)).tracking(3.6)
            Spacer()
            if camera.isSample {
                Text("样张验证模式").font(.caption2).foregroundStyle(.secondary)
            }
            Button {
                showingFocalDial = false
                showingExposure.toggle()
            } label: {
                Text("\(exposure, specifier: "%+.1f") EV")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(showingExposure || exposure != 0 ? accent : .white.opacity(0.82))
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(.white.opacity(0.09), in: Capsule())
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("胶片曝光")
            .accessibilityValue(String(format: "%+.1f EV", exposure))
            .accessibilityAddTraits(showingExposure ? .isSelected : [])
            Button {
                showingFocalDial = false
                showingSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 18, weight: .medium))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("设置")
            .accessibilityIdentifier("camera-settings")
            .disabled(camera.busy)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 3)
    }

    private var cameraSettings: some View {
        NavigationStack {
            List {
                Section("画面") {
                    NavigationLink {
                        formatSettings
                    } label: {
                        LabeledContent {
                            Text(format.cameraCode).monospacedDigit()
                        } label: {
                            Label("画幅", systemImage: "aspectratio")
                        }
                    }
                    .accessibilityLabel("画幅")
                    .accessibilityValue(format.cameraCode)
                    .accessibilityIdentifier("settings-film-format")
                }
                Section {
                    NavigationLink {
                        aboutPage
                    } label: {
                        Label("关于与开源许可", systemImage: "info.circle")
                    }
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { showingSettings = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .tint(accent)
    }

    private var formatSettings: some View {
        List {
            Section {
                ForEach(FilmFormat.allCases, id: \.self) { option in
                    Button {
                        format = option
                        showingSettings = false
                    } label: {
                        HStack {
                            Text(option.cameraCode).monospacedDigit()
                            Spacer()
                            if option == format {
                                Image(systemName: "checkmark").foregroundStyle(accent)
                                    .accessibilityHidden(true)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .foregroundStyle(.primary)
                    .accessibilityAddTraits(option == format ? .isSelected : [])
                }
            } footer: {
                Text("切换画幅会装入新卷，已拍照片保留在原卷。")
            }
        }
        .navigationTitle("画幅")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var aboutPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("FilmLab Camera MVP").font(.title2)
                Text("开源胶片相机技术验证。当前只处理胶片色彩，不包含颗粒与光晕。曝光滑杆调整渲染亮度，不控制相机快门或 ISO。")
                Text("仅导入输入和输出均为 sRGB、输入域为 0–1 的单个 3D .cube LUT。App 无法从文件自动识别色彩空间；Log 或多阶段 LUT 不能直接使用。")
                Text("spektrafilm by Andrea Volpato").font(.headline)
                Link("引擎源码", destination: URL(string: "https://github.com/andreavolpato/spektrafilm")!)
                Text("胶片 profiles 与衍生 LUT：CC BY-SA 4.0。App 代码：GPLv3。")
                if let url = Bundle.main.url(forResource: "SPEKTRAFILM_LICENSE", withExtension: "txt"),
                   let license = try? String(contentsOf: url, encoding: .utf8) {
                    Text(license).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                }
            }.padding()
        }
        .navigationTitle("关于")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var cameraControls: some View {
            VStack(spacing: 0) {
                HStack {
                    AlbumButton(album: camera.album) { setReviewing(true) }
                        .background {
                            GeometryReader { frame in
                                Color.clear.preference(key: AlbumSwitchLocation.self,
                                    value: frame.frame(in: .named("camera-stage")))
                            }
                        }
                        .disabled(camera.busy)
                    Spacer()
                    Button {
                        showingFocalDial = false
                        camera.capture()
                    } label: {
                        ZStack { Circle().stroke(.white, lineWidth: 3).frame(width: 74, height: 74); Circle().fill(camera.busy ? .gray : .white).frame(width: 60, height: 60); if camera.busy { ProgressView().tint(.black) } }
                    }
                    .buttonStyle(ShutterButtonStyle())
                    .disabled(!camera.ready || camera.busy).accessibilityLabel("拍照")
                    Spacer()
                    Button {
                        showingFocalDial = false
                        showingFilmPicker = true
                    } label: {
                        Image(systemName: "camera.filters")
                            .font(.title2)
                            .frame(width: 54, height: 54)
                    }
                    .accessibilityLabel("选择滤镜")
                    .accessibilityValue(stockName)
                    .disabled(camera.busy)
                }.padding(.horizontal, 30).padding(.top, 8).padding(.bottom, 4)
                Color.clear.frame(height: 6)
            }
    }

    private var rollReadout: some View {
        HStack(spacing: 8) {
            Text(stockName).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
            ZStack {
                Rectangle().fill(.white.opacity(0.35)).frame(width: 1, height: 11)
                    .opacity(savedFrame == nil ? 1 : 0)
                if savedFrame != nil {
                    Image(systemName: "checkmark")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(accent)
                }
            }
            .frame(width: 10)
            .accessibilityHidden(true)
            Text(verbatim: frameNumberText).monospacedDigit().fixedSize()
                .foregroundStyle(accent)
        }
        .font(.caption)
        .foregroundStyle(.white)
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(.black.opacity(0.74), in: Capsule())
        .padding(.horizontal, 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("当前胶卷")
        .accessibilityValue("\(stockName)，下一张 \(frameNumberText)")
        .accessibilityIdentifier("roll-status")
        .allowsHitTesting(false)
    }

    private var exposurePanel: some View {
        HStack(spacing: 12) {
            Text("胶片曝光")
                .font(.caption.weight(.semibold))
                .fixedSize()
            Slider(value: $exposure, in: -2...2, step: 0.1)
                .tint(accent).accessibilityLabel("曝光")
            Button("重置") { exposure = 0 }
                .font(.caption.weight(.medium))
                .frame(minHeight: 44)
        }
        .padding(.horizontal, 14).padding(.vertical, 4)
        .background(.black.opacity(0.82), in: RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.16)).allowsHitTesting(false) }
        .padding(.horizontal, 10)
    }

    private var lightTable: some View {
            ZStack {
                Color(white: 0.035)
                if let image = camera.preview {
                    GeometryReader { area in
                        let showsZoom = camera.ready && camera.message == nil
                        let scale = min(area.size.width / image.size.width,
                                        area.size.height / image.size.height)
                        viewfinder(image)
                            .frame(width: image.size.width * scale, height: image.size.height * scale)
                            .overlay(alignment: .bottom) {
                                if showsZoom {
                                    CameraZoomDial(zoom: cameraZoom, expanded: $showingFocalDial,
                                                  focalLength: camera.nominalFocalLength)
                                        .disabled(camera.busy)
                                        .padding(.bottom, 12)
                                }
                            }
                            .overlay(alignment: .top) {
                                VStack(spacing: 8) {
                                    rollReadout
                                    if showingExposure && camera.message == nil {
                                        exposurePanel
                                    }
                                }
                                .padding(.top, 10)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "camera.aperture").font(.title2)
                        Text("正在开启相机").font(.footnote)
                    }.foregroundStyle(.white.opacity(0.75))
                }
                if let message = camera.message {
                    VStack(spacing: 16) {
                        Text(message).multilineTextAlignment(.center)
                        Button("打开设置") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                        Button("重试") { camera.start() }
                    }.padding(24).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12)).padding()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .sensoryFeedback(.impact(weight: .light), trigger: camera.shutterPulse)
    }

    private func viewfinder(_ image: UIImage) -> some View {
        let limitedMotion = reduceMotion
        return Image(uiImage: image)
            .resizable()
            .keyframeAnimator(initialValue: 0.0, trigger: camera.shutterPulse) { frame, hit in
                frame
                    .overlay { Color.black.opacity(hit * (limitedMotion ? 0.25 : 0.62)) }
                    .scaleEffect(limitedMotion ? 1 : 1 - 0.012 * hit)
            } keyframes: { _ in
                LinearKeyframe(1.0, duration: 0.035)
                LinearKeyframe(0.0, duration: 0.16)
            }
            .contentShape(Rectangle())
            .gesture(MagnifyGesture().onChanged { value in
                guard !camera.busy, camera.message == nil else { return }
                let start = pinchOrigin ?? zoom
                pinchOrigin = start
                cameraZoom.wrappedValue = start * value.magnification
            }.onEnded { _ in pinchOrigin = nil })
            .onTapGesture {
                showingExposure = false
                showingFocalDial = false
            }
            .accessibilityLabel("胶卷取景")
    }
    private var stockName: String { selectedLook?.name ?? "原片" }
    private var frameNumberText: String { String(format: "%02d", camera.nextFrameNumber) }

    private var filmPickerSheet: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        updateLook(newRoll: true)
                        showingFilmPicker = false
                    } label: {
                        HStack {
                            Label("装入同款新卷", systemImage: "plus.circle").fontWeight(.medium)
                            Spacer()
                            Text("下一张 \(frameNumberText)")
                                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityLabel("装入同款新卷")
                    .accessibilityValue("下一张 \(frameNumberText)")
                } header: {
                    Text("当前胶卷")
                }

                Section {
                    filmOption("原片", id: nil)
                    ForEach(looks) { look in
                        filmOption(look.name, id: look.id)
                    }
                    Button {
                        importAfterFilmPicker = true
                        showingFilmPicker = false
                    } label: {
                        Label("导入预设", systemImage: "square.and.arrow.down")
                    }
                } header: {
                    Text("选择滤镜")
                } footer: {
                    Text("切换滤镜会装入新卷。")
                }
            }
            .navigationTitle("胶片滤镜")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { showingFilmPicker = false }
                }
            }
        }
        .presentationDetents([.fraction(0.8), .large])
        .presentationDragIndicator(.visible)
        .tint(accent)
    }
    private func filmOption(_ name: String, id: UUID?) -> some View {
        Button {
            selection = id
            showingFilmPicker = false
        } label: {
            HStack {
                Text(name)
                Spacer()
                if id == selection {
                    Image(systemName: "checkmark").foregroundStyle(accent).accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .foregroundStyle(.primary)
        .accessibilityLabel(name)
        .accessibilityAddTraits(id == selection ? .isSelected : [])
    }
    private var selectedLook: Look? { looks.first(where: { $0.id == selection }) }
    private var hasPrintVariants: Bool {
        guard let name = selectedLook?.name else { return false }
        return Bundle.main.url(forResource: name + "__print_+0.5", withExtension: "cube") != nil
    }
    private func updateLook(newRoll: Bool = false) {
        let look = selectedLook
        camera.setLook(look?.cube, exposureEV: exposure,
                       frameStock: look?.name ?? "FILMLAB ORIGINAL",
                       format: format, printStock: hasPrintVariants ? look?.name : nil,
                       printEV: 0, rollStock: look?.name, newRoll: newRoll)
    }
    private func lookDirectory() throws -> URL {
        let url = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("Looks")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    private func loadLooks() {
        guard looks.isEmpty else { return }
        var urls = Bundle.main.urls(forResourcesWithExtension: "cube", subdirectory: nil) ?? []
        if let directory = try? lookDirectory(), let imported = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) { urls += imported.filter { $0.pathExtension == "cube" } }
        for url in urls.filter({ !$0.lastPathComponent.contains("__print_") }).sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            if let text = try? String(contentsOf: url, encoding: .utf8), let cube = try? CubeLUT(text: text) { looks.append(Look(name: url.deletingPathExtension().lastPathComponent, cube: cube)) }
        }
        let order = ["Portra 400", "Pro 400H", "Gold 200", "Ektar 100", "C200", "Vision3 500T"]
        looks.sort { (order.firstIndex(of: $0.name) ?? Int.max) < (order.firstIndex(of: $1.name) ?? Int.max) }
        if let saved = camera.album.loadedRoll {
            format = saved.format
            selection = looks.first { $0.name == saved.stock }?.id
        } else {
            selection = looks.first?.id
        }
        updateLook()
    }
}

private extension FilmFormat {
    var cameraCode: String {
        switch self {
        case .film135: "135"
        case .sixFourFive: "645"
        case .sixSix: "66"
        case .sixSeven: "67"
        }
    }
}

private struct ShutterButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.95 : 1)
            .opacity(configuration.isPressed ? 0.78 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.09), value: configuration.isPressed)
    }
}

private struct AlbumSwitchLocation: PreferenceKey {
    static let defaultValue = CGRect.zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let frame = nextValue()
        if frame.width > 0 { value = frame }
    }
}

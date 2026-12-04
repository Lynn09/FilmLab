// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import FilmLabCore

struct CameraZoomDial: View {
    @Binding var zoom: Double
    @Binding var expanded: Bool
    let focalLength: Double?
    @State private var holding = false
    @State private var sliding = false
    @State private var selectionPulse = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let accent = FilmLabDesign.Palette.cameraAccent

    private struct Stop: Identifiable {
        let title: String
        let label: String
        let factor: Double?
        var id: String { label }
    }

    private var stops: [Stop] {
        if let focalLength {
            return FocalZoom.presets.map { mm in
                Stop(title: "\(mm)", label: "\(mm) mm", factor: FocalZoom.factor(for: mm, base: focalLength))
            }
        }
        return [1.0, 1.5, 2.0].map {
            let label = Self.magnification($0)
            return Stop(title: label, label: label, factor: $0)
        }
    }

    private var readout: String {
        if let focalLength { return "\(Int((focalLength * zoom).rounded())) mm" }
        return Self.magnification(zoom)
    }

    var body: some View {
        let presented = expanded || holding
        ZStack(alignment: .bottom) {
            if presented {
                panel
                    .allowsHitTesting(expanded)
                    .transition(.opacity.combined(with: .offset(y: reduceMotion ? 0 : 5)))
            }
            compactFace
                .opacity(presented ? 0 : 1)
                .overlay {
                    DialTouchSurface(zoom: $zoom, holding: $holding) { expanded = true }
                        .accessibilityHidden(true)
                }
                .allowsHitTesting(!expanded)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("焦段拨盘")
                .accessibilityIdentifier("focal-dial")
                .accessibilityValue(readout)
                .accessibilityHint("轻点选择焦段，按住后左右拖动微调")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { expanded = true }
                .accessibilityHidden(presented)
        }
        .animation(reduceMotion ? nil : FilmLabDesign.Motion.control, value: presented)
        .sensoryFeedback(.selection, trigger: selectionPulse)
    }

    private var compactFace: some View {
        HStack(spacing: 8) {
            HStack(alignment: .center, spacing: 2) {
                ForEach([CGFloat(4), 9, 5], id: \.self) { height in
                    Capsule().fill(.white.opacity(0.65)).frame(width: 1.3, height: height)
                }
            }
            Text(readout).font(FilmLabDesign.Typography.dialReadout)
            Image(systemName: "chevron.up").font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.white.opacity(0.72))
        }
        .foregroundStyle(FilmLabDesign.Palette.cameraText)
        .padding(.horizontal, 13)
        .frame(height: FilmLabDesign.Control.minimumTarget)
        .background(FilmLabDesign.Palette.finderOverlay, in: Capsule())
        .overlay { Capsule().strokeBorder(FilmLabDesign.Palette.cameraOutline).allowsHitTesting(false) }
        .contentShape(Rectangle())
    }

    private var panel: some View {
        let choices = stops
        let showValue = holding || sliding || !choices.contains { isSelected($0) }
        return VStack(spacing: 0) {
            Button { expanded = false } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.78))
                    .frame(maxWidth: .infinity)
                    .frame(height: FilmLabDesign.Control.minimumTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("收起焦段拨盘")
            .overlay(alignment: .trailing) {
                if showValue {
                    Text(readout).font(FilmLabDesign.Typography.readout)
                        .foregroundStyle(accent)
                        .padding(.trailing, 10)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            HStack(spacing: 0) {
                ForEach(choices) { stop in
                    let selected = isSelected(stop)
                    Button {
                        guard let factor = stop.factor else { return }
                        if !selected { selectionPulse += 1 }
                        zoom = factor
                        expanded = false
                    } label: {
                        Text(stop.title)
                            .font(FilmLabDesign.Typography.dialReadout)
                            .foregroundStyle(selected ? accent : FilmLabDesign.Palette.cameraText.opacity(stop.factor == nil ? 0.4 : 1))
                            .frame(maxWidth: .infinity)
                            .frame(height: FilmLabDesign.Control.minimumTarget)
                            .background {
                                if selected { Capsule().fill(FilmLabDesign.Palette.selectedFill).padding(5) }
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(stop.factor == nil)
                    .accessibilityLabel(stop.label)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            ticks
        }
        .padding(.horizontal, 10)
        .frame(width: 274)
        .background(FilmLabDesign.Palette.finderOverlay, in: RoundedRectangle(cornerRadius: FilmLabDesign.Control.panelRadius))
        .overlay {
            RoundedRectangle(cornerRadius: FilmLabDesign.Control.panelRadius)
                .strokeBorder(FilmLabDesign.Palette.cameraOutline)
                .allowsHitTesting(false)
        }
        .accessibilityHidden(holding && !expanded)
    }

    private var ticks: some View {
        GeometryReader { track in
            Canvas { ctx, size in
                let width = max(0, size.width - 4)
                for i in 0...32 {
                    let x = 2 + width * CGFloat(i) / 32
                    let height: CGFloat = i.isMultiple(of: 8) ? 11 : (i.isMultiple(of: 2) ? 7 : 4)
                    ctx.fill(Path(CGRect(x: x, y: size.height - height, width: 1, height: height)),
                             with: .color(.white.opacity(0.54)))
                }
                let x = 2 + width * log2(zoom) / log2(FocalZoom.range.upperBound)
                ctx.fill(Path(roundedRect: CGRect(x: x - 1, y: 0, width: 2, height: size.height), cornerRadius: 1),
                         with: .color(accent))
            }
            .frame(height: 17)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { event in
                sliding = true
                let percent = min(1, max(0, (event.location.x - 2) / max(1, track.size.width - 4)))
                zoom = pow(FocalZoom.range.upperBound, percent)
            }.onEnded { _ in sliding = false })
        }
        .frame(height: FilmLabDesign.Control.minimumTarget)
        .padding(.horizontal, 7)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("连续变焦")
        .accessibilityValue(readout)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: zoom = FocalZoom.clamp(zoom * 1.1)
            case .decrement: zoom = FocalZoom.clamp(zoom / 1.1)
            @unknown default: break
            }
        }
    }

    private func isSelected(_ stop: Stop) -> Bool {
        guard let factor = stop.factor else { return false }
        return abs(zoom - factor) < (focalLength.map { 0.5 / $0 } ?? 0.04)
    }

    private static func magnification(_ factor: Double) -> String {
        factor.formatted(.number.precision(.fractionLength(0...1))) + "×"
    }
}

private struct DialTouchSurface: UIViewRepresentable {
    @Binding var zoom: Double
    @Binding var holding: Bool
    let tap: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        let hold = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.scrub(_:)))
        hold.minimumPressDuration = 0.22
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.open))
        tap.require(toFail: hold)
        view.addGestureRecognizer(hold)
        view.addGestureRecognizer(tap)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { context.coordinator.control = self }

    final class Coordinator: NSObject {
        var control: DialTouchSurface
        var startX: CGFloat = 0
        var startZoom = 1.0

        init(_ control: DialTouchSurface) { self.control = control }

        @objc func open() { control.tap() }

        @objc func scrub(_ gesture: UILongPressGestureRecognizer) {
            let x = gesture.location(in: gesture.view).x
            switch gesture.state {
            case .began:
                startX = x
                startZoom = control.zoom
                control.holding = true
            case .changed:
                control.zoom = FocalZoom.clamp(startZoom * pow(2, Double(x - startX) / 140))
            case .ended, .cancelled, .failed:
                control.holding = false
            default: break
            }
        }
    }
}

// Only the visible preview edge loops. Core Animation moves its light without a SwiftUI timer.
import AppKit
import SwiftUI

var stillPanel = false
var snapshotCrestTime: Double?
var panelMoves: Bool { !stillPanel && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

/// Keep the highlight behind the content. Retarget its brightness when selections change mid-pulse.
struct SelectionLight: View {
  let profileID: String
  var compact = false
  @Environment(\.surfaceColors) private var colors
  @Environment(\.accessibilityReduceMotion) private var reduce
  @Environment(\.colorSchemeContrast) private var contrast
  @ViewState private var trigger: String?

  @KeyframesBuilder<Double> static func pulse() -> some Keyframes<Double> {
    LinearKeyframe(1.0, duration: 0.52, timingCurve: .easeInOut)
    LinearKeyframe(0.0, duration: 0.96, timingCurve: .easeInOut)
  }

  var body: some View {
    if contrast != .increased {
      if let time = snapshotCrestTime {
        let timeline = KeyframeTimeline(initialValue: 0.0) { Self.pulse() }
        light.opacity(timeline.value(time: min(time, timeline.duration)))
      } else if panelMoves && !reduce {
        light.keyframeAnimator(initialValue: 0.0, trigger: trigger) { content, brightness in
          content.opacity(brightness)
        } keyframes: { _ in
          Self.pulse()
        }
        .onChange(of: profileID, initial: true) { trigger = profileID }
      }
    }
  }

  private var light: some View {
    let shape = RoundedRectangle(cornerRadius: compact ? 9 : 12)
    let tint = colors.green
    let center = UnitPoint(x: compact ? 0 : 0.82, y: compact ? 0.5 : 0)
    let radius = compact ? 185.0 : 225.0
    return shape.fill(
      RadialGradient(
        colors: [tint.opacity(compact ? 0.13 : 0.095), .clear], center: center, startRadius: 0, endRadius: radius)
    )
    .allowsHitTesting(false).accessibilityHidden(true)
  }
}

struct PulseMark: View {
  var body: some View {
    HStack(spacing: 1.5) {
      ForEach([5, 10, 17, 11, 6], id: \.self) { height in
        Capsule().frame(width: 2.6, height: CGFloat(height))
      }
    }.frame(width: 21, height: 20).accessibilityHidden(true)
  }
}

/// One crest sweeps across nine bars in 1.03 seconds. Both ends are the resting silhouette.
struct Crest: View {
  let label: String
  @ViewState private var phase: Double = 0
  @ViewState private var lastPlay = Date.distantPast
  @Environment(\.accessibilityReduceMotion) private var reduce
  var body: some View {
    HStack(spacing: 5) {
      CrestDrawing(time: snapshotCrestTime.map { min(1.03, $0) } ?? (reduce ? 0 : phase))
        .frame(width: 28, height: 20).accessibilityHidden(true)
      Text(label)
    }
    .onAppear(perform: play)
    .contentShape(Rectangle()).onHover { if $0 { play() } }
  }

  private func play() {
    guard panelMoves && !reduce else { return }
    guard Date().timeIntervalSince(lastPlay) >= 1.03 else { return }
    lastPlay = Date()
    withAnimation(.linear(duration: 1.03)) { phase += 1.03 }
  }
}

struct CrestDrawing: View, Animatable {
  var time: Double
  var animatableData: Double {
    get { time }
    set { time = newValue }
  }
  static let heights: [Double] = [3, 6, 10, 6, 14, 9, 5, 8, 3]
  static let peak: [Double] = [2, 1.88, 1.46, 2.4, 1.22, 1.7, 2.45, 1.45, 2]
  static let alpha: [Double] = [0.55, 0.76, 1, 0.85, 1, 1, 0.75, 0.9, 0.55]
  func height(_ index: Int) -> Double {
    let t = min(1, max(0, (time.truncatingRemainder(dividingBy: 1.03) - Double(index) * 0.055) / 0.59))
    let scale = 1 + (Self.peak[index] - 1) * pow(sin(.pi * t), 4)
    return Self.heights[index] * scale
  }
  var body: some View {
    Canvas { context, _ in
      for i in Self.heights.indices {
        let h = height(i)
        let rect = CGRect(x: Double(i * 3 + 1), y: 10 - h / 2, width: 2, height: h)
        context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(Palette.switchInk.opacity(Self.alpha[i])))
      }
    }
  }
}

/// A single interpolated fill drives the entire meter, including partial end segments.
/// SwiftUI retargets from the current presentation value when the user changes rows quickly.
struct Meter: View, Animatable {
  @Environment(\.surfaceColors) private var colors
  var percent: Double
  var elapsed: Double?
  var wave: Double
  var animatableData: AnimatablePair<Double, Double> {
    get { .init(percent, wave) }
    set { percent = newValue.first; wave = newValue.second }
  }
  @Environment(\.colorSchemeContrast) private var contrast
  var body: some View {
    let tint = Palette.warning(percent) ? colors.red : colors.green
    Canvas { context, size in
      let step = (size.width + 2) / 40
      let lit = min(40, max(0, percent * 0.4))
      for i in 0..<40 {
        let x = CGFloat(i) * step
        let amount = min(1, max(0, lit - Double(i)))
        let distance = (wave.truncatingRemainder(dividingBy: 1) * 50 - 5 - Double(i)) / 5
        let rise = abs(distance) < 1 ? 1 + 0.07 * (1 + cos(distance * .pi)) / 2 : 1
        let rect = CGRect(x: x, y: 3, width: step - 2, height: 13)
        context.fill(
          Path(roundedRect: rect, cornerRadius: 1),
          with: .color(colors.track.opacity(contrast == .increased ? 0.26 : 1)))
        if amount > 0 {
          let fill = CGRect(x: x, y: 9.5 - 6.5 * rise, width: rect.width * amount, height: 13 * rise)
          context.fill(Path(roundedRect: fill, cornerRadius: 1), with: .color(tint))
        }
      }
      if let elapsed {
        let x = min(size.width - 2, max(0, (size.width * elapsed).rounded() - 1))
        let tick = CGRect(x: x, y: 0, width: 2, height: 19)
        context.fill(Path(roundedRect: tick.insetBy(dx: -1, dy: 0), cornerRadius: 1), with: .color(colors.panel))
        context.fill(Path(roundedRect: tick, cornerRadius: 1), with: .color(colors.text))
      }
    }.frame(height: 19)
      .background(alignment: .leading) {
        if contrast != .increased {
          GeometryReader { geo in
            Capsule().fill(tint.opacity(0.20)).frame(width: geo.size.width * min(1, max(0, percent / 100)), height: 12)
              .blur(radius: 5).offset(y: 3)
          }
        }
      }
  }
}

/// Only the sparks restart on selection. The meter keeps interpolating from its current fill.
struct Drift: View {
  let percent: Double
  let index: Int
  @ViewState private var time = 0.0
  @Environment(\.accessibilityReduceMotion) private var reduce
  @Environment(\.colorSchemeContrast) private var contrast

  var body: some View {
    if percent > 0, contrast != .increased, snapshotCrestTime != nil || (panelMoves && !reduce) {
      DriftDrawing(percent: percent, time: (snapshotCrestTime ?? time) - 0.08 * Double(index))
        .frame(height: 44).allowsHitTesting(false).accessibilityHidden(true)
        .onAppear {
          guard panelMoves else { return }
          withAnimation(.linear(duration: 1.54)) { time = 1.54 }
        }
    }
  }
}

struct DriftDrawing: View, Animatable {
  @Environment(\.surfaceColors) private var colors
  let percent: Double
  var time: Double
  var animatableData: Double {
    get { time }
    set { time = newValue }
  }

  // Stagger a fixed set of paths so redraws never randomise the flight mid-animation.
  static let offsets: [Double] = [4, -10, 14, -4, 9, -15]
  func progress(_ index: Int) -> Double {
    min(1, max(0, (time - 0.36 - Double(index) * 0.055) / 0.74))
  }

  var body: some View {
    Canvas { context, size in
      guard time > 0.36, time < 1.38 else { return }
      let tint = Palette.warning(percent) ? colors.red : colors.green
      let end = min(size.width - 3, max(3, size.width * percent / 100))
      let base = size.height - 16
      let glow = sin(.pi * progress(1))
      let halo = CGRect(x: end - 26, y: base - 14, width: 52, height: 28)
      context.fill(
        Path(ellipseIn: halo),
        with: .radialGradient(
          Gradient(colors: [tint.opacity(0.21 * glow), .clear]), center: CGPoint(x: end, y: base),
          startRadius: 0, endRadius: 15))
      for (i, offset) in Self.offsets.enumerated() {
        let p = progress(i)
        guard p > 0, p < 1 else { continue }
        let light = sin(.pi * p)
        let x = end + offset * p + 2.4 * sin(.pi * p * 1.6) * (i.isMultiple(of: 2) ? 1 : -1)
        // Keep the longer trails in the gap between the label and the countdown.
        let room = max(0, min(x - 154, size.width - 116 - x))
        let lift = Double((i * 3 + 4) % 5)
        let rise = 3 + lift + min(room, 8 + lift * 2)
        let y = base - 1 - rise * p
        let radius = (i == 2 ? 2.9 : 0.85 + Double(i % 3) * 0.23) * light
        var path = Path()
        if i == 2 {
          for k in 0..<8 {
            let angle = Double(k) * .pi / 4 + p * 0.5
            let r = k.isMultiple(of: 2) ? radius : radius * 0.32
            let point = CGPoint(x: x + cos(angle) * r, y: y + sin(angle) * r)
            if k == 0 { path.move(to: point) } else { path.addLine(to: point) }
          }
          path.closeSubpath()
        } else {
          path.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius))
        }
        context.fill(path, with: .color(tint.opacity(0.66 * light)))
      }
    }
  }
}

/// Rotate the colour field under a stationary mask so the corners stay aligned with the card.
struct CardEdge: View {
  static let period = 10.0
  @Environment(\.accessibilityReduceMotion) private var reduce
  @Environment(\.colorSchemeContrast) private var contrast
  @Environment(\.surfaceColors) private var colors
  @ViewState private var rotating = false

  var body: some View {
    if !reduce && contrast != .increased && (stillPanel || panelMoves) {
      GeometryReader { geo in
        let size = geo.size
        let diameter = hypot(size.width, size.height) + 2
        let turns = stillPanel ? (snapshotCrestTime ?? 0) / Self.period : (rotating ? 1.0 : 0.0)
        AngularGradient(
          colors: [0.09, 0.16, 0.37, 0.18, 0.06, 0.14, 0.41, 0.64, 0.32, 0.13, 0.09].map { colors.green.opacity($0) },
          center: .center
        )
        .frame(width: diameter, height: diameter)
        .rotationEffect(.degrees(360 * turns))
        .position(x: size.width / 2, y: size.height / 2)
      }
      .mask { RoundedRectangle(cornerRadius: 12).strokeBorder(lineWidth: 1) }
      .onAppear {
        guard panelMoves else { return }
        withAnimation(.linear(duration: Self.period).repeatForever(autoreverses: false)) { rotating = true }
      }
      .onDisappear { rotating = false }
    }
  }
}

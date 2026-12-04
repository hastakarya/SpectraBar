import AppKit

/// Ways to draw the equalizer strip under the song title. Each style reads the same frame.
enum SpectrumStyle: String, CaseIterable {
  case needles, glowWaves, barsAndRibbons, reflection, centerPulse, neonDots

  var title: String {
    switch self {
    case .needles: "Rainbow needles"
    case .glowWaves: "Glow waves"
    case .barsAndRibbons: "Bars and ribbons"
    case .reflection: "Reflection"
    case .centerPulse: "Center pulse"
    case .neonDots: "Neon dots"
    }
  }

  /// Center pulse marks progress with its own rings, so it skips the white playhead line.
  var drawsPlayhead: Bool { self != .centerPulse }

  /// Neon dots fills the whole track view, behind the title and time.
  var fillsBackground: Bool { self == .neonDots }

  func draw(_ frame: SpectrumFrame) {
    switch self {
    case .needles: drawNeedles(frame)
    case .glowWaves: drawGlowWaves(frame)
    case .barsAndRibbons: drawBarsAndRibbons(frame)
    case .reflection: drawReflection(frame)
    case .centerPulse: drawCenterPulse(frame)
    case .neonDots: drawNeonDots(frame)
    }
  }
}

/// Band levels, peak dots and song progress for one redraw of the strip.
struct SpectrumFrame {
  let rect: NSRect
  let bars: [Float]
  let peaks: [Float]
  let playedUntil: CGFloat
  /// Seconds, kept small so sine phases stay precise.
  let time = Date().timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)

  var mid: CGFloat { rect.midY }
  /// Styles were tuned on a 15 pt strip; this stretches them to the real height.
  var scale: CGFloat { rect.height / 15 }
  var step: CGFloat { rect.width / CGFloat(bars.count) }

  func x(of band: Int) -> CGFloat { rect.minX + CGFloat(band) * step }

  func level(at x: CGFloat) -> CGFloat {
    let band = Int((x - rect.minX) / rect.width * CGFloat(bars.count))
    return CGFloat(bars[min(max(band, 0), bars.count - 1)])
  }

  /// Played part bright, the rest dim.
  func alpha(at x: CGFloat) -> CGFloat { x < playedUntil ? 1 : 0.3 }

  /// Darkens the unplayed part for styles drawn as one gradient instead of per-band colors.
  func dimUnplayed() {
    NSColor(white: 0, alpha: 0.65).setFill()
    NSRect(x: playedUntil, y: rect.minY, width: rect.maxX - playedUntil, height: rect.height)
      .fill(using: .sourceOver)
  }
}

private func color(hue degrees: Double, saturation: CGFloat = 0.85, alpha: CGFloat = 1) -> NSColor {
  NSColor(
    hue: (degrees / 360).truncatingRemainder(dividingBy: 1), saturation: saturation, brightness: 1,
    alpha: alpha)
}

private func fill(_ rect: NSRect, _ color: NSColor) {
  color.setFill()
  rect.fill(using: .sourceOver)
}

private func drawNeedles(_ f: SpectrumFrame) {
  for band in f.bars.indices {
    let x = f.x(of: band)
    let tint = color(
      hue: Double(band) / Double(f.bars.count) * 300 + f.time * 40, alpha: f.alpha(at: x))
    let reach = f.rect.height - 5
    fill(NSRect(x: x, y: f.rect.minY + 1, width: 1, height: 1 + CGFloat(f.bars[band]) * reach), tint)
    fill(NSRect(x: x, y: f.rect.minY + 4 + CGFloat(f.peaks[band]) * reach, width: 1, height: 1), tint)
  }
}

// Three overlapping sine strokes whose height follows the spectrum, tinted cyan to magenta.
private func drawGlowWaves(_ f: SpectrumFrame) {
  guard let context = NSGraphicsContext.current?.cgContext else { return }
  let gradient = NSGradient(colors: [
    color(hue: 190), color(hue: 220), color(hue: 270), color(hue: 305),
  ])
  for layer in 0..<3 {
    let path = CGMutablePath()
    for x in stride(from: f.rect.minX, through: f.rect.maxX, by: 1) {
      let position = Double((x - f.rect.minX) / f.rect.width)
      let envelope = f.level(at: x) * 6.5 * f.scale * (0.6 + 0.4 * sin(position * .pi * 4 + Double(layer)))
      let y = f.mid + sin(Double(x) * (0.55 + Double(layer) * 0.07) - f.time * 6) * envelope
      x == f.rect.minX ? path.move(to: CGPoint(x: x, y: y)) : path.addLine(to: CGPoint(x: x, y: y))
    }
    context.saveGState()
    context.addPath(path)
    context.setLineWidth(1)
    context.replacePathWithStrokedPath()
    context.clip()
    context.setAlpha(0.45 + CGFloat(layer) * 0.25)
    gradient?.draw(in: f.rect, angle: 0)
    context.restoreGState()
  }
  f.dimUnplayed()
}

// Mirrored rainbow bars with thin white sine ribbons drifting across them.
private func drawBarsAndRibbons(_ f: SpectrumFrame) {
  for band in f.bars.indices {
    let x = f.x(of: band)
    let half = CGFloat(f.bars[band]) * 6.5 * f.scale + 0.5
    fill(
      NSRect(x: x, y: f.mid - half, width: 1.5, height: half * 2),
      color(hue: 150 + Double(band) / Double(f.bars.count) * 220, alpha: f.alpha(at: x)))
  }
  drawRibbons(f, around: f.mid)
}

/// Four thin white sine lines drifting across the strip, fanned out around one height.
private func drawRibbons(_ f: SpectrumFrame, around center: CGFloat) {
  NSColor(white: 1, alpha: 0.5).setStroke()
  for ribbon in 0..<4 {
    let path = NSBezierPath()
    path.lineWidth = 0.6
    for x in stride(from: f.rect.minX, through: f.rect.maxX, by: 2) {
      let y = center + sin(Double(x) * 0.06 + f.time * 2 + Double(ribbon) * 0.5)
        * (2.5 + Double(ribbon) * 0.8) * f.scale
      x == f.rect.minX ? path.move(to: NSPoint(x: x, y: y)) : path.line(to: NSPoint(x: x, y: y))
    }
    path.stroke()
  }
}

// Bars stand on a floor line over a soft mirror, with white ribbons drifting along the floor.
private func drawReflection(_ f: SpectrumFrame) {
  let floor = f.rect.minY + f.rect.height * 0.42
  let room = f.rect.maxY - floor - 1
  for band in f.bars.indices {
    let x = f.x(of: band)
    let height = 1 + CGFloat(f.bars[band]) * room
    let mirror = min(height * 0.75, floor - f.rect.minY - 0.5)
    let hue = 300 - Double(band) / Double(f.bars.count) * 120
    fill(NSRect(x: x, y: floor, width: f.step * 0.6, height: height),
         color(hue: hue, saturation: 0.7, alpha: f.alpha(at: x)))
    fill(NSRect(x: x, y: floor - 0.5 - mirror, width: f.step * 0.6, height: mirror),
         color(hue: hue, saturation: 0.7, alpha: f.alpha(at: x) * 0.55))
  }
  drawRibbons(f, around: floor)
}

// Mirrored needles, blue behind the playhead and magenta ahead; rings pulse with the bass.
private func drawCenterPulse(_ f: SpectrumFrame) {
  for band in f.bars.indices {
    let x = f.x(of: band)
    let gap = abs(x - f.playedUntil)
    guard gap > 7 else { continue }
    let distance = gap / f.rect.width
    // A power under 1 lifts mid levels, so peaks read as spikes across the full strip height.
    let half = 0.5 + pow(CGFloat(f.bars[band]), 0.8) * (f.rect.height / 2 - 0.5)
    fill(NSRect(x: x, y: f.mid - half, width: 1, height: half * 2),
         color(hue: x < f.playedUntil ? 205 : 315, alpha: 0.35 + 0.65 * (1 - distance)))
  }
  let bass = CGFloat(f.bars.prefix(8).reduce(0, +) / 8)
  for ring in 0..<3 {
    let growth = (f.time * 12 + Double(ring) * 6).truncatingRemainder(dividingBy: 18) + 2
    let radius = growth * 0.35 * f.scale
    color(hue: 275, saturation: 0.65, alpha: (1 - growth / 20) * (0.4 + bass * 0.6)).setStroke()
    let circle = NSBezierPath(ovalIn: NSRect(
      x: f.playedUntil - radius, y: f.mid - radius, width: radius * 2, height: radius * 2))
    circle.lineWidth = 1
    circle.stroke()
  }
  let dot = 1.8 + bass * 1.2
  color(hue: 275, saturation: 0.75).setFill()
  NSBezierPath(ovalIn: NSRect(
    x: f.playedUntil - dot, y: f.mid - dot, width: dot * 2, height: dot * 2)).fill()
}

// Dense thin dashed columns around a flaring center line. A loop of neon hues scrolls across the
// strip over time, and some columns drip a sparse tail downward.
private func drawNeonDots(_ f: SpectrumFrame) {
  guard let context = NSGraphicsContext.current?.cgContext else { return }
  // Neon loop: yellow-green, green, cyan, blue, purple, magenta, pink; the last blends into the first.
  let anchors: [Double] = [70, 130, 185, 220, 270, 305, 330]
  let reach = f.rect.height / 2
  let count = f.bars.count
  // Twice as many columns as bands; the in-between ones are thinner and average their neighbours.
  for column in 0..<count * 2 {
    let band = column / 2
    let isMain = column % 2 == 0
    let level = isMain ? f.bars[band] : (f.bars[band] + f.bars[min(band + 1, count - 1)]) * 0.4
    let x = f.rect.minX + (CGFloat(column) + noise(column, 1) * 0.6) * f.step / 2
    let width: CGFloat = isMain ? 1 : 0.5
    let up = pow(CGFloat(level), 0.6) * reach
    let down = min(up * (0.5 + noise(column, 2) * 1.1), reach)
    guard up > 0.3 else { continue }

    // One pass through the loop across the strip, shifting one hue every 1.5 s.
    let position = (Double(column) / Double(count * 2) * Double(anchors.count) + f.time / 1.5)
      .truncatingRemainder(dividingBy: Double(anchors.count))
    let low = anchors[Int(position)]
    var high = anchors[(Int(position) + 1) % anchors.count]
    if high < low { high += 360 }
    let hue = low + (high - low) * position.truncatingRemainder(dividingBy: 1)
      + Double(noise(column, 3) - 0.5) * 70
    let alpha = max(f.alpha(at: x), 0.6)
    // One colour per column; brightness steps use the context alpha, which skips colour conversions.
    context.setFillColor(noise(column, 4) < 0.07
      ? CGColor(gray: 1, alpha: 1) : color(hue: hue, saturation: 0.65).cgColor)
    if isMain {
      context.setAlpha(alpha * 0.15)
      context.fill(CGRect(x: x - 0.5, y: f.mid - down, width: width + 1, height: up + down))
    }
    context.setAlpha(alpha)
    context.fill(dashes(x: x, width: width, from: f.mid, length: up, upward: true, seed: column))
    context.fill(dashes(x: x, width: width, from: f.mid, length: down, upward: false, seed: column))
    if noise(column, 5) < 0.2 {
      context.setAlpha(alpha * 0.6)
      let tail = stride(from: down + 1.5, to: reach, by: 1.5).map {
        CGRect(x: x, y: f.mid - $0, width: width, height: 0.5)
      }
      context.fill(tail)
    }
  }
  context.setAlpha(1)

  let clear = NSColor(hue: 0.75, saturation: 0.6, brightness: 1, alpha: 0)
  let violet = color(hue: 275, saturation: 0.6)
  let haze = color(hue: 285, saturation: 0.5, alpha: 0.35)
  NSGradient(colors: [clear, haze, color(hue: 285, saturation: 0.3, alpha: 0.6), haze, clear])?
    .draw(in: NSRect(x: f.rect.minX, y: f.mid - 1.5, width: f.rect.width, height: 3), angle: 0)
  NSGradient(colors: [clear, violet, .white, violet, clear])?
    .draw(in: NSRect(x: f.rect.minX, y: f.mid - 0.25, width: f.rect.width, height: 0.5), angle: 0)
}

/// One column's dashes: long near the center line, shrinking to dots and spreading out toward the tip.
private func dashes(
  x: CGFloat, width: CGFloat, from center: CGFloat, length: CGFloat, upward: Bool, seed: Int
) -> [CGRect] {
  var rects: [CGRect] = []
  var offset: CGFloat = 0
  while offset < length {
    let progress = offset / length
    let piece = min(max(0.5, (1 - progress) * 3 * (0.3 + noise(seed, 10 + rects.count))), length - offset)
    rects.append(CGRect(
      x: x, y: upward ? center + offset : center - offset - piece, width: width, height: piece))
    offset += piece + 0.5 + progress * 0.7
  }
  return rects
}

/// Stable pseudo-random value in 0..<1, so each column keeps its own look from frame to frame.
private func noise(_ a: Int, _ b: Int) -> CGFloat {
  var hash = UInt32(truncatingIfNeeded: a &* 73_856_093 ^ b &* 19_349_663)
  hash ^= hash >> 13
  hash = hash &* 0x5bd1_e995
  hash ^= hash >> 15
  return CGFloat(hash % 1000) / 1000
}

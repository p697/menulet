import Catalog
import Ink
import SwiftUI

/// The glass as it stands on one page of 跟着调: the film of the step, or a drawing where there is no film.
struct StepPicture: View {
    let demonstration: MixingPlan?
    /// Zero-based, the step whose glass this is.
    let index: Int
    let step: FollowPlan.Step
    let glassware: Glassware
    var active = true
    /// Shows how the step ended, with nothing to play.
    var still = false
    private var framing = Framing.measured(nil)
    @Environment(\.atelierCounter) private var counter
    @Environment(\.isStaticRender) private var isStatic
    @Environment(\.paperFold) private var fold

    private enum Framing {
        /// The film at its own height, within what is available.
        case measured(CGFloat?)
        /// Whatever room the page has left, the camera moved in on the glass.
        case filling
    }

    /// A drawing taller than this makes a glass wider than the words above it need.
    private static let tallestDrawing: CGFloat = 400
    /// Below this the glass is too small to read, and the page scrolls instead.
    static let leastHeight: CGFloat = 140

    init(demonstration: MixingPlan?, index: Int, step: FollowPlan.Step, glassware: Glassware, active: Bool = true, still: Bool = false) {
        self.demonstration = demonstration
        self.index = index
        self.step = step
        self.glassware = glassware
        self.active = active
        self.still = still
    }

    /// The renderer behind the film does not draw into a gallery sheet.
    private var film: (plan: MixingPlan, interval: ClosedRange<Double>)? {
        guard !isStatic, let demonstration, let interval = demonstration.storyboard.interval(forStep: index) else { return nil }
        return (demonstration, interval)
    }

    /// A film keeps its own height and controls, and needs more room than a drawing.
    var hasFilm: Bool { film != nil }

    var filling: StepPicture { framed(.filling) }

    private func framed(_ framing: Framing) -> StepPicture {
        var copy = self
        copy.framing = framing
        return copy
    }

    var body: some View {
        switch framing {
        case .measured(let height):
            picture(availableHeight: height)
        case .filling:
            GeometryReader { room in
                picture(availableHeight: room.size.height, closeUp: true)
                    .frame(maxHeight: film == nil ? Self.tallestDrawing : nil)
                    .frame(width: room.size.width, height: room.size.height)
            }
        }
    }

    @ViewBuilder private func picture(availableHeight: CGFloat?, closeUp: Bool = false) -> some View {
        if let film {
            MixingFilm(plan: film.plan, interval: film.interval, compact: true, closeUp: closeUp, still: still,
                       active: active, availableHeight: availableHeight)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(still ? "mixing.taste" : "mixing.step.\(index)")
        } else if !isStatic, let painting = counter?(glassware, step.servingIce, step.glass, .step(step.tool)) {
            painting
        } else {
            CounterScene(glass: glassware, drink: step.glass, tool: step.tool, seed: UInt64(index + 1))
                .padding(.horizontal, closeUp ? 24 : 0)
        }
    }

    /// CounterScene reserves a fifth of its height above the glass for tools.
    /// Center the painted glass, not that transparent margin. Film frames already
    /// center their own subjects.
    func centered(in size: CGSize) -> some View {
        // A page to itself on iPhone Duo; beside the words it leaves them some air.
        let height = min(480, size.width * (fold == PaperFold() ? 0.77 : 1.12), size.height)
        let margin = film == nil && (counter == nil || isStatic) ? height * (1 - CounterScene.glassShare) : 0
        return framed(.measured(height))
            .frame(width: size.width, height: height)
            .offset(y: -min(margin, size.height - height) / 2)
            .frame(width: size.width, height: size.height)
    }
}

/// A page of 跟着调 on anything but a folded iPhone Duo: the words, then the glass in all the room they leave.
struct StepSheet<Words: View>: View {
    let picture: StepPicture
    /// True where the glass shares a phone's page with the words, which then give up some of their size to it.
    @ViewBuilder let words: (_ tight: Bool) -> Words
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.paperFold) private var fold

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let roomy = size.width >= 600 && size.height >= 500
            if size.width >= 820 && size.width >= size.height && !typeSize.isAccessibilitySize {
                // An open spread on a wide table. Keep the phone's landscape layout.
                InkScroll {
                    HStack(alignment: roomy ? .center : .top, spacing: 24) {
                        column(tight: false).padding(.bottom, 16).frame(width: min(460, size.width * 0.43))
                        if roomy {
                            picture.centered(in: CGSize(width: min(1180, size.width) - 24 - min(460, size.width * 0.43),
                                                        height: min(540, size.height - 32)))
                        } else {
                            picture.frame(maxWidth: .infinity).frame(height: 360).padding(.top, 28)
                        }
                    }
                    .frame(maxWidth: 1180, minHeight: roomy ? size.height - 16 : nil)
                    .frame(maxWidth: .infinity)
                }
            } else {
                ViewThatFits(in: .vertical) {
                    if roomy {
                        VStack(alignment: .leading, spacing: 0) {
                            column(tight: false)
                            Group {
                                if picture.hasFilm, fold == PaperFold() { picture.filling } else {
                                    GeometryReader { room in picture.centered(in: room.size) }
                                }
                            }
                            .frame(minHeight: picture.hasFilm ? 288 : 188)
                            .padding(.top, 16)
                            .padding(.horizontal, 24)
                        }
                        .padding(.bottom, 16)
                    } else {
                        VStack(alignment: .leading, spacing: 0) {
                            column(tight: true)
                            picture.filling
                                .frame(minHeight: StepPicture.leastHeight, idealHeight: StepPicture.leastHeight, maxHeight: .infinity)
                                .padding(.top, 12)
                        }
                        .padding(.bottom, 12)
                    }
                    // Too many words for one page: they stay legible, and the glass waits below them.
                    InkScroll {
                        VStack(alignment: .leading, spacing: 0) {
                            column(tight: !roomy)
                            picture.filling.frame(height: roomy ? 400 : 300).padding(.top, 16)
                        }
                        .padding(.bottom, 24)
                    }
                }
                .frame(maxWidth: roomy ? 850 : nil)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func column(tight: Bool) -> some View {
        words(tight)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 24)
    }
}

/// Moves in on the glass. The film's camera leaves half its picture above the rim, for bottles that come in from the
/// top. In a low strip that would shrink the glass, so the picture is drawn taller than the strip and its head fades out.
struct FilmCloseUp<Scene: View>: View {
    /// How much taller than the strip the picture may be before the rim itself would be cut.
    let reach: CGFloat
    /// The picture's full height: on a phone, where an old-fashioned glass is about 190 points wide.
    var tallest: CGFloat = 460
    @ViewBuilder let scene: Scene

    var body: some View {
        GeometryReader { strip in
            // The renderer draws nothing taller than 3:4.
            let height = min(strip.size.height * reach, strip.size.width * 4 / 3, max(strip.size.height, tallest))
            let cut = height > strip.size.height + 1
            scene
                .frame(width: strip.size.width, height: height)
                .frame(width: strip.size.width, height: strip.size.height, alignment: .bottom)
                // A bottle leaning in from beyond the picture fades into the page rather than ending at a line.
                .mask { PictureEdges(top: cut ? 32 : 0, side: max(36, strip.size.width * 0.12)) }
        }
        .frame(maxHeight: tallest)
    }
}

/// A mask that lets a picture go at its head and sides, so nothing in it ends at a line.
struct PictureEdges: View {
    /// Zero keeps the edge as it is.
    let top: CGFloat
    let side: CGFloat

    var body: some View {
        GeometryReader { picture in
            let side = min(0.2, side / max(picture.size.width, 1)), top = min(0.5, top / max(picture.size.height, 1))
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: side),
                                   .init(color: .black, location: 1 - side), .init(color: .clear, location: 1)],
                           startPoint: .leading, endPoint: .trailing)
                .mask {
                    LinearGradient(stops: [.init(color: top > 0 ? .clear : .black, location: 0), .init(color: .black, location: top)],
                                   startPoint: .top, endPoint: .bottom)
                }
        }
    }
}

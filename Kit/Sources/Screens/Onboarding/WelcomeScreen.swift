import Catalog
import Ink
import SwiftUI

/// First launch: a painted invitation, the brand signature, and a single way in that doubles
/// as the age check.
public struct WelcomeScreen: View {
    public struct Actions {
        /// The user confirmed they are of drinking age.
        public var start: () -> Void

        public init(start: @escaping () -> Void) { self.start = start }
    }

    /// The legal drinking age where the reader lives; nil when the region is unknown, so the copy names no age.
    let drinkingAge: Int?
    /// How many drinks the app knows, said in round hundreds ("400+").
    let drinkCount: Int
    let actions: Actions
    @State private var appeared = false
    @Environment(\.inkTheme) private var theme
    @Environment(\.isStaticRender) private var isStatic
    @Environment(\.dynamicTypeSize) private var typeSize
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    public init(drinkingAge: Int? = Market.drinkingAge, drinkCount: Int = Catalog.shared.drinks.count, actions: Actions) {
        self.drinkingAge = drinkingAge
        self.drinkCount = drinkCount
        self.actions = actions
    }

    /// Static renders show the finished composition; the app plays the entrance once.
    private var revealed: Bool { appeared || isStatic }

    /// Large text needs the room for the words, so the drawing stays small.
    private var heroHeight: (min: CGFloat, max: CGFloat) {
        if typeSize.isAccessibilitySize { return (110, 110) }
        #if os(iOS)
        if sizeClass == .regular { return (150, 354) }
        #endif
        return (150, 262)
    }

    public var body: some View {
        // The drawing and the promise sit centred above the way in; the button never scrolls away.
        FillOrScroll {
            VStack(spacing: 0) {
                Spacer(minLength: 8)
                HStack(spacing: 14) {
                    FolioRule().frame(maxWidth: 42)
                    BrandWordmark(size: typeSize.isAccessibilitySize ? 29 : 48)
                    FolioRule().frame(maxWidth: 42)
                }
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .rise(revealed, delay: 0)
                .padding(.bottom, 10)
                // Gets first claim on spare height, so short screens shrink the drawing rather than the words.
                WelcomeHero(revealed: revealed)
                    .frame(minHeight: heroHeight.min, idealHeight: heroHeight.min, maxHeight: heroHeight.max)
                    .layoutPriority(1)
                promise
                    .rise(revealed, delay: 0.45)
                    .padding(.top, 16)
                Spacer(minLength: 8)
            }
            .padding(.horizontal, 22)
        }
        .inkBottomBar {
            VStack(spacing: 14) {
                Button(action: actions.start) {
                    Text(verbatim: drinkingAge.map { L10n.count("我已年满 {0} 岁，进来坐", $0) } ?? L10n.tr("我已到法定饮酒年龄，进来坐"))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.ink)
                Text(drinkingAge.map { L10n.count("未满 {0} 岁请不要使用小酒单 · 酒后请不要开车", $0) }
                    ?? L10n.tr("未到法定饮酒年龄请不要使用小酒单 · 酒后请不要开车"))
                    .font(InkFont.caption(13))
                    .foregroundStyle(theme.inkSoft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: 500)
        }
        .background(PaperBackground())
        .onAppear { appeared = true }
    }

    /// The promise stays in the reader’s language, with an English subtitle where useful.
    private var promise: some View {
        VStack(spacing: 12) {
            title
            if !typeSize.isAccessibilitySize, L10n.showsEnglishEcho(Self.tagline) {
                Text(verbatim: Self.tagline)
                    .font(InkFont.english(18))
                    .foregroundStyle(theme.inkSoft)
                    .multilineTextAlignment(.center)
                    .accessibilityHidden(true)
            }
            facts.padding(.top, 4)
        }
    }

    private static let tagline = "A little menu for the bar at home"

    /// Instrument Serif evens out its own lines, so the translation's line break is only kept for other scripts.
    @ViewBuilder private var title: some View {
        let text = L10n.tr("家里有什么酒\n今晚就调什么")
        Group {
            if InkFont.isLatin {
                BalancedText(text.replacingOccurrences(of: "\n", with: " "), alignment: .center, evenLines: true) { titleStyle($0) }
            } else {
                titleStyle(Text(text)).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityAddTraits(.isHeader)
    }

    private func titleStyle(_ text: Text) -> some View {
        text
            .font(InkFont.display())
            .lineSpacing(InkFont.isLatin ? 0 : 8)
            .multilineTextAlignment(.center)
            .foregroundStyle(theme.ink)
    }

    /// Free to start; the optional lifetime purchase is described where its features are used.
    private var facts: some View {
        let free = L10n.tr("免费开始")
        let items = [L10n.count("{0} 多款酒", drinkCount / 100 * 100), free, L10n.tr("不用订阅"), L10n.tr("不用注册")]
        let line = { (item: String) in Text(verbatim: item).font(InkFont.caption(14)).foregroundStyle(theme.inkSoft) }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    if index > 0 { line(" · ") }
                    if item == free {
                        line(item).background(alignment: .bottom) {
                            HandUnderline(color: theme.ink.opacity(0.55), seed: 23).offset(y: 6)
                        }
                    } else {
                        line(item)
                    }
                }
            }
            .fixedSize()
            line(items.joined(separator: " · ")).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(items.joined(separator: L10n.clauseSeparator))
    }
}

/// A watercolor window by day, a lamp-lit home bar at night. The hand-drawn glasses are the offline fallback.
/// Drawn at `height` and scaled down to whatever height it is given.
struct WelcomeHero: View {
    let revealed: Bool
    @Environment(\.inkTheme) private var theme

    static let height: CGFloat = 300

    private static let coupe = DrinkSpec(glass: .coupe, look: DrinkLook(colors: ["#E58F8A", "#F0B3A6"], opacity: 0.7, foam: true, fill: 0.8),
                                         ice: .none, garnish: [.cherry], seed: 301)
    private static let highball = DrinkSpec(glass: .highball, look: DrinkLook(colors: ["#DDEBC4", "#EEF3DC"], opacity: 0.42, bubbles: true, fill: 0.86),
                                            ice: .cubes, garnish: [.mint, .limeWheel], seed: 302)
    private static let rocks = DrinkSpec(glass: .rocks, look: DrinkLook(colors: ["#9E1B22", "#C2302B"], opacity: 0.82, fill: 0.68),
                                         ice: .bigCube, garnish: [.orangeTwist], seed: 303)

    var body: some View {
        Group {
            if CoastArt.available {
                FolioPlate(theme.isNight ? "post2" : "post1")
                    .frame(maxWidth: 540, maxHeight: 354)
                    .rise(revealed, delay: 0.1)
            } else {
                GeometryReader { proxy in
                    glasses
                        .frame(width: proxy.size.width, height: Self.height)
                        .scaleEffect(min(1, proxy.size.height / Self.height), anchor: .bottom)
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottom)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private var glasses: some View {
        ZStack(alignment: .bottom) {
            ColorWash(hex: "#E9B65C", seed: 17)
                .frame(width: 260, height: 260)
                .offset(x: -8, y: -30)
                .opacity(revealed ? 1 : 0)
                .animation(.easeOut(duration: 0.8), value: revealed)
            HStack(alignment: .bottom, spacing: -46) {
                DrinkIllustration(Self.coupe).frame(width: 136, height: 190).rise(revealed, delay: 0.1)
                DrinkIllustration(Self.highball).frame(width: 160, height: 224).rise(revealed, delay: 0).zIndex(-1)
                DrinkIllustration(Self.rocks).frame(width: 124, height: 174).rise(revealed, delay: 0.2)
            }
            .padding(.bottom, 4)
            HandRule(seed: 77, color: theme.ink.opacity(0.75))
                .frame(width: 300)
        }
    }
}

private struct Entrance: ViewModifier {
    let revealed: Bool
    let delay: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let moving = !revealed && !reduceMotion
        content
            .opacity(revealed ? 1 : 0)
            .offset(y: moving ? 14 : 0)
            .animation(reduceMotion ? nil : .spring(duration: 0.7, bounce: 0.15).delay(delay),
                       value: revealed)
    }
}

private extension View {
    /// Fades up into place.
    func rise(_ revealed: Bool, delay: Double) -> some View { modifier(Entrance(revealed: revealed, delay: delay)) }
}

import Catalog
import Engine
import Ink
import SwiftUI

/// A small extra page of the menu: one purchase, two concrete benefits, no countdown or invented discount.
public struct PlusPaywallScreen: View {
    public enum Reason: Sendable { case general, alcoholFree, recipes }
    public struct Model: Sendable {
        public var reason: Reason
        public var price: String?
        public var loading: Bool
        public var busy: Bool
        public var purchased: Bool
        public var unavailable: Bool
        public var message: String?
        public init(reason: Reason = .general, price: String? = nil, loading: Bool = false, busy: Bool = false,
                    purchased: Bool = false, unavailable: Bool = false, message: String? = nil) {
            self.reason = reason; self.price = price; self.loading = loading; self.busy = busy
            self.purchased = purchased; self.unavailable = unavailable; self.message = message
        }
    }
    public struct Actions {
        public var purchase: () -> Void
        public var restore: () -> Void
        public var retry: () -> Void
        public var done: () -> Void
        public init(purchase: @escaping () -> Void, restore: @escaping () -> Void, retry: @escaping () -> Void,
                    done: @escaping () -> Void = {}) {
            self.purchase = purchase; self.restore = restore; self.retry = retry; self.done = done
        }
    }
    /// Passed only by the bar that still owns the unsaved recipe.
    public struct Creation {
        let name: String
        let portrait: AnyView

        @MainActor public init<Portrait: View>(_ name: String, @ViewBuilder portrait: () -> Portrait) {
            self.name = name
            self.portrait = AnyView(portrait())
        }
    }

    let creation: Creation?
    let model: Model
    let actions: Actions
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.isStaticRender) private var isStatic

    public init(model: Model, actions: Actions, creation: Creation? = nil) {
        self.model = model
        self.actions = actions
        self.creation = model.reason == .recipes ? creation : nil
    }

    public var body: some View {
        InkScroll {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text("MENULET").tracking(3)
                    Text("PLUS").foregroundStyle(theme.accent)
                }
                .font(InkFont.caption(12))
                .padding(.top, 14)
                .accessibilityLabel("Menulet Plus")
                if !typeSize.isAccessibilitySize { illustration.padding(.top, 6) }
                Text(verbatim: model.purchased ? L10n.tr("谢谢你，添上这一页。")
                    : creation?.name ?? L10n.tr("好时光，再添几页。"))
                    .font(InkFont.title(32))
                    .foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.center)
                    .padding(.top, typeSize.isAccessibilitySize ? 24 : 0)
                    .accessibilityAddTraits(.isHeader)
                if model.purchased {
                    Text(L10n.tr("已解锁无酒精专题和不限量个人配方。"))
                        .font(InkFont.body(15))
                        .foregroundStyle(theme.inkSoft)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.center)
                        .padding(.top, 12)
                }
                VStack(alignment: .leading, spacing: 20) {
                    let alcoholFree = benefit(.tonight, title: Self.alcoholFreeTitle, note: L10n.tr("没有酒精，也值得认真调一杯。"))
                    let recipes = benefit(.journal, title: L10n.tr("不限量的个人配方"),
                                          note: model.purchased ? nil : L10n.tr("前两款个人配方免费，买断后继续收藏自己的创作。"))
                    if model.reason == .recipes {
                        recipes
                        alcoholFree
                    } else {
                        alcoholFree
                        recipes
                    }
                }
                .padding(.top, 28)
                .padding(.bottom, 22)
                if isStatic { checkout }
            }
            .padding(.horizontal, 28)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !isStatic { checkout.padding(.horizontal, 24).background(PaperBackground()) }
        }
        .background(PaperBackground())
    }

    /// Counted the way the page itself lists them: one for each drink, however many recipes it has.
    static let alcoholFreeCount: Int = {
        let catalog = Catalog.shared, estimator = StrengthEstimator(catalog: catalog)
        return Set(catalog.drinks.filter { estimator.estimate($0).confirmsAlcoholFree($0) }.map(\.cocktailID)).count
    }()

    private static var alcoholFreeTitle: String {
        L10n.tr("无酒精专题") + " · " + (L10n.isChinese ? "\(alcoholFreeCount) 款" : String(alcoholFreeCount))
    }

    /// Three from the page being sold, unlike one another in colour and in glass.
    private static let samples = ["na_italian_spritz", "virgin_mojito", "shirley_temple"]

    @ViewBuilder private var illustration: some View {
        if let creation {
            creation.portrait
        } else if model.reason != .recipes {
            DrinkPortraits(Self.samples.compactMap(Catalog.shared.recipe))
                .frame(height: 176)
                .padding(.top, 12)
        } else if CoastArt.available {
            FolioPlate("post3")
                .frame(height: 166)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
        } else {
            recipeCard
        }
    }

    private var recipeCard: some View {
        ZStack {
            PortraitLight(hex: "#D1BC86").frame(width: 242, height: 120).offset(y: 24)
            // The same living recipe illustrations as the menu, framed like a loose recipe card.
            ZStack {
                Rectangle().fill(theme.paper)
                HandFrame(seed: 73, color: theme.inkFaint)
                VStack(alignment: .leading, spacing: 12) {
                    HandRule(seed: 51, color: theme.inkFaint)
                    HandRule(seed: 52, color: theme.inkFaint).padding(.trailing, 16)
                    HandRule(seed: 53, color: theme.inkFaint).padding(.trailing, 7)
                }.padding(15)
            }
            .frame(width: 86, height: 114)
            .rotationEffect(.degrees(9)).offset(x: 69, y: 11)
            DrinkPortraits(["virgin_mojito", "shirley_temple"].compactMap(Catalog.shared.recipe))
                .frame(width: 214, height: 164).offset(x: -23, y: 2)
            Text("+").font(InkFont.hand(36)).foregroundStyle(theme.accent).rotationEffect(.degrees(-8)).offset(x: 114, y: -50)
        }
        .frame(height: 186)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    private func benefit(_ glyph: InkGlyph, title: String, note: String? = nil) -> some View {
        HStack(alignment: .top, spacing: 16) {
            InkGlyphView(glyph, lineWidth: 1.2).frame(width: 30, height: 34).padding(.top, 2).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(InkFont.headline(19)).foregroundStyle(theme.ink)
                if let note { Text(note).font(InkFont.body(14)).foregroundStyle(theme.inkSoft).lineSpacing(3) }
            }.fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var checkout: some View {
        VStack(spacing: 4) {
            HandRule(seed: 819, color: theme.inkFaint).padding(.bottom, 12)
            if let message = model.message {
                Text(message).font(InkFont.body(14)).foregroundStyle(theme.ink)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 8).accessibilityIdentifier("plus.message")
            }
            if model.purchased {
                Button(L10n.tr("已买断"), action: actions.done).buttonStyle(.inkSecondary).accessibilityIdentifier("plus.owned")
            } else if model.unavailable {
                Text(L10n.tr("暂时不可用"))
                    .font(InkFont.body(14)).foregroundStyle(theme.inkSoft).multilineTextAlignment(.center)
                Button(L10n.tr("重试"), action: actions.retry).buttonStyle(.inkSecondary).disabled(model.loading || model.busy)
                    .accessibilityIdentifier("plus.retry")
            } else {
                Button(action: actions.purchase) {
                    HStack(spacing: 10) {
                        if model.busy || model.loading { ProgressView().tint(theme.paper) }
                        Text(model.busy ? L10n.tr("正在处理…") : model.price.map { L10n.tr("一次买断 · {0}", $0) } ?? L10n.tr("正在读取价格…"))
                            .fixedSize(horizontal: false, vertical: true)
                    }.frame(maxWidth: .infinity)
                }
                .buttonStyle(.ink)
                .disabled(model.price == nil || model.busy || model.loading)
                .accessibilityIdentifier("plus.purchase")
            }
            Text(L10n.tr("一次付款，不用订阅。"))
                .font(InkFont.caption(13)).foregroundStyle(theme.inkSoft).padding(.top, 5)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) { restoreButton; legalLinks }.fixedSize(horizontal: true, vertical: false)
                VStack(spacing: 0) { restoreButton; legalLinks }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    private var restoreButton: some View {
        Button(L10n.tr("恢复购买"), action: actions.restore)
            .buttonStyle(.inkQuiet).disabled(model.busy).accessibilityIdentifier("plus.restore")
    }

    private var legalLinks: some View {
        HStack(spacing: 6) {
            websiteLink(L10n.tr("隐私政策"), path: "privacy")
            Text(" · ").accessibilityHidden(true)
            websiteLink(L10n.tr("用户条款"), path: "terms")
        }
        .font(InkFont.caption(12)).foregroundStyle(theme.inkSoft)
    }

    @ViewBuilder private func websiteLink(_ title: String, path: String) -> some View {
        if isStatic { Text(title).frame(minHeight: 44) }
        else {
            Link(title, destination: URL(string: "https://menulet.app/" + path + (L10n.isChinese ? "?lang=zh-Hans" : ""))!)
                .frame(minHeight: 44)
        }
    }
}

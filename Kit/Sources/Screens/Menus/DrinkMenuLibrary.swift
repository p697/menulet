import Catalog
import Engine
import Ink
import SwiftUI

public struct DrinkMenuLibrary: View {
    public struct Actions {
        public var open: (DrinkMenu) -> Void
        public var create: () -> Void
        public var duplicate: (DrinkMenu) -> Void
        public var pin: (DrinkMenu) -> Void
        public var archive: (DrinkMenu) -> Void
        public var delete: (DrinkMenu) -> Void
        public var fromBar: (() -> Void)?
        public var order: ((DrinkMenu) -> Void)?
        public init(open: @escaping (DrinkMenu) -> Void, create: @escaping () -> Void,
                    duplicate: @escaping (DrinkMenu) -> Void, pin: @escaping (DrinkMenu) -> Void,
                    archive: @escaping (DrinkMenu) -> Void, delete: @escaping (DrinkMenu) -> Void,
                    fromBar: (() -> Void)? = nil) {
            self.fromBar = fromBar
            self.open = open; self.create = create; self.duplicate = duplicate; self.pin = pin; self.archive = archive; self.delete = delete
        }
    }
    let menus: [DrinkMenu]
    let archived: Bool
    let actions: Actions
    @Environment(\.inkTheme) private var theme

    public init(menus: [DrinkMenu], archived: Bool = false, actions: Actions) {
        self.menus = DrinkMenu.sorted(menus, archived: archived); self.archived = archived; self.actions = actions
    }

    public var body: some View {
        InkScroll {
            MenuColumn(pinsHeaders: false) {
                TabPageHeader(archived ? L10n.tr("已归档") : L10n.tr("酒单")) { EmptyView() }
                if !archived {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) { creationTools }.fixedSize(horizontal: true, vertical: false)
                        VStack(spacing: 8) { creationTools }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, menus.isEmpty ? 20 : 6)
                }
                if !menus.isEmpty { FolioRule().padding(.top, 5) }
                if menus.isEmpty {
                    VStack(spacing: 20) {
                        if CoastArt.available {
                            FolioPlate("post1").frame(height: 156)
                        } else {
                            Image(systemName: "menucard").font(.system(size: 44, weight: .ultraLight)).foregroundStyle(theme.inkSoft)
                        }
                        Text(archived ? L10n.tr("还没有归档的酒单") : L10n.tr("为下一次相聚，写一份酒单"))
                            .font(InkFont.title(23)).multilineTextAlignment(.center)
                        if !archived {
                            Text(L10n.tr("从手边的原料开始，或直接加入喜欢的酒和自己的特调。"))
                                .font(InkFont.body(15)).foregroundStyle(theme.inkSoft).multilineTextAlignment(.center)
                        }
                    }.frame(maxWidth: .infinity).padding(.vertical, 70)
                } else {
                    ForEach(menus) { menu in
                        MenuDocumentRow(menu: menu, archived: archived, actions: actions)
                            .padding(.vertical, 19)
                        HandRule(seed: InkRandom.hash(menu.id.uuidString), color: theme.inkFaint)
                    }
                }
            }
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 22).padding(.top, 22).padding(.bottom, 32)
        }
        .background(PaperBackground())
        .foregroundStyle(theme.ink)
    }

    @ViewBuilder private var creationTools: some View {
        if let fromBar = actions.fromBar {
            Button(action: fromBar) {
                Label(L10n.tr("用酒柜生成"), systemImage: "sparkles").labelStyle(InkLabelStyle())
            }
            .buttonStyle(.ink)
            .accessibilityIdentifier("menus.from-bar")
        }
        Button(action: actions.create) {
            Label(L10n.tr("新建酒单"), systemImage: "plus").labelStyle(InkLabelStyle())
        }
        .buttonStyle(InkButtonStyle(menus.isEmpty && actions.fromBar == nil ? .primary : .quiet))
        .accessibilityIdentifier("menus.list-create")
    }
}

private struct MenuDocumentRow: View {
    let menu: DrinkMenu
    let archived: Bool
    let actions: DrinkMenuLibrary.Actions
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.inkTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 18) {
            if !typeSize.isAccessibilitySize {
                Button { actions.open(menu) } label: {
                    MenuBooklet(menu: menu).frame(width: 106, height: 143)
                }
                .buttonStyle(.plain)
                .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .top, spacing: 2) {
                    Button { actions.open(menu) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 5) {
                                if menu.isPinned { Image(systemName: "pin.fill").accessibilityLabel(L10n.tr("常用")) }
                                Text(menu.isDraft ? L10n.tr("草稿") : L10n.tr("酒款：{0}", menu.drinks.count))
                                if !DefaultDrinkMenus.isUnedited(menu) {
                                    Text(verbatim: "· " + L10n.date(menu.date ?? menu.modifiedAt, template: "MMMd"))
                                }
                            }
                            .font(InkFont.caption(13)).foregroundStyle(theme.inkSoft)
                            BalancedText(menu.displayTitle, evenLines: true) { $0.font(InkFont.title(22)) }
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("menus.open.\(menu.id)")
                    MenuDocumentActions(menu: menu, actions: actions)
                }
                if !menu.subtitle.isEmpty {
                    Text(verbatim: menu.subtitle).font(InkFont.body(14)).foregroundStyle(theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 3)
                }
                if !archived, !menu.drinks.isEmpty, let order = actions.order {
                    Button { order(menu) } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "menucard").font(.system(size: 15))
                            Text(L10n.tr("给朋友点酒")).font(InkFont.headline(16))
                            Image(systemName: "arrow.forward").font(.system(size: 13))
                        }
                        .foregroundStyle(theme.accent)
                        .frame(minHeight: 44, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("menus.order.\(menu.id)")
                    .accessibilityHint(Text(verbatim: menu.displayTitle))
                }
            }
        }
    }
}

/// A bound miniature. Its two illustrations and single drink are independent
/// of the poster layout, so a long menu never renders a poster for its row.
private struct MenuBooklet: View {
    let menu: DrinkMenu
    @Environment(\.inkTheme) private var theme

    var body: some View {
        ZStack {
            Rectangle().fill(theme.paperShade)
                .overlay(Rectangle().strokeBorder(theme.ink.opacity(0.26), lineWidth: 0.5))
                .offset(x: 2, y: 2)
            Rectangle().fill(theme.paper)
                .overlay(Rectangle().strokeBorder(theme.ink.opacity(0.46), lineWidth: 0.6))
                .overlay(Rectangle().strokeBorder(theme.accent.opacity(0.43), lineWidth: 0.6).padding(5))
                .overlay(alignment: .leading) {
                    LinearGradient(colors: [theme.ink.opacity(0.18), .clear, theme.ink.opacity(0.09)],
                                   startPoint: .leading, endPoint: .trailing).frame(width: 6)
                }
            VStack(spacing: 3) {
                Text(verbatim: Brand.wordmark).font(.custom(InkFont.serif, fixedSize: 21))
                if CoastArt.available {
                    FolioPlate(menu.frontispiece).frame(width: 89, height: 62)
                }
                if !menu.drinks.isEmpty {
                    DrinkPortraits(menu.drinks.prefix(3).map { $0.snapshot.recipe })
                        .frame(width: 85, height: 41)
                }
            }
            .offset(x: 2)
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.14), radius: 4, x: 1, y: 3)
        .rotationEffect(.degrees(-2))
        .contentShape(.rect)
    }
}

/// Keep each confirmation owned by its row, so iOS anchors it to that row's menu button.
private struct MenuDocumentActions: View {
    let menu: DrinkMenu
    let actions: DrinkMenuLibrary.Actions
    @State private var confirmingDelete = false
    @Environment(\.isStaticRender) private var isStatic

    private var glyph: some View {
        Image(systemName: "ellipsis").frame(minWidth: 44, minHeight: 44).contentShape(.rect)
    }

    var body: some View {
        if isStatic {
            glyph
        } else {
            PaperMenu {
                Button(L10n.tr("复制酒单"), systemImage: "doc.on.doc") { actions.duplicate(menu) }
                Button(menu.isPinned ? L10n.tr("取消置顶") : L10n.tr("置顶"), systemImage: menu.isPinned ? "pin.slash" : "pin") { actions.pin(menu) }
                Button(menu.isArchived ? L10n.tr("移出归档") : L10n.tr("归档"), systemImage: "archivebox") { actions.archive(menu) }
                Button(L10n.tr("删除"), systemImage: "trash", role: .destructive) { confirmingDelete = true }
            } label: {
                glyph
            }
            .accessibilityLabel(L10n.tr("管理酒单"))
            .accessibilityIdentifier("menus.actions.\(menu.id)")
            .confirmationDialog(L10n.tr("删除这份酒单？"), isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button(L10n.tr("删除"), role: .destructive) { actions.delete(menu) }
            } message: { Text(L10n.tr("酒单中的原配方会保留。")) }
        }
    }
}

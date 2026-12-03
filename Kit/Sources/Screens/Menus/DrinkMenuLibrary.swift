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
        public init(open: @escaping (DrinkMenu) -> Void, create: @escaping () -> Void,
                    duplicate: @escaping (DrinkMenu) -> Void, pin: @escaping (DrinkMenu) -> Void,
                    archive: @escaping (DrinkMenu) -> Void, delete: @escaping (DrinkMenu) -> Void) {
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
            VStack(alignment: .leading, spacing: 24) {
                if menus.isEmpty {
                    VStack(spacing: 20) {
                        Image(systemName: "menucard").font(.system(size: 44, weight: .ultraLight)).foregroundStyle(theme.inkSoft)
                        Text(archived ? L10n.tr("还没有归档的酒单") : L10n.tr("为下一次相聚，写一份酒单"))
                            .font(InkFont.title(23)).multilineTextAlignment(.center)
                        if !archived {
                            Text(L10n.tr("从手边的原料开始，或直接加入喜欢的酒和自己的特调。"))
                                .font(InkFont.body(15)).foregroundStyle(theme.inkSoft).multilineTextAlignment(.center)
                        }
                    }.frame(maxWidth: .infinity).padding(.vertical, 70)
                } else {
                    ForEach(menus) { menu in
                        HStack(alignment: .top, spacing: 8) {
                            Button { actions.open(menu) } label: { MenuDocumentRow(menu: menu) }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("menus.open.\(menu.id)")
                            MenuDocumentActions(menu: menu, actions: actions)
                        }
                        HandRule(seed: InkRandom.hash(menu.id.uuidString), color: theme.inkFaint)
                    }
                }
                if !archived {
                    Button(action: actions.create) {
                        Label(L10n.tr("新建酒单"), systemImage: "plus").frame(maxWidth: .infinity, minHeight: 28)
                    }
                    .buttonStyle(.ink)
                    .accessibilityIdentifier("menus.list-create")
                    .padding(.top, menus.isEmpty ? 0 : 8)
                }
            }
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 22).padding(.top, 22).padding(.bottom, 32)
        }
        .background(PaperBackground())
        .foregroundStyle(theme.ink)
    }
}

private struct MenuDocumentRow: View {
    let menu: DrinkMenu
    @Environment(\.inkTheme) private var theme

    var body: some View {
        HStack(spacing: 18) {
            VStack(spacing: 6) {
                Text(verbatim: "MENU").font(InkFont.caption(9)).tracking(2)
                if let recipe = menu.drinks.first?.snapshot.recipe {
                    DrinkIllustration(recipe).frame(width: 48, height: 64)
                } else {
                    Image(systemName: "pencil.line").font(.system(size: 25, weight: .ultraLight)).frame(width: 48, height: 64)
                }
                HandRule(seed: 87, color: theme.inkFaint).frame(width: 34)
            }
            .padding(12).foregroundStyle(menu.style == .paper ? InkTheme.day.ink : InkTheme.night.ink).background(PaperBackground())
            .overlay(HandFrame(seed: 48, color: menu.style == .paper ? InkTheme.day.inkFaint : InkTheme.night.inkFaint))
            .environment(\.inkTheme, menu.artworkTheme(following: theme))
            .rotationEffect(.degrees(menu.style == .paper ? -3 : 2))
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                if menu.isPinned { Label(L10n.tr("常用"), systemImage: "pin.fill").font(InkFont.caption(11)).foregroundStyle(theme.inkSoft) }
                Text(menu.displayTitle).font(InkFont.title(22)).fixedSize(horizontal: false, vertical: true)
                Text(menu.isDraft ? L10n.tr("草稿") : L10n.tr("酒款：{0}", menu.drinks.count))
                    .font(InkFont.caption(13)).foregroundStyle(theme.inkSoft)
                if DefaultDrinkMenus.isUnedited(menu) {
                    Text(menu.subtitle).font(InkFont.caption(13)).foregroundStyle(theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                } else if let date = menu.date {
                    Text(verbatim: L10n.date(date, template: "MMMd")).font(InkFont.caption(12)).foregroundStyle(theme.inkSoft)
                } else {
                    Text(verbatim: L10n.date(menu.modifiedAt, template: "MMMd"))
                        .font(InkFont.caption(12)).foregroundStyle(theme.inkFaint)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
    }
}

/// Keep each confirmation owned by its row, so iOS anchors it to that row's menu button.
private struct MenuDocumentActions: View {
    let menu: DrinkMenu
    let actions: DrinkMenuLibrary.Actions
    @State private var confirmingDelete = false
    @Environment(\.isStaticRender) private var isStatic

    var body: some View {
        if isStatic {
            Image(systemName: "ellipsis").frame(width: 40, height: 44)
        } else {
            Menu {
                Button(L10n.tr("复制酒单"), systemImage: "doc.on.doc") { actions.duplicate(menu) }
                Button(menu.isPinned ? L10n.tr("取消置顶") : L10n.tr("置顶"), systemImage: menu.isPinned ? "pin.slash" : "pin") { actions.pin(menu) }
                Button(menu.isArchived ? L10n.tr("移出归档") : L10n.tr("归档"), systemImage: "archivebox") { actions.archive(menu) }
                Button(L10n.tr("删除"), systemImage: "trash", role: .destructive) { confirmingDelete = true }
            } label: {
                Image(systemName: "ellipsis").frame(width: 40, height: 44).contentShape(.rect)
            }
            .accessibilityLabel(L10n.tr("管理酒单"))
            .accessibilityIdentifier("menus.actions.\(menu.id)")
            .confirmationDialog(L10n.tr("删除这份酒单？"), isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button(L10n.tr("删除"), role: .destructive) { actions.delete(menu) }
            } message: { Text(L10n.tr("酒单中的原配方会保留。")) }
        }
    }
}

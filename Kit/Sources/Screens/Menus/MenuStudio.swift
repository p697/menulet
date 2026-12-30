import Catalog
import Engine
import Ink
import SwiftUI

/// One live canvas for preview and editing. The app owns persistence and the single export action.
public struct MenuStudio: View {
    public struct Actions {
        public var ingredients: () -> Void
        public var add: () -> Void
        public var open: (DrinkMenu.Drink) -> Void
        public var rename: () -> Void
        public init(ingredients: @escaping () -> Void, add: @escaping () -> Void,
                    open: @escaping (DrinkMenu.Drink) -> Void, rename: @escaping () -> Void) {
            self.ingredients = ingredients; self.add = add; self.open = open; self.rename = rename
        }
    }
    let catalog: Catalog
    let actions: Actions
    @Binding private var designing: Bool
    @Binding private var draft: DrinkMenu
    @Environment(\.inkTheme) private var theme
    @Environment(\.layoutDirection) private var direction
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var section: Section?
    @State private var lastSection = Section.style
    @State private var managingDrinks = false
    @State private var expanded = false
    @State private var fitsPage = true
    @State private var page = 0
    @State private var selectedSticker: UUID?
    @State private var selectedDrink: UUID?
    /// The style the menu was printed in when it was opened.
    @State private var arrived: DrinkMenu.PosterStyle

    public init(menu: Binding<DrinkMenu>, catalog: Catalog, designing: Binding<Bool>, actions: Actions) {
        _draft = menu; self.catalog = catalog; _designing = designing; self.actions = actions
        _arrived = State(initialValue: menu.wrappedValue.selectedPosterStyle)
    }
    private enum Section: CaseIterable {
        case style, layout, copy, stickers
        var name: String {
            switch self {
            case .style: L10n.tr("款式")
            case .layout: L10n.tr("排版")
            case .copy: L10n.tr("内容")
            case .stickers: L10n.tr("装饰")
            }
        }
        var icon: String {
            switch self {
            case .style: "paintpalette"
            case .layout: "rectangle.split.2x1"
            case .copy: "pencil.line"
            case .stickers: "leaf"
            }
        }
    }
    private var pages: [[DrinkMenu.Drink]] { draft.artworkPages(in: catalog) }
    private var stickers: [MenuDesign.Sticker] { draft.artworkStickers(in: catalog) }

    public var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width >= 820 && !typeSize.isAccessibilitySize
            // On iPhone Duo the menu keeps to the left page or the upper half, and its tools take the other.
            let fold = typeSize.isAccessibilitySize ? PaperFold()
                : PaperFold(in: geometry, leaving: 320)
            let faced = fold != PaperFold()
            let inspects = showsInspector || faced && !draft.drinks.isEmpty
            VStack(spacing: 0) {
                let layout = wide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
                layout {
                    VStack(spacing: 0) {
                        if draft.drinks.isEmpty { emptyMenu }
                        else {
                            MenuZoomCanvas(identity: page, fitsPage: designing ? fitsPage : (wide || faced ? true : nil), content: AnyView(canvas))
                                .clipped().accessibilityIdentifier("menu.image-preview")
                            HStack(spacing: 0) {
                                MenuPageNavigation(page: $page, count: pages.count)
                                if designing {
                                    Button(fitsPage ? L10n.tr("实际大小") : L10n.tr("适合整页")) { fitsPage.toggle() }
                                        .font(InkFont.caption(12)).buttonStyle(.plain).foregroundStyle(theme.accent)
                                        .frame(minHeight: 44).padding(.horizontal, 16)
                                        .accessibilityIdentifier("menu.preview-fit")
                                }
                            }
                        }
                    }
                    .frame(width: inspects ? fold.span?.lowerBound : nil, height: inspects ? fold.bend?.lowerBound : nil)
                    .frame(maxWidth: fold.span == nil || !inspects ? .infinity : nil,
                           maxHeight: fold.bend == nil || !inspects ? .infinity : nil)
                    if inspects, let span = fold.span { PaperGutter(width: span.upperBound - span.lowerBound) }
                    if inspects, let bend = fold.bend { Color.clear.frame(height: bend.upperBound - bend.lowerBound) }
                    if inspects {
                        VStack(spacing: 0) {
                            HStack {
                                Text(designing ? (section ?? lastSection).name : L10n.tr("酒款：{0}", draft.drinks.count))
                                    .font(InkFont.headline(16)).foregroundStyle(theme.ink)
                                Spacer()
                                if !wide && !faced {
                                    Button(expanded ? L10n.tr("收起") : L10n.tr("展开")) { expanded.toggle() }
                                        .font(InkFont.caption(12)).buttonStyle(.plain).foregroundStyle(theme.inkSoft).frame(minHeight: 44)
                                        .accessibilityIdentifier("menu.inspector-expand")
                                }
                                if !faced {
                                    StudioRoundButton(icon: "chevron.down", title: L10n.tr("收起")) {
                                        section = nil; managingDrinks = false
                                    }.accessibilityIdentifier("menu.inspector-close")
                                }
                            }.frame(minHeight: 48).padding(.leading, 20).padding(.trailing, faced ? 20 : 8)
                                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                            HandRule(seed: 719, color: theme.inkFaint.opacity(0.45)).padding(.horizontal, 20)
                            if designing {
                                ScrollView {
                                    Group {
                                        switch section ?? lastSection {
                                        case .style: styleControls
                                        case .layout: layoutControls
                                        case .copy: copyControls
                                        case .stickers: stickerControls
                                        }
                                    }.padding(.horizontal, 18).padding(.vertical, 10)
                                }
                                .scrollDismissesKeyboard(.interactively)
                                .id(section).accessibilityIdentifier("menu.design-inspector")
                            } else {
                                MenuDrinkManager(menu: $draft, catalog: catalog, actions: actions)
                            }
                            if fold.span != nil { tools(faced: faced) }
                        }
                        .frame(width: wide && !faced ? 330 : nil)
                        .frame(height: wide || faced ? nil : inspectorHeight(in: geometry.size.height))
                        .frame(maxWidth: faced ? .infinity : nil, maxHeight: wide || faced ? .infinity : nil)
                        .background { PaperBackground() }
                        .transition(.move(edge: wide ? .trailing : .bottom).combined(with: .opacity))
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
                if !inspects || fold.span == nil { tools(faced: faced) }
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: section)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: designing)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: managingDrinks)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: expanded)
        .onChange(of: designing) { _, editing in
            section = editing ? lastSection : nil
            managingDrinks = false; expanded = false
            selectedSticker = nil
        }
        .onChange(of: pages.count) { _, count in page = min(page, max(0, count - 1)) }
        .onChange(of: page) { _, value in
            selectedSticker = nil
            if let id = selectedDrink, !pages.indices.contains(value) || !pages[value].contains(where: { $0.id == id }) { selectedDrink = nil }
        }
        .onChange(of: draft.designOptions.longImage) { _, _ in page = 0 }
        .onChange(of: draft) { _, _ in
            if section == .copy, let id = selectedDrink {
                page = pages.firstIndex { $0.contains { $0.id == id } } ?? page
            }
        }
    }

    /// `faced` when the drinks already lie open beside the menu, so nothing is needed to bring them up.
    private func tools(faced: Bool) -> some View {
        HStack(spacing: 0) {
            if designing {
                ForEach(Section.allCases, id: \.self) { item in
                    workspaceButton(item.name, icon: item.icon, selected: section == item || faced && section == nil && lastSection == item,
                                    identifier: "menu.panel." + String(describing: item)) {
                        section = item
                        lastSection = item; expanded = false
                        if item == .copy { selectedDrink = nil }
                    }
                }
            } else {
                if !faced {
                    workspaceButton(L10n.tr("酒款"), icon: "wineglass", selected: managingDrinks, identifier: "menu.drinks") {
                        managingDrinks.toggle(); expanded = false
                    }
                }
                workspaceButton(L10n.tr("设计"), icon: "paintpalette", selected: false, identifier: "menu.design") {
                    designing = true
                }
                workspaceButton(L10n.tr("本次原料"), icon: "shippingbox", selected: false, identifier: "menu.ingredients", action: actions.ingredients)
            }
        }.dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .padding(.horizontal, 12).padding(.top, 7).padding(.bottom, 2)
            .background { PaperBackground() }
            .overlay(alignment: .top) { HandRule(seed: 711, color: theme.inkFaint.opacity(0.45)).padding(.horizontal, 18) }
    }

    private var showsInspector: Bool { designing ? section != nil : managingDrinks }
    private func inspectorHeight(in height: CGFloat) -> CGFloat {
        let ratio = expanded || typeSize.isAccessibilitySize ? 0.68 : 0.5
        return min(expanded ? height * ratio : (designing ? panelHeight : 360), height * ratio)
    }
    private func workspaceButton(_ title: String, icon: String, selected: Bool, identifier: String,
                                 action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 19, weight: .light)).frame(height: 21)
                Text(title).font(InkFont.caption(12)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.6)
            }.frame(maxWidth: .infinity, minHeight: 55)
                .background(selected ? theme.accent.opacity(0.055) : .clear, in: RoundedRectangle(cornerRadius: 6))
                .overlay(alignment: .top) { if selected { Capsule().fill(theme.accent).frame(width: 18, height: 1.5) } }
                .contentShape(.rect)
        }.buttonStyle(.plain).foregroundStyle(selected ? theme.accent : theme.inkSoft)
            .accessibilityLabel(title).accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier(identifier)
    }
    private var emptyMenu: some View {
        ScrollView {
            VStack(spacing: 24) {
                Button(draft.displayTitle, action: actions.rename).font(InkFont.display(28))
                    .buttonStyle(.plain).accessibilityIdentifier("menu.rename")
                InkEmptyState(L10n.tr("把第一杯写进酒单"), message: L10n.tr("先选几杯喜欢的酒，也可以加入自己的特调。")) {
                    Image(systemName: "wineglass").font(.system(size: 55, weight: .ultraLight))
                } actions: {
                    Button(action: actions.add) { Label(L10n.tr("添加酒款"), systemImage: "plus") }
                        .buttonStyle(.ink).accessibilityIdentifier("menu.add-drinks")
                }
            }.padding(24).frame(maxWidth: .infinity)
        }
    }

    private var panelHeight: CGFloat {
        switch section { case .style: 278; case .layout: arrangesRows ? 310 : 260; case .copy: 330; default: 300 }
    }
    private var canvas: some View {
        DrinkMenuArtPage(menu: draft, catalog: catalog, page: page, hidesStickers: true, selectDrink: { id in
            if designing { selectedDrink = id; section = .copy; lastSection = .copy }
            else if let drink = draft.drinks.first(where: { $0.id == id }) { actions.open(drink) }
        })
        .overlay {
            GeometryReader { geometry in
                ForEach(stickers.filter { $0.page == page }) { sticker in
                    EditableMenuSticker(sticker: sticker, canvas: geometry.size, selected: selectedSticker == sticker.id,
                                        editable: designing && section == .stickers, select: { selectedSticker = sticker.id },
                                        move: { x, y in changeSticker(sticker.id) { $0.x = x; $0.y = y } })
                }
            }
        }
        .environment(\.menuPress, .page)
        .environment(\.inkTheme, draft.selectedPaper.theme)
        .environment(\.locale, L10n.locale)
        .environment(\.layoutDirection, L10n.isRTL ? .rightToLeft : .leftToRight)
        .accessibilityIdentifier("menu.design-canvas")
        .overlay { MenuPreviewFrame().environment(\.inkTheme, draft.selectedPaper.theme) }
        .shadow(color: .black.opacity(theme.isNight ? 0.16 : 0.07), radius: 4, x: 0, y: 2)
    }

    private var styleControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            DrinkMenuStylePicker(menu: $draft, compact: true, older: olderStyles)
            // A painting on its own sheet has no paper to choose. The row keeps its place, so the panel doesn't jump.
            HStack(spacing: 8) {
                Text(L10n.tr("纸张")).font(InkFont.caption(14)).foregroundStyle(theme.inkSoft)
                ForEach(DrinkMenu.Paper.allCases, id: \.self) { paper in
                    StudioChoice(title: paper.name, selected: draft.selectedPaper == paper, swatch: paper.theme.paper) { draft.selectedPaper = paper }
                }
            }
            .opacity(draft.selectedPosterStyle.isPicture ? 0 : 1)
            .disabled(draft.selectedPosterStyle.isPicture)
            .accessibilityHidden(draft.selectedPosterStyle.isPicture)
        }
    }

    /// The older templates are no longer offered. A menu that came in one can go back to it for as long as it is being edited.
    private var olderStyles: [DrinkMenu.PosterStyle] {
        arrived == .list || DrinkMenu.PosterStyle.paintings.contains(arrived) ? [.list] : [.list, arrived]
    }

    private var arrangesRows: Bool { draft.selectedPosterStyle == .signatureList }

    private var layoutControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                StudioChoice(title: L10n.tr("一张长图"), selected: draft.designOptions.longImage, icon: "rectangle.portrait") { draft.designOptions.longImage = true }
                    .accessibilityIdentifier("menu.output.long")
                StudioChoice(title: L10n.tr("分成多张"), selected: !draft.designOptions.longImage, icon: "rectangle.on.rectangle") { draft.designOptions.longImage = false }
                    .accessibilityIdentifier("menu.output.pages")
            }
            if !draft.designOptions.longImage {
                HStack(spacing: 4) {
                    Text(L10n.tr("张数")).font(InkFont.caption(14)).foregroundStyle(theme.inkSoft)
                    Button { draft.designOptions.pageCount = nil } label: {
                        HStack(spacing: 4) {
                            if draft.designOptions.pageCount == nil { Image(systemName: "checkmark").font(.system(size: 10)) }
                            Text(L10n.tr("自动"))
                        }.font(InkFont.caption(12)).padding(.horizontal, 10).frame(minHeight: 44)
                    }.buttonStyle(.plain).foregroundStyle(draft.designOptions.pageCount == nil ? theme.accent : theme.inkSoft)
                        .accessibilityIdentifier("menu.pages-auto")
                    Spacer(minLength: 0)
                    StudioRoundButton(icon: "minus", title: L10n.tr("减小{0}", L10n.tr("张数"))) { draft.designOptions.pageCount = pages.count - 1 }
                        .disabled(pages.count <= 1).accessibilityIdentifier("menu.page-less")
                    Text(verbatim: String(pages.count)).font(InkFont.hand(24)).monospacedDigit().handRoom().frame(minWidth: 24)
                    StudioRoundButton(icon: "plus", title: L10n.tr("增大{0}", L10n.tr("张数"))) { draft.designOptions.pageCount = pages.count + 1 }
                        .disabled(pages.count >= draft.drinks.count).accessibilityIdentifier("menu.page-more")
                }
            }
            StudioSlider(title: L10n.tr("字号"), value: $draft.designOptions.textScale, range: 0.9...1.2, step: 0.05)
            StudioSlider(title: L10n.tr("间距"), value: $draft.designOptions.spacing, range: 0.8...1.3, step: 0.05)
            if arrangesRows {
                HStack(spacing: 8) {
                    ForEach(MenuDesign.Layout.allCases, id: \.self) { layout in
                        StudioChoice(title: layout.name, selected: draft.designOptions.layout == layout) { draft.designOptions.layout = layout }
                    }
                }
            }
        }
    }

    private var copyControls: some View {
        VStack(alignment: .leading, spacing: 14) {
            DisclosureGroup(L10n.tr("酒单名称")) {
                InkToggle(L10n.tr("显示标题"), isOn: $draft.designOptions.showsTitle)
                UnderlineField(L10n.tr("酒单名称"), text: Binding(get: { draft.title }, set: { draft.title = String($0.prefix(120)) }))
                    .accessibilityIdentifier("menu.studio-title")
                UnderlineField(L10n.tr("副标题"), text: Binding(get: { draft.subtitle }, set: { draft.subtitle = String($0.prefix(500)) }))
            }.font(InkFont.item(16)).foregroundStyle(theme.ink).tint(theme.accent).disclosureGroupStyle(InkDisclosureStyle())
            ViewThatFits(in: .horizontal) {
                HStack {
                    InkToggle(L10n.tr("介绍"), isOn: $draft.showsDescriptions)
                    InkToggle(L10n.tr("用量"), isOn: $draft.showsMeasures)
                    InkToggle(L10n.tr("酒精度"), isOn: $draft.designOptions.showsStrength)
                }
                VStack(alignment: .leading) {
                    InkToggle(L10n.tr("介绍"), isOn: $draft.showsDescriptions)
                    InkToggle(L10n.tr("用量"), isOn: $draft.showsMeasures)
                    InkToggle(L10n.tr("酒精度"), isOn: $draft.designOptions.showsStrength)
                }
            }
            if let current = selectedDrink ?? (pages.indices.contains(page) ? pages[page].first?.id : nil) {
                PaperMenu {
                    ForEach(draft.drinks) { drink in
                        Button(drink.snapshot.recipe.name) {
                            page = pages.firstIndex { $0.contains { $0.id == drink.id } } ?? 0
                            selectedDrink = drink.id
                        }
                    }
                } label: {
                    HStack {
                        Text(L10n.tr("酒名")).foregroundStyle(theme.inkSoft)
                        Spacer()
                        Text(draft.drinks.first { $0.id == current }?.snapshot.recipe.name ?? "").lineLimit(1)
                        Image(systemName: "chevron.down").font(.system(size: 11))
                    }.font(InkFont.item(16)).foregroundStyle(theme.ink).frame(minHeight: 44)
                }
            }
            if pages.indices.contains(page) {
                ForEach(draft.drinks.filter { $0.id == (selectedDrink ?? pages[page].first?.id) }) { drink in
                    VStack(alignment: .leading, spacing: 10) {
                        UnderlineField(L10n.tr("酒名"), text: copyBinding(drink, name: true), label: L10n.tr("酒名"))
                            .accessibilityIdentifier("menu.copy-name." + drink.snapshot.recipe.id)
                        UnderlineField(L10n.tr("一句话介绍（选填）"), text: copyBinding(drink, name: false),
                                       axis: .vertical, lines: 2...4)
                            .accessibilityIdentifier("menu.copy-note." + drink.snapshot.recipe.id)
                        HStack {
                            Button { moveDrink(drink.id, offset: -1) } label: { Image(systemName: "arrow.up").frame(width: 44, height: 44) }
                                .accessibilityLabel(L10n.tr("向上")).disabled(draft.drinks.first?.id == drink.id)
                            Button { moveDrink(drink.id, offset: 1) } label: { Image(systemName: "arrow.down").frame(width: 44, height: 44) }
                                .accessibilityLabel(L10n.tr("向下")).disabled(draft.drinks.last?.id == drink.id)
                            if arrangesRows {
                                Button(L10n.tr("交换图文")) {
                                    let existing = draft.designOptions.text[drink.id.uuidString]?.illustrationOnRight
                                    let index = pages[page].firstIndex(where: { $0.id == drink.id }) ?? 0
                                    let current = existing ?? (draft.designOptions.layout == .right
                                        || (draft.designOptions.layout == .alternating && (index + page) % 2 == 0))
                                    draft.designOptions.text[drink.id.uuidString, default: .init()].illustrationOnRight = !current
                                }
                            }
                            Spacer()
                            Button(L10n.tr("恢复原文")) {
                                draft.designOptions.text[drink.id.uuidString]?.name = nil
                                draft.designOptions.text[drink.id.uuidString]?.note = nil
                            }
                        }.font(InkFont.caption(14)).buttonStyle(.plain).foregroundStyle(theme.accent)
                    }
                }
            }
            UnderlineField(L10n.tr("页脚留言（选填）"), text: Binding(get: { draft.designOptions.caption },
                                                              set: { draft.designOptions.caption = String($0.prefix(200)) }), axis: .vertical, lines: 1...3)
                .accessibilityIdentifier("menu.caption")
        }
    }

    private func moveDrink(_ id: UUID, offset: Int) {
        guard let index = draft.drinks.firstIndex(where: { $0.id == id }), draft.drinks.indices.contains(index + offset) else { return }
        draft.drinks.swapAt(index, index + offset)
        selectedDrink = id
        page = pages.firstIndex { $0.contains { $0.id == id } } ?? 0
    }

    private func copyBinding(_ drink: DrinkMenu.Drink, name: Bool) -> Binding<String> {
        Binding(get: {
            let copy = draft.designOptions.text[drink.id.uuidString]
            return name ? (copy?.name ?? drink.snapshot.recipe.name) : (copy?.note ?? drink.snapshot.recipe.tagline)
        }, set: { value in
            if name {
                draft.designOptions.text[drink.id.uuidString, default: .init()].name = String(value.prefix(120))
            } else { draft.designOptions.text[drink.id.uuidString, default: .init()].note = String(value.prefix(500)) }
        })
    }

    private var stickerControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.tr("拖动贴图调整位置，点选后可调整大小和角度。"))
                .font(InkFont.caption(14)).foregroundStyle(theme.inkSoft)
            HStack {
                Button(L10n.tr("自动搭配")) {
                    draft.designOptions.stickers = pages.enumerated().flatMap { index, drinks in
                        MenuStickerMatcher.ranked(for: drinks, catalog: catalog).prefix(2).enumerated().map { offset, asset in
                            MenuDesign.Sticker(asset: asset.rawValue, page: index, x: offset == 0 ? 0.88 : 0.12,
                                               y: offset == 0 ? 0.08 : 0.92, size: 0.14, rotation: offset == 0 ? 12 : -12)
                        }
                    }
                    selectedSticker = nil
                }
                .accessibilityIdentifier("menu.stickers-auto")
                Spacer()
                Button(L10n.tr("清空本页")) {
                    materializeStickers(); draft.designOptions.stickers?.removeAll { $0.page == page }; selectedSticker = nil
                }
            }.buttonStyle(.plain).font(InkFont.item(16)).foregroundStyle(theme.accent)
            if let id = selectedSticker, let selected = stickers.first(where: { $0.id == id }) {
                HStack {
                    Text(MenuStickerAsset(rawValue: selected.asset)?.name ?? "")
                    Spacer()
                    Button(L10n.tr("删除"), role: .destructive) {
                        materializeStickers(); draft.designOptions.stickers?.removeAll { $0.id == id }; selectedSticker = nil
                    }.accessibilityIdentifier("menu.sticker-delete")
                }.font(InkFont.item(17))
                stickerAdjustment(L10n.tr("大小"), id: id, value: selected.size, range: 0.08...0.5, step: 0.03, keyPath: \.size)
                stickerAdjustment(L10n.tr("角度"), id: id, value: selected.rotation, range: -180...180, step: 15, keyPath: \.rotation)
                HStack {
                    ForEach([("arrow.backward", -0.03, 0.0), ("arrow.forward", 0.03, 0.0), ("arrow.up", 0.0, -0.03), ("arrow.down", 0.0, 0.03)], id: \.0) { icon, dx, dy in
                        Button {
                            changeSticker(id) { $0.x = min(0.96, max(0.04, $0.x + dx)); $0.y = min(0.96, max(0.04, $0.y + dy)) }
                        } label: { Image(systemName: icon).frame(width: 44, height: 44) }
                            .buttonStyle(.plain).accessibilityLabel(directionName(icon))
                    }
                }
            }
            Text(selectedSticker == nil ? L10n.tr("添加贴图") : L10n.tr("替换贴图"))
                .font(InkFont.headline(18))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 70))], spacing: 14) {
                ForEach(MenuStickerAsset.allCases, id: \.self) { asset in
                    Button {
                        materializeStickers()
                        if let id = selectedSticker {
                            changeSticker(id) { $0.asset = asset.rawValue }
                        } else if (draft.designOptions.stickers?.count ?? 0) < MenuDesign.maximumStickers {
                            let positions: [(Double, Double)] = [(0.12, 0.08), (0.88, 0.9), (0.9, 0.06), (0.12, 0.9)]
                            let position = positions[stickers.filter { $0.page == page }.count % positions.count]
                            let sticker = MenuDesign.Sticker(asset: asset.rawValue, page: page, x: position.0, y: position.1)
                            draft.designOptions.stickers?.append(sticker); selectedSticker = sticker.id
                        }
                    } label: {
                        VStack(spacing: 5) {
                            MenuStickerImage(asset: asset.rawValue).frame(height: 56)
                            Text(asset.name).font(InkFont.caption(13)).foregroundStyle(theme.ink)
                        }.frame(maxWidth: .infinity, minHeight: 78)
                            .background(theme.paper, in: RoundedRectangle(cornerRadius: 5))
                            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(theme.inkFaint.opacity(0.3), lineWidth: 0.7))
                    }.buttonStyle(.plain).accessibilityLabel(asset.name)
                        .accessibilityIdentifier("menu.sticker." + asset.rawValue)
                }
            }
            if selectedSticker != nil {
                Button(L10n.tr("添加另一张")) { selectedSticker = nil }
                    .buttonStyle(.inkSecondary).accessibilityIdentifier("menu.sticker-another")
            }
        }
    }
    private func directionName(_ icon: String) -> String {
        switch icon {
        case "arrow.backward": direction == .rightToLeft ? L10n.tr("向右") : L10n.tr("向左")
        case "arrow.forward": direction == .rightToLeft ? L10n.tr("向左") : L10n.tr("向右")
        case "arrow.up": L10n.tr("向上")
        default: L10n.tr("向下")
        }
    }
    private func stickerAdjustment(_ title: String, id: UUID, value: Double, range: ClosedRange<Double>,
                                   step: Double, keyPath: WritableKeyPath<MenuDesign.Sticker, Double>) -> some View {
        StudioSlider(title: title, value: Binding(get: { value }, set: { next in changeSticker(id) { $0[keyPath: keyPath] = next } }),
                     range: range, step: step, suffix: keyPath == \.size ? "%" : "°", multiplier: keyPath == \.size ? 100 : 1)
    }

    private func materializeStickers() { draft.designOptions.stickers = stickers }
    private func changeSticker(_ id: UUID, _ change: (inout MenuDesign.Sticker) -> Void) {
        materializeStickers()
        guard let index = draft.designOptions.stickers?.firstIndex(where: { $0.id == id }) else { return }
        change(&draft.designOptions.stickers![index])
    }
}

private struct EditableMenuSticker: View {
    let sticker: MenuDesign.Sticker
    let canvas: CGSize
    let selected: Bool
    let editable: Bool
    let select: () -> Void
    let move: (Double, Double) -> Void
    @Environment(\.isEnabled) private var enabled
    @GestureState private var drag = CGSize.zero
    var body: some View {
        MenuStickerImage(asset: sticker.asset)
            .frame(width: canvas.width * sticker.size, height: canvas.width * sticker.size)
            .rotationEffect(.degrees(sticker.rotation))
            .frame(width: max(44, canvas.width * sticker.size), height: max(44, canvas.width * sticker.size))
            .overlay { if selected && editable { Rectangle().strokeBorder(.primary.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [4, 3])) } }
            .contentShape(.rect)
            .onTapGesture { select() }
            .highPriorityGesture(DragGesture(minimumDistance: 3)
                .updating($drag) { value, state, _ in state = value.translation }
                .onEnded { value in
                    select()
                    move(min(0.96, max(0.04, sticker.x + value.translation.width / canvas.width)),
                         min(0.96, max(0.04, sticker.y + value.translation.height / canvas.height)))
                })
            .allowsHitTesting(editable && enabled)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(MenuStickerAsset(rawValue: sticker.asset)?.name ?? "")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { if enabled { select() } }
            .accessibilityHidden(!editable)
            .accessibilityIdentifier("menu.canvas-sticker." + sticker.asset)
            .position(x: canvas.width * sticker.x + drag.width, y: canvas.height * sticker.y + drag.height)
    }
}

public struct MenuPageNavigation: View {
    @Binding var page: Int
    let count: Int
    public init(page: Binding<Int>, count: Int) { _page = page; self.count = count }
    public var body: some View {
        if count > 1 {
            HStack(spacing: 24) {
                Button { page -= 1 } label: { Image(systemName: "chevron.backward").frame(width: 44, height: 44) }
                    .disabled(page == 0).accessibilityLabel(L10n.tr("上一张")).accessibilityIdentifier("menu.page-previous")
                Text(L10n.tr("第 {0} / {1} 张", page + 1, count)).font(InkFont.caption(15))
                    .accessibilityIdentifier("menu.page-number")
                Button { page += 1 } label: { Image(systemName: "chevron.forward").frame(width: 44, height: 44) }
                    .disabled(page >= count - 1).accessibilityLabel(L10n.tr("下一张")).accessibilityIdentifier("menu.page-next")
            }.buttonStyle(.plain).frame(maxWidth: .infinity)
        }
    }
}

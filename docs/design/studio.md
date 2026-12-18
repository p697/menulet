# Menulet 设计规范

打开首页，先看酒，再读酒名、风味、用量和下一步。每页只强调当前最重要的动作。图、字和按钮都落在同一张纸上。界面和导出遵守同一套规则。

## 版面与字

| 元素 | 用法 |
| --- | --- |
| 底色 | 使用 PaperBackground 与 InkTheme。日间底色 #FAF6EB、正文 #193C33、次要文字 #68695B、强调 #AE4028。夜间用 night，勿在单个控件内硬写白底黑字。调酒台与导出各用自己的固定纸色。 |
| 标题 | 首页用 StudioHeader，英文刊头用 Instrument Serif。分区用 StudioHeading 或 MenuSectionHeader，标题和说明按基线对齐。用户输入、配方名不折成大写。 |
| 正文 | InkFont 或 Android LocalInkType。正文 16–17，注释 13–15，手写数字只用于份数、日期、批注。用量和单位保持在一起。保留本地文字字体、从右向左的阅读顺序和大字换行。 |
| 间距 | 手机页边 18–22，分区间距 24–30，行内间距 8–12。用细线、留白、排版分组。刊头下可用双线 FolioRule。列表不叠卡片和阴影。 |
| 状态 | 墨绿实底表示主要动作，浅描边表示次要动作。朱红用在当前项、少量批注和破坏性操作。选中同时显示线、勾或文字和辅助功能状态。 |

## 交互

- iOS 用 inkToolbar、paperBack、sheetCloseButton 和 sheetConfirmButton。返回用 StudioBack，关闭用 StudioClose，确认用勾。按钮点击区域至少 44 pt，Android 至少 48 dp。长按、拖动、滑动均保留可点按或辅助功能等价路径。减少动态效果时跳过入场。
- 主操作用 .ink，次操作用 .inkSecondary，行内动作用 .inkQuiet 或 .plain。图片和文字合为一个命中区域。搜索用 InkSearchField，二选状态用 InkToggle。Android 对应 InkButton、InkTextField 和 LocalInk。
- iOS 选项用 PaperMenu。每行用 Button，选项关闭后再打开下一层。只在确认删除、系统权限、粘贴授权、选文件、购买和系统分享等场合交给系统。工具条和选项页不加系统浮层材质。弹层需要纸面底色和明确出口。
- iPhone 和 iPad 共用 Studio 图标。保持各章独立的栈，窄屏切章不重建已经访问的页面。设置从收藏进入，语言、外观和用量单位独立于酒单纸张。

## 酒杯和材料

1. 内置配方按版本 ID 与实际内容匹配。iOS 使用 FolioPlate.original，Android 使用 CoastArt.original。编辑过的快照不得套用原酒图片。沿用首页的 Coast 成杯图、器具和原料，品牌瓶优先用 Bottles。
2. iOS 调酒台和演示使用 Atelier，个人配方通过 DrinkIllustration 请求静帧。离屏导出必须先按页准备个人静帧，再交给 ImageRenderer。Android 用 CoastPrint 和 CoastPerformance。缺少对应构图时优先显示实际杯具与文字，缺少贴纸素材时保留本地化名称。不要为单页再画一套杯型、冰块或点缀。
3. 写配方复用 PaperCounter，从独立空杯开始。下一步可直接录入、粘贴、修订材料或用量。取消明细回到原杯。编辑已保存的配方直接进入明细，保留单位、备注与来源。保存走现有权益和持久化入口。不得覆盖普通调酒台、酒记或历史快照。
4. 列表只加载可见项，静帧按造型变化刷新。iOS 按页准备最多 100 份静帧，按数量降低分辨率，将个人酒图的解码像素总量限制在约 300 万。Android 离屏绘制先加载单页图集，同一物件按资源名复用。时间轴、音效、撤销与图像缓存的边界见 [调酒台](coast.md)。

## 交付检查

- 先运行 `python3 scripts/validate-design.py`。涉及配方和文案时运行 `python3 scripts/validate-catalog.py` 与 `python3 scripts/animation/compile_scores.py --check`。
- 真正进入变更页面，核对窄屏、平板、夜间、大字、长译文及阿拉伯语。检查返回、取消、键盘遮挡、滚动、不可用状态、重复打开、触控与读屏。
- 从收藏进入我的创作，分别测试空杯录入、加料换杯、撤销、保存、关闭购买页后保留草稿。核对同一杯在详情、分享卡和酒单导出的样子。记录设备、语言、实际测试结果与未验证项。

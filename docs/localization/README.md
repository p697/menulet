# 小酒单本地化

本版对齐 YouMind Mobile 的 19 种界面语言；参考文件为 `apps/mobile/plugins/supported-locales.js`，不把它的 AI 回复语言列表当成已支持的界面语言。

默认跟随系统，也可在「配方 → 右上角设置 → 语言」手动选择。未支持的系统语言回退到英语。地区区分简繁中文、西班牙/拉美西语、巴西/葡萄牙葡语。手绘插画、纸张和黑板主题保留；繁体和非中文使用覆盖相应文字的原生字体，阿拉伯语使用 RTL。

App 和小组件的开发语言是英语，基础 Info.plist 写英文，所以未支持的系统语言（如荷兰语）下，主屏名称、权限说明和系统控件也回退到英语。系统自己读的文案（主屏名称、权限说明、App Intents）在各语言的 `App/Resources/<语言>.lproj` 和 `App/Widget/Resources/<语言>.lproj` 里，简体中文也一样，都由 `assemble.py` 生成：中文是源语言，它的表把源串映射回自身，缺了这些表，中文系统会回退到英语。这些源串只在 `assemble.py` 的 `PERMISSIONS`、`INTENT_KEYS`、`SHORTCUT_KEYS` 里登记一次。改动时先改 `App/Sources/Intents` 的 Swift 源串和这几个常量，在 `native-ui.json` 补上各语言译文，再运行 `assemble.py` 和 `audit.py`；audit 会检查每张表是否与 `assemble.py` 的输出一致，以及 Intents 里的中文字面量是否都已登记。`project.yml` 里的英文基础值要和 en 的译文保持一致。

- 内置配方、材料、品牌词典通过 Catalog 模块的 `locale-*.json` 离线显示；内部 ID、用量、来源链接不翻译。
- Recipe/Ingredient/Product 保存原始字段，读取展示属性时本地化。Codable 始终编码原始字段，切语言不会改写库存、历史快照或收藏。
- 用户自己写的配方、名称和笔记保留原文；从现有配方编辑保存时，保留当时看到的内容。
- 「跟着调」的材料分配、工具和计时解析原始步骤，展示译文，避免翻译影响行为。
- 云端请求发送白名单 `locale`，App Attest 签名覆盖语言和图片。模型返回本地化 `displayName` 和说明，英文 `category` 用于稳定匹配，品牌/产品原名及瓶身文字保留。旧客户端默认简体中文。
- 模型输出仍需用户确认才入柜。无模型 key 随 App 分发。

翻译由用户指定的 GPT-6.1 Sol 分身分组完成，源清单包含上下文和既有英文规范名。构建脚本检查完整覆盖、非空值及占位符；用量的单复数另列。自动检查不能代替母语用户的长期反馈。

`catalog.json` / `ui.json` 是首轮交给分身的固定源清单；`ui-supplement.json`、`review.json` 是拆除中文拼句和原文核对后的补充；`native-ui.json` 是系统入口短文案与编辑校正，之后新增的文案也逐语言写在这里。`plurals.json` 的 `sources` 定义计量单位的基数形式，`counts` 登记带数字的整句（「一共 {0} 杯」）：计量单位用 `L10n.plural`，整句用 `L10n.count` 或 `CountText`，都按数字选形式，译文写成 `原文|类别`，语序由译文决定，不要拆成「杯」「样」这类碎片拼句。整句只写各类别，不写不带类别的原键（某类别缺译文时运行时回退到英文的对应形式，原键会挡在英文前面；`L10n.tr` 也在用的句子除外，如酒单行的「还差 {0} 样」）；ru、uk 只写 one/few/many，整数用不到 other。原先按 `L10n.tr` 翻译、后来改成整句的文案（contexts 里注明 stopgap 的），在各语言补齐类别之前先留着原键过渡，补齐后从 ui.json 和各语言表里删掉。`LocalizationTests` 检查每种语言都带齐整数会用到的全部类别。

运行 `python3 scripts/localization/assemble.py /tmp/menulet-l10n` 校验并整合各分身文件；可用 `--locale en` 单独整合已完成的一门语言。禁止用原文占位冒充翻译完成。

运行 `python3 scripts/localization/audit.py`，进一步对照当前代码与配方检查已打包语言，防止后续新增文案漏翻。新增或改写的文案连同各语言译文写进 `native-ui.json`（整合时最后合并、覆盖分身文件），只写进 `locale-*.json` 的译文下次整合就会丢；audit 会拦下没有出处的译文。不再使用的文案从各语言表和源清单里一起删掉。代码里按数字选形式的句子（`L10n.plural`、`L10n.count`、`CountText`）没登记在 `plurals.json` 的也会报错，因为复数形式只按这份清单检查。

新增语言资源后运行 `xcodegen generate`，使用 clean build 或新的 DerivedData 构建交付包。Xcode 的增量构建可能保留 App/小组件内旧的 Swift Package 资源包；只检查源目录或 Build/Products 根目录不足以验证交付。构建后运行 `python3 scripts/localization/audit.py --app-bundle <实际的 Xiaojiudan.app 路径>`，同时核对 App 与内嵌小组件的语言资源和配方是否与源码逐字节一致。

## 配方命名约束

翻译显示名、故事时照此执行，交给翻译方的源清单也要逐条附上：

- 原名或品牌名只放 `aliases`，不译成显示名。
- 无酒精血腥玛丽（Virgin Mary）：ar 用中性的描述名，例如「辣味番茄汁」一类，不直译 Mary。
- 半半冰茶（Half & Half）：任何语言都不用 Arnold Palmer 作显示名，也不写进故事。
- 柠檬薄荷冰沙（Lemon Mint Frappé）：不用 Limonana 作显示名。
- 莫斯科骡子（Moscow Mule）：uk 保留原名，「Київський мул」只作搜索别名。
- 卡米卡泽（Kamikaze）：英文照用原名；ja、ko 用当地通行音译（カミカゼ、카미카제），zh-Hant 用「卡米卡澤」。
- 爱尔兰蜜桃小杯（Green Tea Shot）：中文显示名（含 zh-Hant）不出现「绿茶／綠茶」，用描述名；原名留作英文名和搜索名。

## 翻译时发现并核对的原文问题

- Italicus Spritz：根据 [Liber & Co 原配方](https://www.liberandcompany.com/collections/recipes/products/italicus-spritz)，使用 Italicus 和干型起泡酒；修正了步骤误写 Suze 及材料误用静态白葡萄酒的问题。用量不变。
- Cantaritos：上游 [Bar Assistant 原数据](https://raw.githubusercontent.com/bar-assistant/data/v5/data/cocktails/cantaritos/data.json) 的说明写汽水、材料表却写果汁。结合其所引 [A Couple Cooks 原配方](https://www.acouplecooks.com/cantaritos-drink/)，统一为西柚汽水，更新步骤及气泡插画。用量不变。

系统快捷指令的标题使用 `Localizable.strings`，五条调用短语独立写入 `AppShortcuts.strings`；`${applicationName}` 保留系统占位符。格式经当前 Xcode 生成的 App Intents 元数据和 [Apple App Shortcuts 本地化说明](https://developer.apple.com/videos/play/wwdc2023/10102/) 核对，构建通过。Siri 实际语音唤起仍由系统语言和设备能力决定，不把编译通过记作语音验收。

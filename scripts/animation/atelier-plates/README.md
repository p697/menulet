# 酒单原画再版

在支持 Metal 的 Mac 上使用 Xcode 的 Metal Toolchain、Swift 6 和 libwebp。Homebrew 的 `webp` 提供编码器、头文件和库。使用当前工作副本的 Kit 产物，可与 App 一样读取真实配方和冰块轨迹。

先在仓库根目录运行 `swift build --package-path Kit --target Screens --jobs 2`，同一提交已有 Kit 的 macOS 调试构建时可直接复用。渲染时为每次整版印刷指定空的任务临时目录。

```sh
stage=".agent-scratch/$TASK_ID/menu-proofs"
scripts/animation/atelier-plates/render "$stage"
```

在目录参数后加空格分隔的配方 ID 即可单独打样，例如 `screwdriver whisky_highball garibaldi`。每行报告配方 ID、画面来源和字节数。出图写入 `$stage/plates/`，不会自动替换 App 资源。核对接触印样、三套默认酒单和体积后再将本版新画复制到 `Kit/Sources/Ink/Resources/Coast/plates/`。若删除配方或降低覆盖范围，先比对新旧文件清单，逐项确认移除的旧画。

- 按 `recipe.id` 选画，同款不同做法各自有画。原画另存于 Coast 根目录和 plates 目录。重印会跳过 12 张 JPG 和 `special.txt` 列出的 124 个特殊 ID，两者重合的 `whiskey_sour` 使用 JPG。替换资源时只拷贝新印的文件，不要清空 plates。
- `film` 直接印制实时调酒动画的最后一帧。`still` 只还原成品，用于制作步骤仍需原插画表现的酒款。缺少杯型、冰形或装饰，或无法复现关键质感和第二只杯时，继续使用原插画。
- 本次重印的 307 幅包括 262 个动画终帧和 45 幅直接生成的成品。重印使用同一个 App 着色器和纸色。每张 576 × 576，写入不透明 WebP，最多 38 KiB。总量须低于 12,000,000 字节。离线工具和库无需打进 App。

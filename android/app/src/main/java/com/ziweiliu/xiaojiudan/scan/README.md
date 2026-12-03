# Android 本地文字识别适配器

核实日期：2026-10-23。实现只读取用户交给它的 `content://` / `file://` 图片，返回核对结果，不依赖 `LocalRepository`，不会自动添加库存。相机、系统照片选择器和确认界面由调用方提供。

## 依赖与官方依据

由主构建添加以下稳定依赖（本模块不修改构建文件）：

```kotlin
implementation("com.google.mlkit:text-recognition:16.0.1")
implementation("com.google.mlkit:text-recognition-chinese:16.0.1")
implementation("androidx.exifinterface:exifinterface:1.4.2")
```

Google 文档列出的 bundled 版本在包内带模型，安装后可直接识别；无需等首次 Play Services 模型下载。官方估计每个脚本每个架构增加约 4 MB，实际最终 APK/AAB 大小仍需构建测量。[ML Kit Android 文档](https://developers.google.com/ml-kit/vision/text-recognition/v2/android)。ExifInterface 的当前稳定版为 1.4.2。[AndroidX 发布说明](https://developer.android.com/jetpack/androidx/releases/exifinterface)。

本适配器总是顺序运行 Latin 与 Chinese 两个脚本，界面语言只改变先后顺序。同一图片、同一区域、相同文字才去重；冲突原文保留并返回 `OVERLAPPING_ALTERNATIVES`。同文字出现在不同瓶子或不同截图不会被这个步骤误删。这里只保证这两种文字模型；不能把 App 的 19 种界面语言等同于 19 种 OCR 脚本支持。ML Kit 对简繁中文有正式支持。[识别语言表](https://developers.google.com/ml-kit/vision/text-recognition/v2/languages)。

`android.icu.text.Transliterator` 是 API 29 起公开的系统 API。29+ 使用 `Hant-Hans`；26–28 只使用调用方提供的 `locale-zh-Hant.json` 中已有目录名称做精确词组转换，未知名称保留。结果通过 `HanNormalization` 明确区分两种能力，不调用隐藏 API。[Transliterator API](https://developer.android.com/reference/android/icu/text/Transliterator)。

## 接入

```kotlin
// catalog 必须包含自定义材料；locale 表使用 CatalogBundle 现成数据。
val scanner = LocalTextScanner(context, catalog, words, translations["zh-Hant"].orEmpty())
val bottleReview = scanner.scan(photoUri, ScanMode.BOTTLE_LABELS)
val cabinetReview = scanner.scan(screenshotUris, ScanMode.CABINET_LIST)
```

在 ViewModel 协程中调用，关闭核对页/选新照片时取消该 `Job`。用 `images[].originalLines` 展示原文，`matches` 展示材料/品牌/置信度，清单模式的 `listReading.unread` 用于用户手动选择材料。任何模式都必须在明确确认后才交给存储层写入。

每批 1–10 张；每张压缩数据不超过 24 MiB，原始尺寸不超过 50,000 单边/200 MP；解码前按尺寸降采样到不超过 4 MP 和 2560 单边。所有八种 EXIF 旋转/镜像方向都通过矩阵处理，实际识别坐标在已校正的图像空间。一次只保留当前图片；不生成磁盘副本，不记录原文日志。

取消会及时终止调用方等待和后续步骤。ML Kit 的 `process()` 不接受取消 token，已启动的 native 推理可能继续至完成；它保留自己的 Bitmap 引用，完成后才释放并关闭 recognizer，避免取消时出现被回收图片访问。每个 scanner 同时最多一个 native 推理。单张流程有 60 秒截止时间。一个脚本失败但另一个完成时返回 `PARTIAL_SCRIPT_FAILURE`；两个都失败才抛出 `ScanRecognitionException`。

## 隐私与能力边界

图片、识别文本和结果由 ML Kit 在设备内处理，不上传本项目的云识别服务，Google 声明不会把这些输入与输出发往其服务器。Google 同时说明 SDK 可能发送性能/使用指标并获取更新信息，所以产品隐私页应准确披露 SDK，不能写“SDK 绝对零联网”。[ML Kit 隐私说明](https://developers.google.com/ml-kit/terms)。

这是本地 OCR 加目录词典匹配，与 iOS 当前 Claude 云视觉识别的准确率和能力不同。模糊酒标、无清晰文字的瓶身、未录入品牌仍可能失败，用户必须核对。当前 Worker 的 Apple App Attest 认证不能由 Android 绕过；未来云识别需要另行实现并部署 Android 认证路径。

## 验证入口

- JVM `ScanPolicyTest`：图片预算、同位置去重/保留冲突、旋转文本坐标、旧 Android 精确词组回退。
- 专用模拟器 instrumentation `LocalTextScannerTest`：真实 JPEG EXIF 旋转及 Bitmap 引用寿命；包内 Latin/Chinese 模型识别生成的中英文酒标；API 29+ 系统简繁转换。
- 真实酒柜照片/截图的识别率、取消时界面状态和用户确认写入仍需 UI 接入后独立验收，测试图片不能替代真实照片效果。

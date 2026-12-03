# 小酒单 Android

Kotlin + Jetpack Compose 的原生客户端，与 iOS 共用目录 JSON、稳定 ID、本地化、字体和声音。与 iOS 一致：免费下载，没有应用账号；Google Play 一次性买断 Menulet Plus（`com.ziweiliu.xiaojiudan.plus.lifetime`）解锁无酒精专题和不限量个人配方（前两款免费），见 [Menulet Plus](#menulet-plus)。图片文字识别计划采用本机 ML Kit；SDK 自身运行指标需要纳入隐私说明。现阶段仍在持续移植和设备验收，尚未达到上架标准；完整范围与缺口见 [iOS 对照](../docs/android/ios-parity.md)。

## 开发

- JDK 17、Android SDK 36，最低 Android 8.0 / API 26。
- `ANDROID_HOME` 指向本机 Android SDK，或在未入库的 `local.properties` 配置 `sdk.dir`。
- `./gradlew :core:test :app:testDebugUnitTest :app:assembleDebug` 构建并运行本地测试。
- `./gradlew :app:lintDebug` 检查 Android 平台问题。
- `adb install -r app/build/outputs/apk/debug/app-debug.apk` 安装调试包。
- `adb shell am start -n com.ziweiliu.xiaojiudan/.MainActivity` 启动。

Gradle Wrapper 固定 9.4.1；AGP 9.2.1 内置 Kotlin，KSP 2.2.10 与 Compose 编译器保持兼容。仓库直接打包 `Kit/Sources/Catalog/Resources` 与 `Kit/Sources/Ink/Resources`，没有维护另一份目录拷贝。Google 托管的 Maven Central 镜像仅用于提高依赖下载可用性。

## 数据与验证

Room 原子存储用户数据，ISO 8601 日期与 UUID 兼容 iOS schema 1。备份使用系统文件选择器、先预览再合并。数据库与照片通过 Android 系统备份配置备份；系统容量、账号与调度限制不等同于实时云同步。

## Menulet Plus

策略在 `core/PlusAccess.kt`，与 iOS `PlusAccess.swift` 一致：每个不同的个人配方行（原创与“我的版本”）都计数，已有配方超限也可编辑，删除即腾出名额，导入不检查。`LocalRepository` 在每次 `update` 和 `saveJournal` 提交前统一检查；只有超出免费额度的写入才向 `PlusStore.entitlement()` 询问权益，冷启动时最多等待 Play 首次答复 10 秒。仍无权益时整笔写入不落库（记一杯“下次就按这个比例”连同记录一起回滚）并抛出 `PlusRequiredException`；`MenuletViewModel.save` 将其转成 `SaveStatus.NEEDS_PLUS`，`PlusSaveGate` 弹出付费墙并保留草稿，在这张表单内买断后自动重试保存。

权益只来自 Play Billing（`billing/`）：`PlusStore` 不自行持久化，启动与每次回到前台查询 `INAPP` 购买，只认 `PURCHASED`，`PENDING` 不解锁；未确认的购买会 acknowledge（否则 Play 三天后退款）。查询失败沿用上次结果，不因网络误解锁或误上锁；被更新答复抢先的旧查询只能证明已购买，不能撤销。待付款时不再重复拉起购买。Play 未回调时，回到前台 5 秒后结束“正在处理”。没有 Google Play 的设备显示“无法连接 Google Play”和重试，不会崩溃或解锁。恢复购买即点击后重新查询。`GooglePlayBilling` 是唯一接触 Billing Library 的类，其余逻辑由假实现单测覆盖。

## 签名 Release

上传签名只读取仓库外的属性文件（`storeFile`、`storePassword`、`keyAlias`、`keyPassword`），由环境变量 `MENULET_ANDROID_SIGNING_PROPERTIES` 以绝对路径指定。文件问题只让 Release 任务失败（`checkUploadSigning` 挂在 `preReleaseBuild` 前），Debug 构建和单测不受影响；设置 `MENULET_ANDROID_STORE_BUILD=1` 时缺少该文件，Release 构建直接失败。`-PmenuletUnsignedRelease=true`（`scripts/android/build_unsigned_release.py`）仍不读取任何密钥。

```sh
MENULET_ANDROID_STORE_BUILD=1 MENULET_ANDROID_SIGNING_PROPERTIES="$HOME/Library/Application Support/Menulet/android-signing/signing.properties" ./gradlew :app:bundleRelease
```

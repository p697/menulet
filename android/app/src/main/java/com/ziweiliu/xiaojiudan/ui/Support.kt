package com.ziweiliu.xiaojiudan.ui

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

@Composable fun SupportScreen(page: String, onBack: () -> Unit) {
    val context = LocalContext.current
    var linkFailure by remember { mutableStateOf(false) }
    fun link(url: String) { runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) }.onFailure { linkFailure = true } }
    val license by produceState("", page) {
        if (page == "licenses") value = withContext(Dispatchers.IO) {
            runCatching { context.assets.open("Fonts/OFL.txt").bufferedReader().use { it.readText() } }.getOrDefault("")
        }
    }
    Column(Modifier.fillMaxSize()) {
        PageBar(tr(if (page == "privacy") "隐私说明" else "开源与致谢"), onBack)
        LazyColumn(contentPadding = PaddingValues(24.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
            if (page == "privacy") {
                item { Text(tr("你的酒柜，保存在你的设备上"), style = MaterialTheme.typography.headlineMedium) }
                item { Text(tr("Android 版本无需注册账号。酒柜、自定义配方、酒单、照片和调酒记录保存在本机，应用没有广告或付费追踪。")) }
                item { Text(tr("小酒单无需注册。我们使用 PostHog 统计基本功能的使用情况，详情见隐私政策。")); TextButton(onClick = { link("https://menulet.app/privacy") }) { Text(tr("隐私政策")) } }
                item { Text(tr("照片与识别"), style = MaterialTheme.typography.titleLarge); Text(tr("选择照片或拍照后，文字识别在本机完成，图片和识别内容不会上传到我们的服务器或 Google。识别结果由你核对后才会加入酒柜。"), Modifier.padding(top = 8.dp)) }
                item { Text(tr("识别服务的诊断数据"), style = MaterialTheme.typography.titleLarge); Text(tr("Google ML Kit 会处理设备与应用信息、每次安装的标识符、性能和错误等诊断数据，用于维护和改进识别服务。这些数据通过 HTTPS 传输，和照片内容、识别结果不同。"), Modifier.padding(top = 8.dp)); TextButton(onClick = { link("https://developers.google.com/ml-kit/terms") }) { Text(tr("Google ML Kit 隐私说明")) } }
                item { Text("Menulet Plus", style = MaterialTheme.typography.titleLarge); Text(tr("Menulet Plus 的购买由 Google Play 处理，我们收不到你的付款信息。应用只向 Google Play 查询这项购买，不在本机另存购买记录。"), Modifier.padding(top = 8.dp)) }
                item { Text(tr("备份与分享"), style = MaterialTheme.typography.titleLarge); Text(tr("你可以导出包含照片的 ZIP 备份，也可以主动分享酒单或记录。文件会交给你选择的存储位置或应用。Android 系统备份受设备设置、账号和容量限制影响，不是实时云同步；重要记录请定期手动备份。"), Modifier.padding(top = 8.dp)) }
                item { Text(tr("删除数据"), style = MaterialTheme.typography.titleLarge); Text(tr("你可以删除单条内容，或在设置中清空本机数据。已经导出、分享或保存到相册的文件，需要在对应位置自行删除。"), Modifier.padding(top = 8.dp)) }
                item { SelectionContainer { Text("hello@menulet.app", color = MaterialTheme.colorScheme.primary) } }
            } else {
                item { Text(tr("字体与声音"), style = MaterialTheme.typography.headlineMedium) }
                item { Text("LXGW WenKai GB · LXGW Marker Gothic\nCaveat · Instrument Serif · Instrument Sans", style = MaterialTheme.typography.titleMedium) }
                item { Text(tr("以上字体均以 SIL 开源字体许可证 1.1 发布，谢谢作者们。")) }
                item { Text(tr("制作演示的声音素材采用 CC0 1.0，来源与作者信息随应用保留。")); TextButton(onClick = { link("https://creativecommons.org/publicdomain/zero/1.0/") }) { Text("CC0 1.0") } }
                item { Text("AndroidX · Kotlin · kotlinx.serialization · ML Kit", style = MaterialTheme.typography.titleMedium) }
                item { TextButton(onClick = { link("https://developers.google.com/ml-kit/terms") }) { Text("Google ML Kit") } }
                item { SelectionContainer { Text(license, style = MaterialTheme.typography.bodySmall) } }
            }
        }
    }
    if (linkFailure) AlertDialog(onDismissRequest = { linkFailure = false }, text = { Text(tr("无法打开链接，请稍后重试。")) }, confirmButton = { TextButton(onClick = { linkFailure = false }) { Text(tr("好")) } })
}

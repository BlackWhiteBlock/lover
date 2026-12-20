package com.lover.app.feature.privacy

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.lover.app.BuildConfig
import com.lover.app.core.design.Blush
import com.lover.app.core.design.LoverWordmark
import com.lover.app.core.design.Rose
import com.lover.app.core.design.Stone
import com.lover.app.feature.main.LegalDocumentPage

@Composable
fun PrivacyConsentScreen(
    onAgree: () -> Unit,
    onDisagree: () -> Unit,
) {
    var legalTitle by rememberSaveable { mutableStateOf("") }
    var legalUrl by rememberSaveable { mutableStateOf("") }
    val legalBase = BuildConfig.API_BASE_URL.trimEnd('/')

    BackHandler(enabled = legalUrl.isBlank(), onBack = onDisagree)

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Brush.verticalGradient(listOf(Blush, MaterialTheme.colorScheme.background))),
    ) {
        Column(
            modifier = Modifier
                .align(Alignment.Center)
                .widthIn(max = 440.dp)
                .padding(24.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            LoverWordmark(logoSize = 72.dp, usePhoto = true)
        }

        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(Color(0x73332927)),
            contentAlignment = Alignment.Center,
        ) {
            Column(
                modifier = Modifier
                    .padding(horizontal = 28.dp)
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(28.dp))
                    .background(Color(0xFFFFFCFB))
                    .padding(horizontal = 22.dp, vertical = 22.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Text(
                    "欢迎使用 Lover",
                    style = MaterialTheme.typography.titleLarge,
                    color = Color(0xFF332927),
                )
                Spacer(modifier = Modifier.height(12.dp))
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(220.dp)
                        .verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    Text(
                        "请阅读并同意《用户协议》和《隐私政策》后，再开始使用。",
                        color = Stone,
                        fontSize = 14.sp,
                        lineHeight = 22.sp,
                    )
                    Text(
                        "我们会在你使用对应功能时处理这些信息：手机号用于登录和注册；你主动选择的照片和视频用于时光和信件；定位仅在你使用当前位置或按距离筛选时使用；推送标识用于在应用外收到消息提醒。",
                        color = Stone,
                        fontSize = 14.sp,
                        lineHeight = 22.sp,
                    )
                    Text(
                        "同意前，我们不会初始化消息推送和本机号码登录。你可以随时在「我们」里再次查看这两份文本。",
                        color = Stone,
                        fontSize = 14.sp,
                        lineHeight = 22.sp,
                    )
                }
                Spacer(modifier = Modifier.height(12.dp))
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.Center,
                ) {
                    Text("查看", color = Stone, fontSize = 14.sp)
                    Text(
                        "《用户协议》",
                        color = Rose,
                        fontSize = 14.sp,
                        modifier = Modifier.clickable {
                            legalTitle = "用户协议"
                            legalUrl = "$legalBase/legal/terms"
                        },
                    )
                    Text("和", color = Stone, fontSize = 14.sp)
                    Text(
                        "《隐私政策》",
                        color = Rose,
                        fontSize = 14.sp,
                        modifier = Modifier.clickable {
                            legalTitle = "隐私政策"
                            legalUrl = "$legalBase/legal/privacy"
                        },
                    )
                }
                Spacer(modifier = Modifier.height(18.dp))
                Button(
                    onClick = onAgree,
                    modifier = Modifier.fillMaxWidth().height(48.dp),
                    shape = RoundedCornerShape(22.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = Rose),
                ) { Text("同意") }
                TextButton(onClick = onDisagree) {
                    Text("不同意", color = Stone, textAlign = TextAlign.Center)
                }
            }
        }

        if (legalUrl.isNotBlank()) {
            LegalDocumentPage(
                title = legalTitle,
                url = legalUrl,
                onBack = { legalUrl = "" },
            )
        }
    }
}

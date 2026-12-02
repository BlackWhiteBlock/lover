package com.lover.app.core.push

import cn.jpush.android.service.JCommonService

/** 极光要求的核心服务。没有它，正式包拿不到 RegistrationID。 */
class LoverPushService : JCommonService()

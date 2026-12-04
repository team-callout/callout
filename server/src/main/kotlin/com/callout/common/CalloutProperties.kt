package com.callout.common

import org.springframework.boot.context.properties.ConfigurationProperties

@ConfigurationProperties(prefix = "callout")
data class CalloutProperties(
    val api: Toggle = Toggle(),
    val collector: Toggle = Toggle(),
    val dispatcher: Toggle = Toggle(),
) {
    data class Toggle(val enabled: Boolean = false)
}

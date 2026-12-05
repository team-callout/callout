package com.callout

import org.springframework.boot.autoconfigure.SpringBootApplication
import org.springframework.boot.context.properties.ConfigurationPropertiesScan
import org.springframework.boot.runApplication

@SpringBootApplication
@ConfigurationPropertiesScan
class CalloutServerApplication

fun main(args: Array<String>) {
    runApplication<CalloutServerApplication>(*args)
}

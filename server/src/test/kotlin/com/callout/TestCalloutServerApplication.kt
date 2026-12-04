package com.callout

import org.springframework.boot.fromApplication
import org.springframework.boot.with

/** 로컬 실행용: Docker로 PostgreSQL을 띄운 채 서버를 실행한다. */
fun main(args: Array<String>) {
    fromApplication<CalloutServerApplication>().with(TestcontainersConfiguration::class).run(*args)
}

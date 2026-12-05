plugins {
    // JDK 25가 없는 PC·CI에서도 Gradle이 툴체인 JDK를 자동으로 내려받게 한다
    id("org.gradle.toolchains.foojay-resolver-convention") version "1.0.0"
}

rootProject.name = "callout-server"

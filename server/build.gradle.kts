plugins {
    kotlin("jvm") version "2.4.21"
    kotlin("plugin.spring") version "2.4.21"
    kotlin("plugin.jpa") version "2.4.21"
    id("org.springframework.boot") version "4.2.0"
    id("io.spring.dependency-management") version "1.1.7"
    id("org.jlleitschuh.gradle.ktlint") version "14.2.0"
    id("dev.detekt") version "2.0.0-alpha.7"
    id("org.jetbrains.kotlinx.kover") version "0.9.11"
    id("org.sonarqube") version "7.6.0.18749"
}

group = "com.callout"
version = "0.0.1-SNAPSHOT"

java {
    toolchain {
        // 근거: docs/spec/mvp-spec.md 11장 결정 3 (가상 스레드 pinning 해결, JEP 491)
        languageVersion = JavaLanguageVersion.of(25)
    }
}

repositories {
    mavenCentral()
}

dependencies {
    implementation("org.springframework.boot:spring-boot-starter-actuator")
    implementation("org.springframework.boot:spring-boot-starter-data-jpa")
    implementation("org.springframework.boot:spring-boot-starter-flyway")
    implementation("org.springframework.boot:spring-boot-starter-validation")
    implementation("org.springframework.boot:spring-boot-starter-webmvc")
    implementation("org.flywaydb:flyway-database-postgresql")
    implementation("org.jetbrains.kotlin:kotlin-reflect")
    implementation("tools.jackson.module:jackson-module-kotlin")
    runtimeOnly("org.postgresql:postgresql")

    testImplementation("org.springframework.boot:spring-boot-starter-actuator-test")
    testImplementation("org.springframework.boot:spring-boot-starter-data-jpa-test")
    testImplementation("org.springframework.boot:spring-boot-starter-flyway-test")
    testImplementation("org.springframework.boot:spring-boot-starter-webmvc-test")
    testImplementation("org.springframework.boot:spring-boot-testcontainers")
    testImplementation("org.jetbrains.kotlin:kotlin-test-junit5")
    testImplementation("org.testcontainers:testcontainers-junit-jupiter")
    testImplementation("org.testcontainers:testcontainers-postgresql")
    testRuntimeOnly("org.junit.platform:junit-platform-launcher")
}

kotlin {
    compilerOptions {
        freeCompilerArgs.addAll("-Xjsr305=strict", "-Xemit-jvm-type-annotations")
    }
}

tasks.withType<Test> {
    useJUnitPlatform()
}

detekt {
    buildUponDefaultConfig = true
    config.setFrom(files("config/detekt/detekt.yml"))
}

ktlint {
    // 플러그인 기본값(1.5.0)은 Kotlin 2.4 컴파일러와 맞지 않아 파싱에 실패한다
    version.set("1.8.0")
}

// ktlint도 자기가 빌드된 Kotlin(1.8.0 → 2.2.21)으로 돌아야 한다. 프로젝트 Kotlin으로 올라가면 파싱에 실패한다
configurations.matching { it.name == "ktlint" || it.name.startsWith("ktlintRuleset") }.configureEach {
    resolutionStrategy.eachDependency {
        if (requested.group == "org.jetbrains.kotlin") {
            useVersion("2.2.21")
        }
    }
}

// detekt는 자기가 빌드된 Kotlin 버전으로만 돈다. 프로젝트 Kotlin(2.4.21)과 별개로 detekt 클래스패스만 고정한다
// 참고: https://detekt.dev/docs/gettingstarted/gradle#dependencies
// detekt를 올릴 때 이 값도 그 릴리스의 Kotlin 버전으로 바꾼다
configurations.matching { it.name == "detekt" }.configureEach {
    resolutionStrategy.eachDependency {
        if (requested.group == "org.jetbrains.kotlin") {
            useVersion("2.4.10")
        }
    }
}

kover {
    reports {
        filters {
            excludes {
                // 커버리지에서 빼는 것: Spring 진입점 (docs/spec/mvp-spec.md 3.2)
                classes("com.callout.CalloutServerApplicationKt")
            }
        }
    }
}

// SonarQube Cloud (docs/spec/mvp-spec.md 3.2). 조직·프로젝트 키는 SonarQube Cloud에서 만든 값과 같아야 한다
sonar {
    properties {
        property("sonar.organization", "team-callout")
        property("sonar.projectKey", "team-callout_callout-server")
        property("sonar.host.url", "https://sonarcloud.io")
        property(
            "sonar.coverage.jacoco.xmlReportPaths",
            layout.buildDirectory.file("reports/kover/report.xml").get().asFile.path,
        )
        property("sonar.coverage.exclusions", "**/CalloutServerApplication.kt")
        // 품질 게이트가 실패하면 CI도 실패하게 한다. 그래야 필수 검사 하나(server)로 게이트까지 막는다
        property("sonar.qualitygate.wait", "true")
    }
}

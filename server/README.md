# callout-server

Kotlin 2.4 · Spring Boot 4.2 · Java 25 · PostgreSQL 16. 설계는 `docs/spec/mvp-spec.md`를 봅니다.

## 준비

- **Gradle을 실행할 JDK 17 이상**이 `JAVA_HOME`에 있어야 합니다. 빌드에 쓰는 JDK 25는 Gradle이 처음 빌드할 때 자동으로 내려받습니다(foojay 툴체인).
- **Docker**: 테스트가 Testcontainers로 PostgreSQL을 띄웁니다.

## 자주 쓰는 명령 (`server/`에서)

| 하는 일 | 명령 |
|---|---|
| 린트 | `./gradlew ktlintCheck detekt` |
| 린트 자동 수정 (ktlint) | `./gradlew ktlintFormat` |
| 테스트 + 커버리지 | `./gradlew test koverXmlReport` |
| 로컬 실행 (Docker로 DB 자동 기동) | `./gradlew bootTestRun` |
| 로컬 실행 (직접 띄운 DB) | `docker compose up -d` 후 `./gradlew bootRun --args='--spring.profiles.active=api'` |

PR을 올리면 `server-ci`가 위 린트·테스트·SonarQube 품질 게이트를 그대로 돌립니다.

## 실행 역할

같은 이미지를 프로필로 나눠 띄웁니다.

| 프로필 | 켜지는 것 |
|---|---|
| `api` | REST API |
| `worker` | Collector + Dispatcher |

## 스키마

- 마이그레이션은 Flyway(`src/main/resources/db/migration`)만 씁니다. JPA는 `ddl-auto: validate`로 확인만 합니다.
- `V1__init.sql`은 `docs/design/erd-v0.sql`의 DDL 부분입니다. 스키마를 바꿀 때는 V1을 고치지 말고 `V2__설명.sql`을 추가합니다.
- 대회 진행 중에는 마이그레이션을 실행하지 않습니다.

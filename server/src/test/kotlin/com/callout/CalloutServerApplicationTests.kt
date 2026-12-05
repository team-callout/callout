package com.callout

import com.callout.common.CalloutProperties
import org.junit.jupiter.api.Test
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.context.annotation.Import
import org.springframework.jdbc.core.JdbcTemplate
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

@Import(TestcontainersConfiguration::class)
@SpringBootTest
class CalloutServerApplicationTests {
    @Autowired
    lateinit var jdbc: JdbcTemplate

    @Autowired
    lateinit var properties: CalloutProperties

    @Test
    fun `Flyway V1이 ERD v0의 테이블 11개를 만든다`() {
        val tables =
            jdbc.queryForList(
                """
                SELECT table_name FROM information_schema.tables
                 WHERE table_schema = 'public' AND table_name <> 'flyway_schema_history'
                """.trimIndent(),
                String::class.java,
            )

        assertEquals(
            setOf(
                "event",
                "fighter",
                "bout",
                "bout_fighter",
                "bout_stage_log",
                "provider_snapshot",
                "device",
                "subscription",
                "notification_outbox",
                "notification_attempt",
                "app_event",
            ),
            tables.toSet(),
        )
    }

    @Test
    fun `outbox에 알림 유효기간 열이 있다 (D-1)`() {
        val nullable =
            jdbc.queryForObject(
                """
                SELECT is_nullable FROM information_schema.columns
                 WHERE table_name = 'notification_outbox' AND column_name = 'expires_at'
                """.trimIndent(),
                String::class.java,
            )

        assertEquals("NO", nullable)
    }

    @Test
    fun `프로필 없이 띄우면 실행 역할이 모두 꺼져 있다`() {
        assertFalse(properties.api.enabled)
        assertFalse(properties.collector.enabled)
        assertFalse(properties.dispatcher.enabled)
    }
}

@Import(TestcontainersConfiguration::class)
@SpringBootTest(properties = ["spring.profiles.active=worker"])
class WorkerProfileTests {
    @Autowired
    lateinit var properties: CalloutProperties

    @Test
    fun `worker 프로필은 collector와 dispatcher만 켠다`() {
        assertFalse(properties.api.enabled)
        assertTrue(properties.collector.enabled)
        assertTrue(properties.dispatcher.enabled)
    }
}

# 콜아웃 (Callout) — Flutter 앱 v0.1

구독한 UFC 선수의 경기 직전에 알려 주는 앱입니다.
**백엔드 없이** 앱 안의 가짜 서버(`MockBackend`)로 와이어프레임 01~09 화면이 모두 동작합니다.

## 실행

플랫폼 폴더(android/ios)는 넣지 않았어요. 처음 한 번만 만들어 주세요.

```bash
cd callout
flutter create --project-name callout --org com.callout --platforms android,ios .
flutter pub get
flutter run
flutter test        # 라이브 진행·JSON 파싱·알림 중복 방지 테스트
```

> `flutter create .`는 기존 `lib/`, `pubspec.yaml`, `test/`를 덮어쓰지 않아요.
> Flutter 3.22 이상 (Dart 3.4+) 기준.

## 써 보는 순서

1. 시작하기 → 알림 허용하기
2. **일정** 탭의 "진행 중" 대회(UFC 331) → 카드에서 *다음 경기* 선수 이름을 눌러 구독
3. 6초마다 라이브 대회가 한 단계씩 진행돼요 → 앞 경기가 끝나면 상단 배너 알림
4. 배너를 누르면 해당 대회 카드로 이동하고 그 경기가 강조돼요
5. **설정 → 개발용 도구**: 진행 속도(멈춤/보통/빠르게), 한 단계 진행, 테스트 푸시, 받은 알림, 이벤트 큐 상태, API 실패 흉내, 대회 초기화

## 구조

```
lib/
  main.dart / app.dart          부트스트랩, MaterialApp, 푸시 배너
  core/
    app_scope.dart              AppServices(DI) + InheritedWidget
    router.dart                 이름 기반 라우팅, 전역 navigatorKey (푸시 탭 라우팅용)
    theme.dart                  와이어프레임 회색조 팔레트
    api/api_client.dart         ApiClient 인터페이스 + ApiException
    api/mock_api_client.dart    /v1/events, /v1/fighters, /v1/subscriptions, /v1/devices 흉내
    live/mock_backend.dart      가짜 Collector: 목 데이터 + tick마다 경기 진행 + 전이 스트림
    live/bout_transition.dart   단계 전이 (walkout / round1Start / boutEnded)
    push/push_service.dart      전이 → 구독자 필터 → 알림 (정책 C 포함), (tag,id) 덮어쓰기
    push/push_banner_host.dart  포그라운드 배너 + 알림 카드
    queue/outbox_queue.dart     이벤트 큐: 디스크 저장, 같은 대상 병합, 지수 백오프 재시도
    storage/json_list_prefs.dart  SharedPreferences에 JSON 목록 읽기·쓰기 (구독·이벤트 큐 공용)
    storage/secure_store.dart   flutter_secure_storage 래퍼 (install_id, push_token)
  data/                         EventsRepository(캐시 10초/2초), FighterRepository,
                                SubscriptionStore, SettingsStore
  models/                       UfcEvent, Bout, Fighter, Subscription, AlertType
  features/                     화면 01~09
```

### 화면 ↔ 와이어프레임

| 와이어프레임 | 파일 |
|---|---|
| 01 첫 실행 | features/onboarding |
| 02 알림 권한 | features/permission |
| 03 대회 목록 | features/events |
| 04 카드(대진표) | features/card |
| 05 선수 구독 + 알림 종류 | features/subscribe |
| 06 선수 검색 | features/search |
| 07 내 구독 | features/subscriptions |
| 08 설정 | features/settings |
| 09 푸시 알림 | core/push (배너) + features/notifications (받은 알림) |

## 데이터 흐름

```
MockBackend.tick()  ──전이──▶  PushService  ──▶  배너 / 받은 알림  ──탭──▶  CardScreen
      ▲                                     (서버 대신 구독자 필터링)
      │ JSON
MockApiClient ◀── Repositories ◀── 화면
      ▲
OutboxQueue ◀── SubscriptionStore (로컬 먼저 반영 → 큐로 서버 동기화)
```

## 실서버·실푸시로 바꿀 곳

| 할 일 | 위치 |
|---|---|
| W4 API 연결 | `ApiClient`를 구현한 `HttpApiClient` 작성 → `AppServices.bootstrap()`에서 `MockApiClient` 대신 주입. `X-Install-Id` 헤더에 `api.installId` |
| W6 FCM 수신 | `PushService`: `_onTransition` 삭제, `FirebaseMessaging.onMessage`→`deliver`, `onMessageOpenedApp`/`getInitialMessage`→`open` (앱이 꺼진 상태에서 연 알림은 data 페이로드로 `PushMessage`를 만들어 `open`) |
| Android (tag, id) | 서버가 data 메시지로 보내고 `flutter_local_notifications`의 `show(id, ..., payload)`에 tag=boutId, id=`PushSlots` 사용 → 같은 경기·단계는 덮어쓰기 |
| iOS NSE·키체인 공유 | NSE 타깃 추가 + App Group/Keychain Sharing 켜고 `PlatformSecureStore.keychainGroup` 설정. 서버는 `apns-collapse-id = boutId#stage` |
| 권한 요청 | `PushService.requestPermission()` 안을 실제 권한 요청으로 |

## 정해지지 않은 것 (와이어프레임 메모 그대로)

- 한글 이름 매핑 방식 (지금은 목 데이터에 직접 입력)
- 기본 알림을 '앞 경기 끝남'만 켤지 — 킥오프에서 확정
- 대회 당일 일정 알림 시각
- 선수 사진 소스 (지금은 이니셜 자리표시)

목 데이터의 선수·대회는 모두 가상입니다.

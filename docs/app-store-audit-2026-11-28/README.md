# MemoBooks App Store 사전 점검 — 2026-11-28

이 문서는 최초 감사 기록입니다. 이후 보완과 검증 결과는 [제출 준비 보완 결과](../store-readiness-2026-11-28/README.md)를 참고하세요.

판정: **제출 준비 미완료**. 코드 스캔은 완료했지만 스토어 메타데이터·개인정보 신고·배포용 서명 Archive·현재 빌드 실기기 검증은 확인하지 않았다. 앱이나 계정에 자동 수정·제출을 수행하지 않았다.

## 사용한 스킬과 범위

- [app-store-compliance SKILL.md](https://github.com/mjmirza/app-store-compliance/blob/8ef0596ed8be6163545050c51107eac155d73fea/agent-os/skill/SKILL.md)
- 커뮤니티 도구이며 Apple 공식 심사·승인 도구가 아니다.
- 원본 체크아웃 `/tmp/MemoBooks-app-store-compliance-20261128`, 커밋 `8ef0596ed8be6163545050c51107eac155d73fea`.
- 설치·자동 차단 훅 없이 일회성 검사. 임시 체크아웃이 제거되면 다시 다운로드해야 한다.
- 대상: 현재 수정 중인 MemoBooks 소스(iPhone + Watch). 기존 미커밋 변경은 보존했다.

도구가 출력한 최신성 문구:

> Rule pack. v2.5.3. Its 117 dated sources were verified between 2026-07-13 and 2026-11-26 (newest 2 days ago). The checks run against this dated snapshot, not the live guideline pages.

2개 출처는 60일 이상 오래됐다는 경고도 출력했다. 원문 수치: critical=0, high=3, medium=5. 도구의 CLEAR는 코드 스캔에서 치명 위험을 찾지 못했다는 뜻이며 제출 가능 판정이 아니다. [스캔 원문](guard-raw.txt)의 지역별 법률·마감일 목록은 배포 지역을 확인하지 않은 후보 목록으로, 본 앱의 법적 의무로 검증하거나 확정하지 않았다.

## 코드·설정 점검과 수정 계획

| 우선순위 | 패턴 ID / 플랫폼 / 기준 | 검토 결과와 구체적 조치 | 위치 |
|---|---|---|---|
| 높음 | APPLE-5.1.1-MISSING-PRIVACY-POLICY / Apple / 5.1.1(i) | 앱 안 개인정보 안내는 존재한다. 공개 개인정보처리방침 URL과 App Store Connect 등록은 로컬에서 확인되지 않았다. 수집·공유·보관·삭제·문의 방법을 갖춘 방침을 공개하고 스토어 및 앱 안에서 접근 가능하게 정리한다. 스캐너의 ‘안내 없음’은 부분 오탐이다. | `MemoBooks/Features/SettingsView.swift:148`, App Store Connect |
| 확인 필요 | APPLE-EXPORT-COMPLIANCE-MISSING / Apple / Export Compliance | `ITSAppUsesNonExemptEncryption`이 로컬 설정에 없다. 이것만으로 위반이나 제출 불가를 단정할 수 없다. Apple의 질문으로 실제 암호화 사용·면제 여부를 판단하고 Connect 답변 또는 적합한 plist 값을 설정한다. 근거 없이 NO를 넣지 않는다. | `MemoBooks.xcodeproj/project.pbxproj`, 배포 빌드 Info.plist, Connect |
| 중간 | APPLE-ACCESSIBILITY-REDUCEMOTION / Apple / 접근성 | 자동 미리보기 이동에 withAnimation을 사용하나 Reduce Motion을 검사하지 않는다. `accessibilityReduceMotion`에 따라 애니메이션 없이 이동하도록 보완하고 실기기에서 확인한다. 실제 심사 위반 여부를 정적 검사로 확정하지 않는다. | `MemoBooks/Features/EntryView.swift:47`, `MemoBooks/Features/HistoryView.swift` |
| 확인 필요 | APPLE-ACCESSIBILITY-COLORCONTRAST / Apple / 접근성 | 지적된 accent는 이미 밝기별 dynamic UIColor다. 전체 UI의 대비 측정은 별도로 필요하다. 색상 코드가 있다는 이유만으로 대비 실패로 확정하지 않는다. | `MemoBooks/Features/AppDesign.swift:5` 및 실제 화면 |
| 오탐 제외 | BOTH-SECURE-STORAGE / 양 플랫폼 / 보안 | 지적된 token은 `UUID()`로 생성한 일시적 요청 상관 ID다. 비밀번호·API 토큰이 아니며 해당 코드에서 UserDefaults에 저장하지 않는다. 인증정보 유출 증거로 볼 수 없다. | `WatchApp/MemoBooksWatchApp.swift:194` |
| 오탐 제외 | APPLE-ACCESSIBILITY-DYNAMICTYPE / Apple / 접근성 | 64pt 크기는 온보딩 SF Symbol 아이콘이다. 본문 고정 폰트 문제로 분류하지 않는다. 큰 글씨·VoiceOver 화면 검증은 여전히 필요하다. | `MemoBooks/Features/HomeView.swift:141` |
| 권장 | APPLE-ACCESSIBILITY-HAPTICS / Apple / 접근성 | 햅틱이 없다는 이유만으로 심사 위반을 확정할 수 없다. 저장 완료 피드백 개선 후보로 분류한다. | `WatchApp/MemoBooksWatchApp.swift` |

PrivacyInfo.xcprivacy는 스킬 내부 검증기 종료 코드 0 및 plutil 문법 검사 OK. UserDefaults 이유 코드 CA92.1, tracking=false, collected-data 목록 비어 있음. 프로젝트 Resources에는 iPhone·Watch 양쪽 포함 설정이 있다. 기존 Debug 시뮬레이터 빌드에서도 앱 루트 및 `Watch/MemoBooksWatch.app/PrivacyInfo.xcprivacy`를 확인했다. 이는 배포 Archive와 실제 네트워크 동작을 검증한 결과가 아니다.

현재 소스는 Foundation Models 로컬 모델, 기기 내 Speech 요청, WatchConnectivity와 로컬 저장을 사용한다. 자체 외부 AI 호출·광고·분석 SDK·로그인·구매 기능은 이번 확인 범위에서 발견하지 못했다. Watch 시스템 받아쓰기와 OS 백업은 Apple/사용자 설정에 따른다.

## 수동 확인 — 자동 검사와 구분

| 항목 | 현재 상태 | 제출 전에 할 일 |
|---|---|---|
| APPLE-2.3-AGE-RATING-2026 / Apple / 2.3.6 | Connect 미검사 | 실제 기능에 맞게 최신 연령·콘텐츠 질문에 답변 |
| 개인정보 라벨 | Connect·트래픽 미검사 | 외부 전송·SDK·Watch/폰·내보내기 동작과 답변을 대조. 기기 안 저장과 개발자 수집을 구분 |
| 지원 URL·스토어 설명·스크린샷 | 게시 상태 미검사, 로컬 제출 메타데이터 없음 | 공개 지원/개인정보 URL과 최종 빌드 화면·현재 기능만 설명하는 소개 준비 |
| 심사 노트 | 제출본 없음 | 로그인 없이 사용 가능, AI 지원 조건, 직접 입력 대체 경로, Watch는 연결된 iPhone이 분석한다는 점을 설명 |
| 데모 계정·백엔드 | 현재 기능상 해당 없음 | 계정/자체 서버가 없으므로 검사를 맞추려고 새로 만들 필요 없음 |
| 계정 삭제·IAP | 현재 기능상 해당 없음 | 계정 생성·유료 기능이 추가될 때 재점검. 로컬 거래 삭제·내보낸 백업의 취급은 정책에 명시 |
| Release Archive·서명·설치 | 이번 감사에서 미검사 | iPhone·Watch 릴리스 빌드, 권한 거절, AI 미지원, 오프라인, 재시작·저장·수정·삭제를 현재 빌드로 확인 |
| 배포 지역 | 미확정 | 먼저 지역을 정하고 그 지역의 공식 규정만 추가 검증. 로컬 가계부에 은행·거래소 항목을 일괄 적용하지 않음 |

## 우선 실행할 수정 목록

1. 공개 개인정보처리방침·지원 URL을 준비하고 앱/스토어 연결 및 삭제·보관 안내를 완성한다.
2. 배포 빌드의 암호화 답변, 개인정보 라벨, 연령 등급, 실제 Bundle ID·서명을 확인한다.
3. Reduce Motion을 보완하고 큰 글씨·VoiceOver·대비를 최종 UI에서 확인한다.
4. 현재 릴리스 빌드의 iPhone·Watch 실기기 테스트 후 심사 노트와 스크린샷을 확정한다.

## Apple 공식 근거

- [App Review Guidelines 5.1.1 / 5.1.2](https://developer.apple.com/app-store/review/guidelines/#privacy): 개인정보처리방침 접근, 수집·보관·삭제 설명 및 외부 AI 공유 시 고지·허락.
- [App Privacy Details](https://developer.apple.com/app-store/app-privacy-details/): 공개 Privacy Policy URL, 기기 내부 처리와 수집의 구분.
- [Export Compliance](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance): 암호화 사용에 맞는 답변·문서 확인.

이 감사는 심사 통과나 법적 적합성을 보증하지 않는다. 소스 스캔·직접 검토로 확인한 사실과 미검사 상태를 위와 같이 구분했다.

## 보조 통합 검사 실행 상태

`release-audit.py`도 실행했지만 앱 검사 전 도구 자체의 회귀 시험이 장시간 지속되어 중단했다. 이 통합 검사는 완료로 계산하지 않는다. 위 결과는 완료된 단독 guard 검사·manifest 검사·소스 직접 검토에 근거한다. 별도의 스토어 metadata 검사는 실행하지 않았다.

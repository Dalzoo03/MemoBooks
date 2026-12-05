# MemoBooks 제출 준비 보완 결과 — 2026-11-28

판정: **코드·공개 페이지·로컬 제출 자료 보완 완료. App Store 제출 승인 판정은 보류.**

## 완료한 작업

- 공개 [개인정보처리방침](https://dalzoo03.github.io/MemoBooks/privacy.html)과 [지원 페이지](https://dalzoo03.github.io/MemoBooks/support.html)를 GitHub Pages의 독립 `gh-pages` 브랜치로 게시. 두 URL과 홈 HTTP 200, 로컬 링크 및 390×844 모바일 화면·메뉴 이동 확인.
- 설정에 두 링크 추가, 앱 내 보관·삭제·별도 Watch 대기 메모·내보낸 사본 안내 보강, 번들에서 실제 앱 버전 표시.
- 두 자동 미리보기 스크롤에서 Reduce Motion 존중, Increased Contrast 색상과 장식 아이콘 대비 보강. 설정의 밝은 화면·어두운 고대비 화면을 시뮬레이터에서 직접 확인. 모든 화면의 VoiceOver·색 대비 적합성을 인증한 것은 아님.
- iPhone·Watch 모든 구성에 `ITSAppUsesNonExemptEncryption=NO`. 현재 자체 암호화/외부 SDK 없이 Apple OS 기능만 사용한다는 코드 검토와 [Apple 공식 안내](https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations)에 근거. 이후 암호화 라이브러리·외부 기능이 추가되면 재평가.
- Watch 버전 `0.2.0 (2)`로 iPhone과 일치시킴. 실제 Archive에서 발견한 Watch 아이콘 메타데이터 누락을 별도 Watch asset catalog로 해결. 기존 iPhone 아이콘 원본을 그대로 재사용.
- 한국어 스토어 제목·부제·키워드·설명·URL과 영어 심사 노트를 `metadata/`에 준비. 스킬의 metadata 검사(URL 접속 검사 포함): critical=0 / high=0 / medium=0.
- iPhone·포함된 Watch 시뮬레이터 빌드 및 `Tools/check.sh` 전체 통과.
- 실제 iOS·watchOS Release Archive 생성, 코드 서명 무결성(`codesign --verify --deep --strict`), 양쪽 버전·manifest·아이콘·암호화 값·권한 문구·companion ID를 `Tools/check-release.py`로 검증.

## Archive 위치와 서명 범위

`/Users/dalzoo/Library/Developer/Xcode/Archives/2026-11-28/MemoBooks-StoreReady-0.2.0-2.xcarchive` — Xcode 표준 Archives 위치에 보관한 로컬 산출물.

`build/MemoBooks-0.2.0-2-archive.zip` — 같은 Archive의 확장 속성을 제외한 압축 사본(Git 제외).

**개발(Development) 프로필로 서명한 Release Archive**이다. App Store 배포용 재서명·IPA export·App Store Connect 업로드/검증은 수행하지 않았다. 서명 확인을 스토어 제출 가능 판정으로 해석하지 않는다.

재검사:

```sh
python3 Tools/check-release.py "/Users/dalzoo/Library/Developer/Xcode/Archives/2026-11-28/MemoBooks-StoreReady-0.2.0-2.xcarchive" --require-signing
```

Desktop의 Archive 사본에 FileProvider/Finder 속성이 재생성되어 서명 무결성 검사가 반복 실패했다. Desktop 사본을 배포 산출물로 사용하지 않고, 확장 속성을 제외해 Xcode의 표준 Archives 위치로 보관한 뒤 서명 검사를 통과했다. 같은 내용을 확장 속성을 제외한 ZIP으로도 제공한다. 실행 파일을 수정하거나 재서명해서 숨긴 것이 아니다.

## 재검사 결과와 오탐

사용 스킬: [app-store-compliance SKILL.md](https://github.com/mjmirza/app-store-compliance/blob/8ef0596ed8be6163545050c51107eac155d73fea/agent-os/skill/SKILL.md). 자동 훅은 설치하지 않음.

> Rule pack. v2.5.3. Its 117 dated sources were verified between 2026-07-13 and 2026-11-26 (newest 2 days ago). The checks run against this dated snapshot, not the live guideline pages.

소스 검사: critical=0 / high=1 / medium=4. 정책 링크·export 설정·Reduce Motion 경고는 해소됨. 남은 항목:

| 패턴 | 우선순위 | 확인 결과 |
|---|---|---|
| BOTH-SECURE-STORAGE | 높음, 오탐 | Watch의 `token = UUID()`는 임시 요청 상관 ID이며 인증정보가 아니다. 해당 코드에서 UserDefaults에 비밀 토큰을 저장하지 않는다. |
| APPLE-ACCESSIBILITY-DYNAMICTYPE | 중간, 오탐 | 64pt는 온보딩 SF Symbol 아이콘이다. 고정 본문 글자 크기 문제가 아니다. |
| APPLE-ACCESSIBILITY-COLORCONTRAST | 중간, 기계적 경고 | 지적된 색상은 이미 동적 색상이며 고대비 분기를 추가했다. 실제 대비·VoiceOver 전체 검증은 남음. |
| APPLE-ACCESSIBILITY-HAPTICS | 중간, 권장 | 햅틱 부재만으로 심사 위반을 확정하지 않는다. 필수 제출 차단 사유로 만들지 않았다. |
| APPLE-2.3-AGE-RATING-2026 | 중간, 수동 확인 | App Store Connect의 실제 연령·콘텐츠 질문 답변 미확인. |

`.app-review-readiness.json`에는 해당 없는 로그인·서버·IAP를 이유와 함께 n/a로 기록하고, 개인정보 라벨/현재 릴리스 실기기 스크린샷 검증은 todo로 남겼다. 수동 확인을 통과한 것처럼 기록하지 않았다. 지역별 법률 마감 목록은 배포 지역을 정하지 않은 일반 후보이며 본 앱에 적용되는 의무라고 단정하지 않는다.

## Apple 계정에서 남은 일

1. App Store Connect 앱 레코드·실제 Bundle ID 소유/배포 프로필·연락처·배포 지역 확인. 현재 설치 데이터를 보존하기 위해 식별자를 임의로 변경하지 않았다.
2. 현재 동작과 네트워크를 기준으로 App Privacy 답변 확인. 현재 코드만으로 Connect의 ‘데이터 수집 안 함’ 답변이 이미 검증됐다고 주장하지 않음.
3. 최신 연령 등급 및 콘텐츠 질문 답변. 계정·배포 지역별 요구 사항도 실제 선택에 맞춰 확인.
4. 최종 현재 빌드로 폰·워치 저장·수정·삭제·권한 거절·AI 미지원·오프라인·재시작을 실기기에서 확인하고 최종 스토어 스크린샷 확정.
5. `metadata/review_information/notes.txt`와 한국어 메타데이터를 확인해 입력하고, 필요한 심사 담당자 연락처·기기 녹화는 계정 소유자가 제공. App Store 배포 서명으로 export한 뒤 검증·제출.

## 검증 자료

- [Archive 검사](archive-check.json), [ZIP 압축 해제 후 서명 재검사](zip-roundtrip.json), [서명 범위](signing.json)
- [로컬 로직·저장 검사](local-checks.txt), [메타데이터 검사](metadata.txt), [스캔 원문](guard.txt)
- [설정 밝은 화면](settings-light.png), [설정 어두운 고대비 화면](settings-dark-contrast.png)

계정 접근/신고와 현재 실기기 동작은 이 소스·시뮬레이터 감사로 대신 확인할 수 없다. 스토어 업로드·제출은 진행하지 않았다.

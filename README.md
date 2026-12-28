# 어따씀 iOS MVP

Windows + VS Code + GitHub Actions 개발용. 기존 웹 서버와 독립적인 프로젝트입니다.

## 시작
GitHub에서 빈 저장소를 생성하고 이 디렉터리 전체(.github 포함)를 push합니다.

```powershell
git init
git add .
git commit -m "Initial iOS MVP"
git branch -M main
git remote add origin https://github.com/YOUR_ACCOUNT/MoneyApp.git
git push -u origin main
```

Actions > iOS Build에서 결과 확인. Actions가 비활성화된 저장소는 먼저 활성화합니다. macos-latest 기본 Xcode에 iOS 26 이상 SDK가 필요합니다. 부족하면 해당 SDK를 제공하는 러너/Xcode로 변경해야 합니다. XcodeGen이 project.yml에서 Xcode 프로젝트를 생성합니다. 성공 시 Artifacts에 simulator ZIP이 생성됩니다. 실제 아이폰 설치용 IPA가 아닙니다. Apple 계정 및 서명 없이 빌드합니다. 공개 저장소 표준 러너는 무료이나 비공개 저장소는 할당량 및 과금 정책을 확인하세요.

## 구현 범위
SwiftUI 대시보드, 월별 이동, KRW/USD 별도 집계, Swift Charts, 수동 거래 등록/삭제, 수입/지출/환불, 로컬 JSON 원자적 저장, 시스템/라이트/다크 테마. 기존 웹 DB와 연결하지 않습니다. AI, App Intents, 달력, 환율, 예산, iCloud, 라이선스 및 데이터 이전은 후속 단계입니다. iOS 26 이상을 임시 최소 버전으로 선택했습니다. Bundle ID는 예시값입니다.

## 검증
`swift test`로 Core 테스트 실행 가능. Linux에서 4개 테스트 통과. SwiftUI 및 iOS 빌드는 GitHub Actions에서 최초 검증 필요.

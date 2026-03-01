# beeve_app

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

 Step 1: Register App ID on Apple Developer Portal

  1. Go to https://developer.apple.com → Account → Certificates,
  Identifiers & Profiles
  2. Click Identifiers → +
  3. Select App IDs → App → Continue
  4. Fill in:
    - Description: Hi-Beeve
    - Bundle ID: Explicit → com.hibeeve.app
  5. Click Register

  ---
  Step 2: Create App in App Store Connect

  1. Go to https://appstoreconnect.apple.com
  2. My Apps → + → New App
  3. Fill in:
    - Platform: iOS
    - Name: Hi-Beeve
    - Primary Language: Korean (or English)
    - Bundle ID: com.hi.beeveApp ← (will appear after Step 1)
    - SKU: com.hi.beeveApp
  4. Click Create

  ---
  Step 3: Open in Xcode and Configure Signing

⏺ Bash(open /Users/heji/Documents/hibeeve/Beeve-app/build_test/ios/Runner.
      xcworkspace)
  ⎿  (No output)

⏺ Xcode is now open. In Xcode:

  1. Click Runner in the left sidebar (top of file tree)
  2. Select Runner target → Signing & Capabilities tab
  3. Check Automatically manage signing
  4. Set Team → select your Apple Developer account
  5. Confirm Bundle Identifier shows com.hi.beeveApp

  ---
  Step 4: Build & Archive

  In Xcode:

  1. Set the device target (top bar) to "Any iOS Device (arm64)" — NOT a
  simulator
  2. Menu bar → Product → Archive
  3. Wait for build to complete (~2-5 min)
  4. Organizer window opens automatically

  ---
  Step 5: Upload to App Store Connect

  In the Organizer window:

  1. Select your archive → Distribute App
  2. Choose App Store Connect → Next
  3. Choose Upload → Next
  4. Leave all options default → Next
  5. Click Upload — wait ~5-10 min

  ---
  Step 6: TestFlight (Internal Testing)

  After upload is processed (~15-30 min):

  1. App Store Connect → Hi-Beeve → TestFlight tab
  2. Internal Testing → + → add your Apple ID as tester
  3. You'll get a TestFlight email — install the app on your iPhone

  ---
  Step 7: App Store Submission (when ready)

  1. App Store Connect → App Store tab
  2. Fill in: description, keywords, support URL, screenshots
  3. Select your build under Build
  4. Click Submit for Review

  ---
  Start with Step 1 now, and let me know when you're in Xcode (Step 3) —
  signing is often where issues come up and I can help debug!



2단계: App Store Provisioning Profile 생성

  Profiles → +
  - App Store Connect 선택 → Continue
  - App ID: com.hi.beeveApp 선택 → Continue
  - Certificate: 방금 만든 Distribution 인증서 선택 → Continue
  - Profile Name: HiBeeveAppStore → Generate → Download
  - 다운받은 .mobileprovision 파일 더블클릭 (자동 설치)

  ---
  3단계: Xcode에서 Manual Signing으로 변경

  1. Xcode → Runner 타겟 → Signing & Capabilities
  2. Automatically manage signing 체크 해제
  3. Release 탭 선택
  4. Provisioning Profile → HiBeeveAppStore 선택

  ---
  4단계: 다시 Archive

  Product → Archive 재시도
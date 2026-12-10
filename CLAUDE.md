# EasyDeck

맥(`Sources/*.swift`, `build.sh`)과 윈도우(`windows/*.cs`, GitHub Actions에서 빌드) 두 가지 판이 있습니다.

## 기존 기능은 항상 유지
- 고치거나 기능을 넣은 뒤, 배포 전에 반드시 점검을 돌려 모두 통과해야 한다.
  - 맥: `./test.sh` (`build.sh` 도 먼저 이 점검을 돌림. 급할 때만 `SKIP_TESTS=1`)
  - 윈도우: `windows/**` 를 푸시하면 GitHub Actions 가 `EasyDeck.exe --selftest` 를 돌림 (결과는 Actions 로그 · `selftest` 아티팩트)
- 버그를 고치면 그 버그를 다시 잡는 점검을 하나 더한다 (맥 `Sources/SelfTest.swift`, 윈도우 `windows/Program.cs` 의 `SelfTest`).
- 맥과 윈도우의 보호 장치(가져오기 확인, 네트워크 파일 막기, 끌어 놓은 글자 정리, 값 범위 제한)는 한쪽을 고치면 다른 쪽도 맞춘다.
- 기존 기능을 빼거나 동작을 바꿀 때는 먼저 여쭙는다.
- 점검은 실제 자료와 실제 앱을 건드리지 않는다. 맥 점검은 `EASYDECK_DATA_DIR` 임시 폴더를 쓰고, 이 값 없이 자체 점검을 켜면 멈춘다.

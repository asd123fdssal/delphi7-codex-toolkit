# Codex Development Toolkit 1.1.1

유지보수 패치: 중첩 PowerShell/CI 호출에서 Skill 참조 시험의 Scope 오류를 수정했습니다. 제품 payload와 runtime 바이트는 동일합니다. [릴리스 노트](RELEASE-NOTES.md)를 참고하세요.

v1.1.0의 [프로젝트 분석](docs/user/project-analysis.ko.md)·[필요할 때 여는 예제](docs/example-index.md), 기존 [정적 검사](docs/user/static-analysis.ko.md)와 [공개 합성 시험](tests/README.md)을 제공합니다.

[English](README.md) · [릴리스 노트](RELEASE-NOTES.md)

## 프로젝트

Codex에서 Delphi 7 작업을 돕는 Toolkit입니다. 작업별 Skill, 원시 바이트를 보존하는 읽기 분석, 명시적 프로젝트 지침과 사용자 scope 설치를 제공합니다. Win32와 기존 VCL/RTL이 대상이며 현대 Delphi나 다른 언어 스택은 지원 대상이 아닙니다.

## 주요 기능

- Skill 12종·참조 5개·설치 17파일 구조를 유지하며 원작성 Pascal 예제 블록 28개를 필요할 때 로드.
- 프로젝트·의존성 읽기 분석, 외부 파일 명시 등록, 확장된 CFG/DOF 진단. 엄격한 빌드 준비 계약은 별도 유지.
- 인코딩·호환성·PAS–DFM 정적 검사.
- 프로젝트 지침의 명시 plan/apply, MCP 등록 제안.
- 소유 scope의 설치·상태·백업·갱신·내용 복원·제거 및 제한된 intent 중단.

## 지원 환경

Windows/NTFS의 기본 Administrator 계정을 우선합니다. 다른 물리 PC·신규 사용자·일반 사용자/비상승 세션은 미검증입니다. 계정명만으로 elevation이나 OS 격리 성공을 판단하지 않습니다. [환경 안내](docs/user/environment.md)를 확인하세요.

## 요구 사항

PowerShell 도구는 PowerShell 7.4 이상, Python 도구는 Windows/Python 3.13 이상이 필요합니다. Windows PowerShell 5.1은 지원하지 않습니다. 소스 읽기에는 Delphi가 필요하지 않습니다. 컴파일에는 별도 라이선스와 검토된 Delphi 설치·호스트가 필요합니다. Skill 사용에는 해당 파일을 발견하고 읽을 수 있는 Codex 호스트가 필요합니다.

## 설치

별도 제공된 SHA-256과 ZIP을 대조한 뒤 새 폴더에 압축을 풉니다. 해당 폴더의 PowerShell 7.4 이상에서 대상을 확인하고 명시적으로 적용합니다.

```powershell
$packages = Join-Path $env:LOCALAPPDATA 'CodexToolkitPackages'
pwsh -NoProfile -File ./Toolkit.ps1 -Action install -PackageRoot $packages
pwsh -NoProfile -File ./Toolkit.ps1 -Action install -PackageRoot $packages -Apply
pwsh -NoProfile -File ./Toolkit.ps1 -Action status -PackageRoot $packages
```

관리 명령은 runtime과 package를 검사하고 17파일 배치, 기존 보호 도구를 통한 누락 부모 준비, Scope·해시·새 PlanId 전달을 처리합니다. `$packages`와 그 기록·백업을 보존하고 압축을 푼 runtime과 분리하세요. JSON 편집이나 해시 복사는 필요 없습니다. 출처 불명·이전 방식의 namespace는 인수하지 않고 거부합니다. 적용 전 [설치·제거 안내](docs/user/installation.ko.md)를 읽으세요. 완료 후 Codex에서 새 대화를 열고, Skill 목록이 갱신되지 않을 때만 정상 재시작하세요.

## 빠른 시작

압축을 푼 루트에서 허용된 파일을 컴파일 없이 검사합니다.

```powershell
pwsh -NoProfile -File ./stacks/delphi7/scripts/check-encoding.ps1 -Root '<허용된 프로젝트 절대 경로>' -Path 'Main.pas' -Json
```

JSON과 실제 종료값을 함께 읽으세요. 0은 선택한 정적 검사에서 보고할 문제가 없다는 뜻입니다. [읽기 전용 빠른 시작](docs/user/quick-start.ko.md)으로 이어집니다.

## Skill 사용

Delphi 7 작업을 자연어로 요청하고 필요한 경우 Skill 이름을 명시합니다. 작업·위험에 맞게 선택하며 발견과 실제 로딩·적용을 구분합니다. [Skill 목록](docs/user/skills.md)과 [예제 색인](docs/example-index.md)을 확인하세요. 예제는 선언 대조·정적 검토 수준이며 실제 컴파일·실행은 하지 않았습니다. 생산성·비용·품질 개선율은 보장하지 않습니다.

## 프로젝트 연동

먼저 [프로젝트 분석](docs/user/project-analysis.ko.md)([English](docs/user/project-analysis.md))과 [프로젝트 연동](docs/user/integration.ko.md)을 확인하세요. 외부 등록은 호출자가 선언한 파일과 pin의 일치를 검사합니다. 출처 필드는 호출자 주장이며 제작사 출처 인증이나 실제 컴파일러 선택 증거가 아닙니다. CFG/DOF 진단 확대는 엄격한 빌드 준비의 거부 조건을 완화하지 않습니다. project-guide plan은 읽기 전용이고 명시 apply는 새 AGENTS.md 하나만 작성합니다. 기존 지침은 덮어쓰지 않습니다. MCP 등록 제안은 실행 승인을 만들거나 서버를 설치·재시작하지 않습니다.

## 빌드와 검증

빌드 검토의 pendingReview는 실행 허가나 빌드 성공이 아닙니다. 일반 프로젝트 자동 컴파일은 지원하지 않으며 OS 격리가 필요한 외부·미신뢰 프로젝트 실행은 비활성입니다. 정적 결과와 원시 소스·설정, 로그·숫자 종료값·산출물 증거를 구분하세요. [도구 안내](docs/user/tools.md)를 참고하세요.

이 소스에서 배포 압축을 재현하려면 존재하는 빈 출력 폴더를 지정합니다.

```powershell
pwsh -NoProfile -File ./tools/release/build.ps1 -OutputDirectory '<new-existing-empty-directory>'
```

고정된 입력으로 새 ZIP 하나만 만들며 Delphi 컴파일·Skill 설치·기존 압축 덮어쓰기를 하지 않습니다. 압축 재현은 호스트 검증이나 실행 승인이 아닙니다. [시험 안내](tests/README.md)에 공개 합성 시험과 포함된 CI workflow를 설명합니다. 로컬 검증 결과와 구분하여, 이번 릴리스의 GitHub-hosted workflow 실행은 미실시입니다.

## 갱신과 제거

같은 PackageRoot에서 `Toolkit.ps1 -Action update`, `backup`, `restore`, `uninstall`을 사용합니다. `-Apply` 없이 미리 보고 해당 작업만 적용하세요. 관리 명령이 기존 Scope·새 PlanId·소유권·해시 검사를 이어받습니다. `repair`는 준비 전 가능한 intent-only 중단만 지원하며 일반 복구가 아닙니다. 비소유·사용자 수정 파일과 기록을 보존하고 unknown/manualRequired에서 중단합니다. [수명주기 안내](docs/user/installation.ko.md)를 참고하세요.

## 제한

v1.1.0의 교차 버전 수명주기 32검사는 synthetic Home에서 백업·갱신·복원·제거를 확인한 증거입니다. 이번 버전의 실제 사용자 설치·갱신은 수행하지 않았습니다. 과거 실제 사용자 한 환경의 최초 설치·발견은 관측했지만 최신 실제 사용자 전체 수명주기와 다른 PC는 미검증입니다. 전체 SACL·파일ID 복원이나 일반 강제 종료 rollback은 지원하지 않습니다. [알려진 제한](docs/user/known-issues.ko.md)을 확인하세요.

## 문제 해결

최초 오류·종료값·부분 상태를 보존합니다. 잠금 삭제, 소유 기록 편집, 지문 재설정, ACL/UAC 완화로 거부를 우회하지 않습니다. [문제 해결 안내](docs/user/troubleshooting.ko.md)를 참고하세요.

## 라이선스

[LICENSE](LICENSE), [NOTICE](NOTICE.md), [파일별 권리 기록](licenses/original-files.json)의 적용 범위를 확인하세요. Delphi, 독점 RTL/VCL/Help, 상용 컴포넌트와 사용자 업무 소스는 포함하지 않습니다.

# 설치·갱신·제거

[English](installation.md) · [사용자 안내](README.ko.md) · [알려진 제한](known-issues.md)

## 권장: 하나의 관리 명령

릴리스 ZIP의 체크섬을 확인하고 새 폴더에 압축을 푼 뒤 PowerShell 7.4 이상을 엽니다. 부모가 존재하고 압축을 푼 runtime 및 Skill/설정 관리 경로와 분리된 영구 package 디렉터리를 선택합니다.

```powershell
$packages = Join-Path $env:LOCALAPPDATA 'CodexToolkitPackages'
pwsh -NoProfile -File ./Toolkit.ps1 -Action install -PackageRoot $packages
pwsh -NoProfile -File ./Toolkit.ps1 -Action install -PackageRoot $packages -Apply
pwsh -NoProfile -File ./Toolkit.ps1 -Action status -PackageRoot $packages
```

첫 명령은 사용자·대상·변경 내용을 표시합니다. `-Apply`로 표시된 작업을 허용하고 확인 프롬프트에 응답합니다. `-WhatIf`는 항상 미리보기입니다. 관리 명령이 runtime13과 package17 검증, 불변 package 사본 배치, 기존 보호 도구를 통한 누락 부모 준비, 정규 Scope 해시와 새 PlanId 전달을 처리합니다. JSON 편집·package 수동 복사·해시 전사는 필요 없습니다. PackageRoot와 Scope/관리 receipt·package·거래 이력·백업을 보존하세요.

같은 PackageRoot로 `-Action backup`, `update`, `restore`, `uninstall`, `repair`를 사용합니다. 먼저 미리 본 뒤 `-Apply`를 추가하세요. 백업 번호를 생략하면 사용하지 않은 `bN`을 선택하므로 반환 번호를 기록합니다. 복원에는 `-Backup bN`이 필요합니다. 갱신은 새 릴리스의 검증된 runtime에서 실행합니다. 제거 후 관리 파일 부재를 확인하며 비소유 파일·package·백업·이력은 보존합니다. `repair`는 준비 시작 전 가능한 intent-only 중단만 지원하며 일반 강제 종료 복구가 아닙니다. `-Confirm:$false`는 프롬프트만 생략하고 보호 검사는 유지합니다.

편의 명령에는 그 명령이 작성한 온전한 관리 receipt가 필요합니다. receipt 없는 이전/불명 설치는 인수하지 않고 거부합니다. 기존 v1.0.0 **current-user** 설치는 원래 승인된 Scope·해시로 아래 고급 엔진 계약을 계속 사용할 수 있습니다. 원래 기록을 재생성하지 마세요. 초기 개발/legacy namespace 마이그레이션은 미지원입니다.

설치 후 새 Codex 대화에서 `delphi7*` 12종의 활성 상태와 실제 지침 사용을 확인하세요. 오래된 목록이 남을 때만 정상 재시작합니다. 발견은 로딩·정확한 적용의 증명이 아닙니다. Codex 설정·기존 AGENTS.md·Delphi·MCP 설정은 변경하지 않습니다.

아래는 **고급 수동 API** 설명이며 관리 명령 사용자가 추가로 수행할 절차가 아닙니다.

## 범위와 준비

Windows/NTFS·PowerShell 7.4 이상이 필요하며 기본 Administrator 계정을 우선합니다. 다른 PC·신규 사용자·일반 사용자/비상승은 미검증입니다. 현재 PC의 수명주기 검증은 합성 호스트를 사용합니다. 과거 실제 사용자 최초 설치·발견이 최신 실제 사용자 전체 수명주기 성공을 뜻하지 않습니다.

고정된 12 Skill과 5참조를 일반 파일로 설치합니다. AGENTS/config 자동 통합, Delphi/MCP/시스템 설정 변경, 기존 관리 namespace 인수는 하지 않습니다. 기존 namespace가 있으면 새 scope는 `ManagerNamespaceExists`로 거부됩니다. PackageRoot 변경으로 우회할 수 없습니다. 기존 설치 작업에는 그 설치의 소유권·현재 지문·백업·복원 범위를 별도로 검토해야 합니다.

## Runtime과 package 분리

ZIP의 별도 SHA-256을 확인하고 새 폴더에 풉니다. [current-user-runtime.json](../../installers/codex-skills/current-user-runtime.json)의 정확한 13파일과 상대 디렉터리를 보존합니다. 별도 `p1`에는 원시 package.json과 mapping의 17개 Skill/참조를 배치하고 고지를 보존합니다. runtime을 PackageRoot 안에서 실행하지 않습니다.

```text
<runtime-root>/installers/codex-skills/current-user-skills.ps1
<package-root>/p1/package.json
<package-root>/p1/stacks/delphi7/skills/...
<package-root>/current-user-scope.json
```

Home·SID·컴퓨터가 실제 호스트와 일치해야 합니다. PackageRoot는 Home 자체/조상, `.agents`, `.codex`, `.codex-dev-toolkit`, runtime installers와 겹칠 수 없습니다. HOME만으로 대상을 승인하지 않으며 package 재직렬화나 scope/소유 기록 재핀으로 충돌을 우회하지 않습니다. 같은 바이트의 기존 파일도 인수하지 않습니다.

Home과 loader 부모 `.agents`, `.agents/skills`, `.codex`, `.codex/skills`가 있어야 합니다. 누락 시 [별도 부모 준비](../../installers/codex-skills/PARENT-BOOTSTRAP.md)의 읽기 plan→명시 apply를 검토합니다. 정확한 네 디렉터리 준비는 Skill 설치나 scope 승인과 별개입니다.

## Scope 제안과 상태 읽기

placeholder를 검토한 절대 경로로 바꾸세요. 다음은 파일을 쓰지 않는 제안입니다.

```powershell
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$runtime = '<runtime-root>'
$packages = '<package-root>'
$cli = Join-Path $runtime 'installers/codex-skills/current-user-skills.ps1'
& $cli -Action scope -HomePath $env:USERPROFILE -UserSid $identity.User.Value -ComputerName $env:COMPUTERNAME -PackageRoot $packages
$LASTEXITCODE
```

host·부모·동명 파일·소유권 충돌 시 중단합니다. 검토 후 반환 `canonicalJson`만 지정된 새 scopeFile에 CreateNew, UTF-8 BOM 없음, 추가 개행 없음으로 저장합니다. 원시 SHA-256을 반환 scopeSha256과 대조하고 그대로 보존합니다. 다른 설치의 scope나 receipt는 복사하지 않습니다.

```powershell
$scope = @{ ScopeFile = '<reviewed-package-root>/current-user-scope.json'; ScopeSha256 = '<approved-raw-sha256>' }
& $cli @scope -Action status
$LASTEXITCODE
```

status는 기본 읽기 action입니다. 변경용 Operation/Package/PlanId를 주지 않습니다. status·manualRequired·transaction·phase·items·reason을 함께 봅니다. `actualScopeSupported=true`는 scope 분류일 뿐 설치·Skill 로드·컴파일 성공이 아닙니다.

| 종료값 | 의미 |
|---|---|
| 0 | 요청 정상 완료. absent/initialized/installed/removed를 구분하며 0만으로 설치 완료가 아닙니다. |
| 1 | unknown/manualRequired 상태 또는 실행 불가 recovery-plan. 쓰기를 멈추고 기록을 보존합니다. |
| 2 | 본문에서 잡힌 인자·import·처리 오류. 최초 메시지는 stderr에 있습니다. |
| 기타 비정상 | 본문 전 바인딩·정책 오류 등이며 JSON이 없을 수 있습니다. |

stdout은 UTF-8 JSON입니다. 누락·손상된 출력은 성공이 아니며 개인 경로·SID·원시 로그는 로컬에 보존합니다.

## 새 계획 후 명시 적용

action/operation은 대소문자를 구분하는 소문자입니다. 단계마다 읽기 plan의 대상·소유권·현재 해시·백업을 검토한 뒤 같은 인수와 정확한 PlanId로 apply합니다. initialize는 namespace만 준비하며 install은 별도입니다. PlanId는 변경 탐지값이지 접근 권한이 아닙니다.

```powershell
& $cli @scope -Action plan -Operation initialize -Package p1 -PackageSha256 '<approved-p1-package-sha256>'
# 위 계획 검토 후에만 실행:
& $cli @scope -Action apply -Operation initialize -Package p1 -PackageSha256 '<approved-p1-package-sha256>' -PlanId '<reviewed-initialize-planId>'
& $cli @scope -Action plan -Operation install -Package p1 -PackageSha256 '<approved-p1-package-sha256>'
# 별도 install 계획 검토 후에만 실행:
& $cli @scope -Action apply -Operation install -Package p1 -PackageSha256 '<approved-p1-package-sha256>' -PlanId '<reviewed-install-planId>'
```

- 백업: `-Action backup-plan -Backup bN` 후 `-Action backup -Backup bN -PlanId <plan> -ReceiptSha256 <receipt>`. 기존 백업은 덮어쓰지 않습니다.
- 갱신: `-Operation update -Package pN -PackageSha256 <raw-package-hash>`의 새 plan 후 같은 인수와 새 PlanId로 apply합니다. 소유 기록·직전 설치 해시가 일치해야 합니다.
- 복원: `-Operation restore -Package bN -PackageSha256 <backup-package-hash>`로 plan/apply합니다. 동일 설치의 검토한 백업만 사용하며 `-Backup`은 restore 인수가 아닙니다.
- 제거: `-Operation uninstall`로 plan/apply하며 Package/PackageSha256을 주지 않습니다. 비소유·사용자 수정 파일과 백업·거래/오류 기록을 보존합니다.

plan/apply는 별도 두 action입니다. 재설치·다운그레이드도 새 계획이 필요합니다. 사용자 수정 덮어쓰기, 상태 편집, 잠금 삭제, 재핀, 상위 폴더 재귀 삭제로 거부를 우회하지 않습니다. 설치 상태와 실제 Codex의 발견·로딩·적용은 별도입니다.

## 실패와 제한된 복구

실패·unknown/manualRequired이면 다음 쓰기를 중단하고 최초 오류·부분 파일·receipt·백업을 보존합니다. `-Action recovery-plan`은 대상 준비 전의 유효한 current-user schema102 intent만 평가합니다. `action=abortIntentOnly`와 PlanId가 있는 검토된 계획만 같은 scope의 `-Action abort -PlanId <reviewed-planId>`로 종료할 수 있습니다. aborted.json만 추가하며 기존 payload·기록을 삭제/변경하지 않습니다. 다음 작업에는 별도 새 계획이 필요합니다.

preparation-started.json이 있으면 대상 변경이 없어 보여도 abort 불가입니다. PreparationAlreadyStarted는 manualRequired/action=none/applySupported=false/stateVerified=false이며 PlanId가 없습니다. 손상·동시 변경·잔류 잠금·이전 계약 거래는 수동 판단 대상입니다. 준비/게시 후 rollback, 일반 강제 종료 복구, 전체 SACL·파일ID 보존/복원은 지원하지 않습니다. 자세한 API는 [영문 계약](../../installers/codex-skills/CURRENT-USER.md)을 참고하세요.

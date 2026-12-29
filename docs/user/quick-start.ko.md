# 읽기 전용 빠른 시작

[English](quick-start.md) · [사용자 안내](README.ko.md)

Skill을 먼저 설치하려면 [간단한 설치 절차](installation.ko.md)를 사용하세요. 아래 프로젝트 조사 명령은 설치와 별개이며 읽기 전용입니다.

## 1. 허용된 입력 선택

Windows/Python 3.13 이상에서 이미 존재하고 읽기 허용된 좁은 프로젝트를 사용합니다. 압축을 푼 배포 루트에서 실행하며 Delphi나 Skill 설치는 필요하지 않습니다. placeholder를 검토한 절대 경로로 바꾸세요. 예제는 프로젝트를 생성하지 않습니다.

UTF-8 BOM 없는 JSON에 다음 세 키만 지정합니다.

```json
{
  "project_root": "<허용된 프로젝트 절대 경로>",
  "entry": "Tiny.dpr",
  "codecs": {}
}
```

빈 codecs는 ASCII 입력용입니다. 비ASCII 파일의 codec은 별도 근거가 있는 파일별 읽기 가정이며 원래 인코딩 확정이 아닙니다.

## 2. 조사와 결과 확인

```powershell
$python = '<Python 3.13+ 실행파일 절대 경로>'
$requestPath = '<검토한 요청 JSON 절대 경로>'
$raw = & $python -I -B -X utf8 ./stacks/delphi7/scripts/prepare-build-review.py --inspect-json $requestPath
$code = $LASTEXITCODE
$report = $raw | ConvertFrom-Json -ErrorAction Stop
$report
$code
```

종료0/state=inspectionPartial은 제한된 보고서 생성만 뜻합니다. issues·미해결·잘림을 확인하세요. approvalGranted/executionEnabled/writeEnabled는 false입니다. JSON 누락·파싱 실패·비정상 종료는 성공이 아닙니다. 개인 경로·지문은 로컬에 보존하고 공유 전에 정제합니다. [연동 안내](integration.ko.md)를 참고하세요.

## 3. 지침 선택

Codex가 필요한 [Skill](skills.md)을 발견하고 실제로 읽는지 확인합니다. 자연어 요청으로 선택될 수 있지만 다른 사용자의 설치를 자신의 설치 상태로 가정하지 않습니다. 필요하면 [설치 안내](installation.ko.md)를 따르세요.

프로젝트 지침은 읽기 계획부터 확인합니다.

```powershell
pwsh -NoProfile -File ./common/project-activation/project-guide.ps1 -Action plan -Root '<허용된 프로젝트 절대 경로>' -Target delphi7 -Task review
```

관측상 단일 진입점과 지침 충돌 없음이 필요합니다. 실제 쓰기는 [별도 명시 apply](../../common/project-activation/README.md)이며 계획 요청으로 자동 실행되지 않습니다. 포함된 정적 검사는 [도구 안내](tools.md)에 있습니다.

# 프로젝트 연동과 빌드 검토

[English](integration.md) · [사용자 안내](README.ko.md) · [도구](tools.md)

접근 허용된 로컬 고정 드라이브의 절대 경로를 사용합니다. 예제는 압축을 푼 루트 기준입니다. 읽기 조사, 검토 manifest, 지침 작성과 컴파일은 별도 작업이며 앞 단계가 다음 단계의 권한을 만들지 않습니다.

## 읽기 전용 조사

UTF-8 BOM 없는 JSON에 정확히 세 키를 지정합니다.

```json
{
  "project_root": "<허용된 프로젝트 절대 경로>",
  "entry": "Demo.dpr",
  "codecs": {}
}
```

```powershell
python -I -B -X utf8 ./stacks/delphi7/scripts/prepare-build-review.py --inspect-json '<조사 요청 JSON 절대 경로>'
$LASTEXITCODE
```

컴파일러·work 폴더 없이 CFG/DOF 기록, DPR/DPK·Unit 선언의 literal 참조, 내부 후보·동명 PAS/DCU·지문·미확인을 보고합니다. 외부 검색 경로/response file은 읽지 않고 조건 분기 활성 여부도 평가하지 않습니다. Unit implementation imports·메서드 본문·뒤쪽 include는 제한된 선언 조사 범위 밖입니다. 후보 목록은 컴파일러가 선택한 의존성이 아닙니다.

종료0/state=inspectionPartial은 보고서 생성만 뜻합니다. 종료2는 입력/읽기 차단, 종료1은 분석 불가입니다. issues·configurationIssues·truncated·settingsOmitted를 확인하세요. approvalGranted/executionEnabled/writeEnabled는 false입니다. 경로·지문은 개인 자료로 보존합니다.

dependencySummary는 참조를 묶지만 해결하지 않습니다. conditions는 어휘 문맥이며 활성 분기가 아닙니다. configuredUnitHints는 허용된 내부 검색 디렉터리의 항목 이름만 보고하며 해당 파일 내용·무결성·선택을 검증하거나 unresolved 상태를 바꾸지 않습니다. 설정 비교의 sameRecordedText/sameNormalizedValue는 실제 유효 옵션·IDE 동등성이 아닙니다. 중복·손상·미지원·잘림은 보류하고 기본값·우선순위를 추정하지 않습니다.

기본은 ASCII입니다. `{"Demo.dpr":"cp949"}` 같은 codec은 별도 근거가 필요한 파일별 읽기 가정입니다. 왕복 성공이나 후보 하나로 원래 인코딩이 확정되지 않으며 encodingConfirmed는 false입니다. 재인코딩·쓰기는 하지 않습니다.

## 엄격한 빌드 검토

허용된 소스·컴파일러/RTL 범위와 기존의 빈 work 폴더가 필요합니다. UTF-8 BOM 없는 요청은 최대 1 MiB이며 다음 아홉 키를 모두 가집니다. 도구는 폴더를 생성하지 않습니다. search/defines의 null은 CFG 검토 제안을 유지할 뿐 IDE 기본값 선택이 아닙니다.

```json
{
  "project_root": "<허용된 프로젝트 절대 경로>",
  "entry": "Demo.dpr",
  "compiler_root": "<허용된 컴파일러 절대 경로>",
  "dcc32": "DCC32.EXE",
  "work_root": "<존재하는 빈 work 절대 경로>",
  "timeout_seconds": 30,
  "codecs": {"Demo.dpr": "cp949"},
  "search": null,
  "defines": null
}
```

```powershell
python -I -B -X utf8 ./stacks/delphi7/scripts/prepare-build-review.py --request-json '<검토 요청 JSON 절대 경로>'
$LASTEXITCODE
```

종료0은 pendingReview이고 approvalGranted/executionEnabled는 false입니다. 종료2는 차단, 종료1은 검토 불가입니다. diagnostic.file/line, projectionRequired, unresolvedPackages, hostReviewRequired를 확인하세요. 중복 JSON 키·임의 승인 필드·모호한 의존성·미지원 설정은 거부합니다. 거부를 피하려고 원본 CFG/DOF를 삭제·변환하거나 첫 차단 뒤 나머지 입력도 조사됐다고 가정하지 않습니다.

제한된 설정 문법만 보존하며 모든 IDE 옵션을 지원하지 않습니다. DOF-only는 적용하지 않는 metadata이고 빈 Compiler NamespacePrefix도 namespace 기능 지원이 아닙니다. 경고는 정확한 UNSAFE_TYPE/UNSAFE_CODE/UNSAFE_CAST ±만, stack은 제한된 십진수 쌍만, alias는 제한된 단일 단계 이름만 허용합니다. 중복·미지원 값·충돌·외부 경로·체인/순환은 차단합니다. 세부 범위는 [영문 계약](integration.md#strict-build-review)을 참고하세요. 일치하는 기록도 실행 승인이 아닙니다.

## 프로젝트 지침

```powershell
pwsh -NoProfile -File ./common/project-activation/project-guide.ps1 -Action plan -Root '<허용된 프로젝트 절대 경로>' -Target delphi7 -Task review
# content/holds/selectedEntry/planId를 검토한 뒤에만:
pwsh -NoProfile -File ./common/project-activation/project-guide.ps1 -Action apply -Root '<허용된 프로젝트 절대 경로>' -Target delphi7 -Task review -PlanId '<returned-planId>'
```

[지침 계약](../../common/project-activation/README.md)은 관측상 단일 진입점과 지침 충돌 없음을 요구합니다. 소문자 plan은 읽기 전용이고 apply는 새 AGENTS.md 하나만 만듭니다. 기존 지침을 병합/덮어쓰지 않으며 오래된 계획·위험 경로는 거부합니다. 부분 출력은 보존합니다. 파일 생성은 컴파일러 버전·호스트 로딩·Skill 활성화 증거가 아닙니다.

## MCP 등록 제안

호스트별 d7.reviewed-projects.v1 프로필의 ID·request·RTL/SystemRoot·지문은 별도로 검토합니다. 다른 PC의 프로필이나 소진된 승인을 복사하지 않습니다.

```powershell
python -I -B -X utf8 ./stacks/delphi7/scripts/prepare-mcp-registration.py --profile '<검토한 profile.json 절대 경로>' --profile-sha256 '<검토한 원시 sha256>' --output '<새 비공개 proposal.json 절대 경로>'
```

포함된 mcp-runtime.json의 정확한 여섯 모듈 지문과 프로필 최상위 구조를 검사합니다. 내부 request/pin 파일은 열지 않습니다. 기존 출력은 거부하고 빈 실행 grant tuple의 제안만 작성합니다. 정상0/state=written은 설치·재시작·컴파일 승인이나 전체 입력 검증이 아닙니다. 개인 경로/ID를 공개하지 말고 실제 호스트 연결·백업/복원·읽기 inspect를 별도로 검토하세요.

## 컴파일 경계

일반 프로젝트 자동 컴파일은 지원하지 않습니다. 신뢰하는 입력·정확한 컴파일러/옵션·출력 범위가 검토된 별도 Pascal MCP 계약만 사용합니다. 원본 지문·raw 로그·숫자 종료값·산출물·프로세스 종료 증거를 보존합니다. EXE/BPL 실행과 IDE 패키지 설치는 별도입니다. OS 격리가 필요한 외부·미신뢰 프로젝트 실행은 비활성이며 셸 DCC32나 다른 컴파일러로 거부를 우회하지 않습니다.

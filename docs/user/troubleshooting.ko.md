# 문제 해결과 원본 보호

[English](troubleshooting.md) · [사용자 안내](README.ko.md) · [알려진 제한](known-issues.ko.md)

## 원본 바이트 보존

PAS/DPR/DPK/INC/DFM/CFG/DOF/RES의 원시 해시·인코딩·BOM·개행과 허용된 백업을 보존합니다. 시스템 ACP, 콘솔 표시, 디코딩 왕복만으로 인코딩을 확정하지 않습니다. 인코딩이 모호하면 변환·비ASCII 편집을 보류합니다. 바이너리 DFM/RES를 텍스트 편집기로 저장하거나 폼을 자동 변환하지 않습니다. PAS–DFM의 클래스·컴포넌트·이벤트·리소스 연결을 함께 확인하고 일부만 변경됐다면 로드·빌드를 중단합니다.

CFG/DOF의 검색 경로·조건 정의·리소스를 보존합니다. 제네릭·익명 메서드·for-in·인라인 변수·UnicodeString·현대 namespace Unit 등 Delphi 7 미지원 기능을 도입하지 않습니다. 정적 패턴에 없다는 이유만으로 새 API가 호환된다고 판단하지 않습니다.

## 주요 거부와 대응

| 증상 | 대응 |
|---|---|
| UnsupportedHost / Python 없음 | Windows·PowerShell 7.4 이상 또는 명시한 Python 3.13 이상 실행파일을 확인합니다. 접근 거부와 미설치를 구분하고 전역 정책·ACL을 완화하지 않습니다. |
| JSON 없음/손상 | 실제 종료값·stderr를 보존합니다. 바인딩·정책 오류가 JSON 출력 전에 발생할 수 있습니다. 출력 누락은 성공이 아닙니다. |
| ReparsePointDenied / FileLinkDenied / OutsideScope | 허용 루트와 실제 경로를 검토합니다. 링크·ACL 변경으로 통과를 강제하지 않습니다. |
| mixed / ambiguous / conflict | 스택·진입점 후보를 검토합니다. 다른 목표를 강제하거나 하위 프로젝트를 임의 선택하지 않습니다. |
| ExistingGuideNeedsReview / GuideApplyHeld / PlanChanged | 기존 지침을 보존합니다. 변경된 입력을 검토하고 PlanId를 편집하는 대신 새 계획을 받습니다. |
| Encoding unknown / ComplexDfm / VisibilityUnconfirmed | 원시 바이트를 보존하고 출처·연결을 수동 검토합니다. 분석 한계이며 폼 로드·호환성 성공이 아닙니다. |
| 미지원 CFG/DOF | 원본 설정과 진단 위치를 유지합니다. 제한된 읽기 조사를 사용하며 설정 삭제로 엄격한 검토를 우회하지 않습니다. |
| ManagerNamespaceExists | 새 scope는 기존 namespace를 인수할 수 없습니다. PackageRoot 변경은 소유권 문제를 해결하지 않습니다. 기존 설치 작업은 별도로 검토합니다. |
| host/부모 불일치 | 실제 프로필·SID·컴퓨터와 기존 부모를 확인합니다. HOME 치환, scope 복사, 변경된 식별자의 재핀으로 우회하지 않습니다. |
| 취소 후 prepared | 준비 상태는 보존됐고 요청 작업은 적용되지 않았습니다. 검증 상태를 읽고 준비되면 같은 작업을 재개하세요. Scope나 receipt를 삭제하지 마세요. |
| manager receipt 없는 기존 설치 | 편의 명령은 인수할 수 없습니다. 원래 Scope·해시와 검토된 고급 절차를 사용하고 receipt를 수동으로 만들지 마세요. |
| Release integrity check failed | 별도 체크섬이 확인된 릴리스를 다시 풉니다. runtime·package 지문을 편집하지 마세요. |
| PathAliasDenied | 실제 디스크의 철자와 대소문자를 사용하세요. 링크·짧은 경로 별칭으로 우회하지 마세요. |
| unknown / manualRequired / 잔류 잠금 | 쓰기를 중단합니다. scope·receipt·journal·부분 파일·최초 오류를 보존하며 잠금 삭제·반복 apply로 복구를 추정하지 않습니다. |
| PreparationAlreadyStarted | 제한된 intent 중단을 사용할 수 없습니다. 이 판정은 payload 검증이나 rollback 승인이 아닙니다. 상태를 보존하고 수동 판단합니다. |

UAC·ACL 변경, 토큰 차용, 보안 기능 비활성으로 성공 환경을 만들지 않습니다. Low integrity만으로 OS 격리가 입증되지 않습니다. 필요한 경우 지원되는 명령별 호스트 승인을 사용하며 접근 거부와 기능 실패를 구분합니다.

## 자주 묻는 질문

- **종료0이면 Delphi 호환성이 보장되나요?** 아닙니다. 해당 명령의 결과 계약만 나타냅니다.
- **배포본이 모든 프로젝트를 자동 컴파일하나요?** 아닙니다. 읽기 조사·빌드 검토·등록 제안은 실행 허가가 아닙니다. OS 격리가 필요한 외부·미신뢰 실행은 비활성입니다.
- **설치한 Skill은 항상 로드되나요?** 아닙니다. 실제 세션과 작업에서 발견·로딩·적용을 각각 확인해야 합니다.
- **제거가 사용자 변경을 삭제할 수 있나요?** 수명주기는 소유권·현재 해시를 요구하며 충돌·백업·비소유 파일을 보존합니다. 거부 검사를 우회하지 않습니다.
- **복원이 모든 Windows 메타데이터를 복구하나요?** 아닙니다. 내용 복원과 전체 SACL·파일ID 복원은 다르며 일반 강제 종료 rollback은 지원하지 않습니다.
- **특정 모델이 필수이거나 생산성이 보장되나요?** 아닙니다. 모델 비의존 지침이며 기능 증거가 일반 속도·비용·품질 개선을 입증하지 않습니다.

## 문제 보고

도구 이름, 정제한 인자, 실제 종료값·issue code, 비민감 재현 방법, 기대/관찰 결과와 최초 오류를 남깁니다. 인증정보·개인 경로/SID·scope/plan 전체·독점 소스는 제외합니다. 원래 실패·부분 상태 증거는 로컬에 보존합니다. 다음 수명주기 작업 전에 [설치 안내](installation.ko.md)를 확인하세요.

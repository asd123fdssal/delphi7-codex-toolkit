# 정적 검사와 인코딩

세 검사기는 읽기 전용이다. 원본 프로젝트의 좁은 허용 경로와 상대 파일명을 지정한다.

```powershell
pwsh -NoProfile -File ./stacks/delphi7/scripts/check-encoding.ps1 -Root '<허용된 절대 프로젝트 경로>' -Path 'Main.pas' -Encoding CP949 -Json
pwsh -NoProfile -File ./stacks/delphi7/scripts/check-compatibility.ps1 -Root '<허용된 절대 프로젝트 경로>' -Path 'Main.pas' -Encoding CP949 -Json
pwsh -NoProfile -File ./stacks/delphi7/scripts/check-dfm.ps1 -Root '<허용된 절대 프로젝트 경로>' -Path 'Main.dfm' -Encoding CP949 -Json
```

`Encoding`은 `Auto`(기본), `CP949`, `UTF8`, `UTF8BOM`, `ASCII` 중 하나다. UTF8은 BOM 없음, UTF8BOM은 BOM 필수이며 CP949/ASCII는 BOM을 허용하지 않는다. 명시 값은 사용자가 근거를 가진 파일에 적용한다. 엄격한 디코딩과 왕복 바이트 비교를 하며 대체문자 삽입·원본 변환을 하지 않는다. 올바른 명시 CP949는 인코딩 검사에서 0이 될 수 있지만 Auto의 비ASCII 추정은 미확정을 유지한다. UTF-8 해독 성공은 Delphi 7 컴파일 성공이 아니다.

JSON의 `status`, `exitCode`, `issues`와 실제 프로세스 종료 코드를 함께 확인한다. 0은 해당 검사에서 보고할 항목이 없다는 뜻, 1은 발견 사항, 2는 처리 실패, 3은 미확정이다. 여러 상태는 2→1→3→0 순으로 결정한다. 입력 바인딩 실패는 JSON 없이 끝날 수 있다.

호환성 검사는 완전한 Pascal 타입 검사기가 아니다. 조건부 분기·사용자 정의 식별자·미확인 API는 단정하지 않는다. DFM의 복합 속성을 건너뛰어 후속 연결을 분석하더라도 실제 스트리밍·상속 필드·이벤트 서명·폼 로드까지 검증한 것은 아니다. 바이너리 DFM은 변환하지 않는다.

공개 합성 회귀 시험은 [시험 안내](../../tests/README.md)를 따른다. 실제 컴파일, 설치 또는 사용자 프로젝트 수정 권한으로 확대하지 않는다.

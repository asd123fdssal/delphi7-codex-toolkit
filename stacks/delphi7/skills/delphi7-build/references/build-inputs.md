# Inputs and search paths

Verify the target environment's configuration files, version, fingerprints and supplied arguments. Establish precedence, actual file selection and IDE equivalence for the specific configuration; do not infer them from another installation.

## Compare configurations

- Starting from the project entry and actual working directory, follow DPR uses and explicit paths; DPK requires/contains; conditional branches and INC files; DFM/RES directives. Separate required external components/runtime packages from dependencies intentionally excluded by the project.
- Record project CFG, installation `Bin/dcc32.cfg`, working-directory configuration candidates, DOF IDE options and tool-supplied arguments separately. Do not assume DCC32 reads DOF directly or automatically applies IDE-equivalent settings. Establish which configuration was read and the actual argument/application order.
- Compare Unit, Include, Resource and Object search paths; Unit aliases; defines; runtime packages; rebuild mode; checks/optimization; and output locations. Check relative-path bases, macro expansion, spaces and Korean characters in path forwarding, duplicate paths and ordering. Record changed options and their reasons when comparing builds.
- Do not compensate for missing paths by creating folders, removing options or installing packages. Check input completeness and defer a build when required dependencies or configuration equivalence cannot be established.

## Selection evidence

| Observation | What it establishes |
|---|---|
| IDE Library Path/Browsing Path, package checkbox or file on disk | Registration, browsing configuration or existence |
| Project references/settings and same-named PAS/DCU/DCP candidates | Candidate paths, versions, hashes and expected order |
| Actual compiler log or authorized trace | Files and paths selected by this build, with evidence location |
| IDE/program BPL load record | Package path and version loaded by that process |

Do not dump the registry or entire system. An observation at one stage does not establish another stage. Without a direct selection record, determine whether every effective search path—including working-directory and implicit paths—was controlled and only the intended file could be selected, with no competing same-named PAS/DCU or other candidates. Label uniqueness-based reasoning separately from direct observation.

When neither basis exists for an influential dependency, record configuration equivalence as unverified. For example, two same-named DCUs without selection-path evidence require holding the build beforehand or withholding that configuration's success assessment afterward.


## Project-examples

These original Delphi 7 source examples received static review only. They are not build commands, compilation results or permission to run an executable/package. Keep required files in a separately authorized synthetic root. No IDE option, installed component or user's project is changed by reading them.

### Small DPR and Unit

`ExampleApp.dpr` uses an explicit project Unit path; the standard `SysUtils` Unit must resolve from the verified target library configuration. The resource directive is deliberately absent because this console example supplies no RES file.

```pascal
program ExampleApp;

{$APPTYPE CONSOLE}

uses
  SysUtils,
  ExampleValue in 'ExampleValue.pas';

begin
  WriteLn(DoubleSmallValue(21));
end.
```

`ExampleValue.pas`:

```pascal
unit ExampleValue;

interface

function DoubleSmallValue(Value: Integer): Integer;

implementation

function DoubleSmallValue(Value: Integer): Integer;
begin
  Result := Value * 2;
end;

end.
```

This example's input is 21. Reuse with arbitrary integers needs an overflow contract; do not generalize the expected result 42 beyond the stated input. Preserve the actual project's resource directives and initialization order rather than replacing its DPR with this one.

### DPK is a different artifact contract

`ExamplePackage.dpk` reuses the Unit above and targets the existing `rtl` package. It has no registration code or design-time installation step.

```pascal
package ExamplePackage;

requires
  rtl;

contains
  ExampleValue in 'ExampleValue.pas';

end.
```

Resolve the actual `rtl.dcp` and relevant DCUs under the controlled Delphi 7 search paths. An authorized package compile must collect fresh BPL/DCP and any expected DCU outputs separately. Compiling does not install the package in the IDE or execute it. Do not add VCL/third-party packages solely to silence missing dependencies.

### Conditional compilation

Use a known target symbol such as `VER150` when the branch is supported by the exact compiler configuration. This local constant example avoids newer `CompilerVersion` assumptions:

```pascal
{$IFDEF VER150}
const
  TargetCompilerFamily = 'Delphi 7';
{$ELSE}
const
  TargetCompilerFamily = 'Unverified compiler';
{$ENDIF}
```

Place the branch in a declaration region. The string is only a source-level selection marker, not evidence of a compiler version, patch level or successful build. Record active defines and include selection. A static checker that cannot resolve a branch must retain unknown/partial status; it must not report both branches as an actually compiled path.

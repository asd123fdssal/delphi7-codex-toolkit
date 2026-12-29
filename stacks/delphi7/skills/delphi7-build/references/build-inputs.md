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

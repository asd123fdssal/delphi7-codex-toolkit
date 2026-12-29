"""D7-only, read-only plan/execute contract. No compiler import, lookup or process launch."""
import asyncio
from collections import OrderedDict
from hashlib import sha256
import json
from pathlib import Path
import re
from secrets import token_hex
from threading import Event, Lock
from time import monotonic

from .d7_paths import ReadBudget, Rejected, check, child, evidence, local

VERSION = "delphi7.plan.v1"
BLOCKERS = ("fileIsolationUnavailable", "trustedApprovalUnavailable", "dcc32OptionsUnverified",
            "callerDeclaredRootsUnapproved")
SOURCE = {".dpr", ".dpk", ".pas", ".inc", ".dfm", ".res", ".obj", ".dcu", ".bpl", ".dcp", ".cfg", ".dof"}
SEARCH = {"unit": "-U", "include": "-I", "resource": "-R", "object": "-O"}
_cache = OrderedDict()
_lock = Lock()


def _helpers():
    hashes = {}
    for name in ("delphi7.py", "d7_paths.py"):
        with Path(__file__).with_name(name).open("rb") as stream:
            data = stream.read(1048577)
        check(len(data) <= 1048576, "helperTooLarge")
        hashes[name] = sha256(data).hexdigest()
    return hashes


_IMPORT_FILES = _helpers()


def canonical(value):
    return json.dumps(value, allow_nan=False, separators=(",", ":"), sort_keys=True).encode("ascii")


def digest(value):
    return sha256(canonical(value)).hexdigest()


def _list(value, limit=256):
    check(type(value) is list and len(value) <= limit and all(type(x) is str for x in value), "invalidList")
    check(len({x.casefold() for x in value}) == len(value), "duplicateValue")
    return value


def compiler_directives(value):
    """Exact D7 CFG subset; no paths, aliases, response files or arbitrary argv."""
    values = _list(value, 26)
    check(all(re.fullmatch(r"-\$(?:A[1248]|[B-X][+-]|Y[D+-]|Z[124])", v) for v in values),
          "invalidCompilerDirective")
    check(len({v[2] for v in values}) == len(values), "duplicateCompilerDirective")
    return sorted(values)


def compiler_options(value):
    """Exact reviewed tokens only; no defaults, rounding or argument expansion."""
    values = _list(value, 8)
    keys = []
    for token in values:
        if token in ('-CG', '-CC', '-cg'):
            keys.append('applicationType')
            continue
        image = re.fullmatch(r'-K\$([0-9A-Fa-f]{1,8})', token)
        if image:
            address = int(image[1], 16)
            check(0x10000 <= address <= 0xFFFFFFFF and address % 0x10000 == 0,
                  'invalidImageBaseRange')
            keys.append('imageBase')
            continue
        if re.fullmatch(r"-[HW][+-]", token):
            if token[1] == "W":
                check(not any(key.startswith("warning:") for key in keys), "warningOrderRequiresReview")
            keys.append(token[1])
            continue
        warning = re.fullmatch(r"-w[+-](UNSAFE_(?:TYPE|CODE|CAST))", token)
        if warning:
            keys.append("warning:" + warning[1])
            continue
        match = re.fullmatch(r"-\$M([1-9][0-9]{0,9}),([1-9][0-9]{0,9})", token)
        check(match, "invalidCompilerOption")
        minimum, maximum = map(int, match.groups())
        check(1024 <= minimum <= maximum <= 2147483647, "invalidStackRange")
        keys.append("stack")
    check(len(set(keys)) == len(keys), "duplicateCompilerOption")
    return sorted(values)


def unit_aliases(value):
    """Reviewed single-hop unit names, never paths or arbitrary compiler tokens."""
    values = _list(value, 32)
    names = r"[A-Za-z_][A-Za-z0-9_]{0,63}"
    check(all(re.fullmatch(names + "=" + names, v) for v in values), "invalidUnitAlias")
    pairs = [v.casefold().split('=') for v in values]
    sources = [p[0] for p in pairs]
    targets = [p[1] for p in pairs]
    check(len(set(sources)) == len(sources), "duplicateAliasSource")
    check(not set(sources) & set(targets), "aliasChainOrCycle")
    check(not (set(sources) | set(targets)) & {'system', 'sysinit'}, "protectedUnitAlias")
    return sorted(values, key=str.casefold)


def _cfg(directory, name, budget):
    path = child(directory, name)
    try:
        return evidence(path, budget=budget)
    except FileNotFoundError:
        return {"path": str(path), "absent": True}


def snapshot(request, *, after=False, cancel=None):
    """Fingerprint explicit inputs only. Search and compiler behavior are not inferred."""
    required = {
        "schemaVersion", "projectRoot", "compilerRoot", "workRoot", "dcc32", "entry",
        "files", "search", "defines", "expected", "timeoutSeconds"
    }
    check(type(request) is dict and required <= request.keys() <= required | {"compilerDirectives", "compilerOptions", "unitAliases", "buildMode"}
          and request["schemaVersion"] == VERSION, "invalidRequest")
    mode = request.get('buildMode', 'rebuild')
    check(type(mode) is str and mode in ('rebuild', 'make'), 'invalidBuildMode')
    directives = compiler_directives(request.get("compilerDirectives", []))
    options = compiler_options(request.get("compilerOptions", []))
    aliases = unit_aliases(request.get("unitAliases", []))
    budget = ReadBudget(cancel)
    budget.poll()
    check(_helpers() == _IMPORT_FILES, "helperChanged")
    project, tools, work = [local(request[k]) for k in ("projectRoot", "compilerRoot", "workRoot")]
    roots = [project, tools, work]
    ids = [evidence(p, True, budget=budget) for p in roots]
    check(len({r["volumeFileId"] for r in ids}) == 3 and
          not any(a.is_relative_to(b) for a in roots for b in roots if a is not b), "overlappingRoots")
    if not after:
        check(not any(work.iterdir()), "workNotEmpty")
    compiler = child(tools, request["dcc32"])
    check(compiler.name.lower() == "dcc32.exe", "exactDcc32Required")
    binary = evidence(compiler, budget=budget)
    check(binary["length"], "emptyCompiler")
    entry = child(project, request["entry"])
    check(entry.suffix.lower() in {".dpr", ".dpk"}, "invalidProject")
    check(entry.suffix.lower() == ".dpr" or not any(t.startswith("-$M") for t in options),
          "stackOptionsRequireProgram")
    check(entry.suffix.lower() == ".dpr" or not any(
        t in ('-CG', '-CC', '-cg') or t.startswith('-K$') for t in options),
        "applicationImageOptionsRequireProgram")
    files = sorted(_list(request["files"], 4096))
    check(request["entry"] in files, "entryNotDeclared")
    inputs = []
    for relative in files:
        p = child(project, relative)
        check(p.suffix.lower() in SOURCE, "invalidFileType")
        check(mode != 'make' or p.suffix.lower() not in {'.dcu', '.dcp', '.bpl'},
              'makeCompiledInputUnsupported')
        inputs.append(evidence(p, budget=budget))
    configs = [_cfg(compiler.parent, "dcc32.cfg", budget), _cfg(entry.parent, entry.stem + ".cfg", budget),
               _cfg(entry.parent, entry.stem + ".dof", budget), _cfg(entry.parent, "dcc32.cfg", budget)]
    expected = _list(request["expected"])
    check(expected and all(child(work, f).parent == work and Path(f).suffix.lower()
                           in {".exe", ".dll", ".dcu", ".bpl", ".dcp", ".map"} for f in expected),
          "invalidOutput")
    check(any(Path(f).suffix.lower() in ({".bpl", ".dcp"} if entry.suffix.lower() == ".dpk"
                                        else {".exe", ".dll"}) for f in expected), "primaryOutputMissing")
    timeout = request["timeoutSeconds"]
    check(type(timeout) is int and 1 <= timeout <= 300, "invalidTimeout")
    defines = _list(request["defines"])
    check(all(re.fullmatch(r"[A-Za-z_][A-Za-z_0-9]{0,63}", d) for d in defines), "invalidDefinition")
    search = request["search"]
    check(type(search) is dict and search.keys() == SEARCH.keys(), "explicitSearchRequired")
    # Proposed arguments reference the future byte-preserving staging layout only.
    stage = work / "stage"
    out = work / "out"
    args = [str(compiler), '-M' if mode == 'make' else '-B',
            *[prefix + str(out) for prefix in ("-E", "-N", "-LE", "-LN")]]
    args.extend(directives)
    args.extend(options)
    if aliases:
        args.append("-A" + ";".join(aliases))
    if defines:
        args.append("-D" + ";".join(defines))
    ordered = {}
    for key, flag in SEARCH.items():
        folders = _list(search[key])
        ordered[key] = [evidence(child(project, f), True, budget=budget) for f in folders]
        if folders:
            args.append(flag + ";".join(str(stage / f) for f in folders))
    args.append(str(stage / request["entry"]))
    budget.poll()
    check(_helpers() == _IMPORT_FILES, "helperChanged")
    plan = {
        "schemaVersion": VERSION, "policy": "phase06-blocked-v1", "roots": ids,
        "compiler": binary, "entry": request["entry"], "inputs": inputs, "configCandidates": configs,
        "search": ordered, "defines": defines, "proposedArgv": args, "environmentAllowlist": [],
        "timeoutSeconds": timeout, "expected": expected, "cwd": str(stage), "out": str(out),
        "helperHashes": _IMPORT_FILES.copy(),
        "limitations": [*BLOCKERS, "compilerIdentityUnverified", "dependencySelectionUnknown",
                        "implicitConfigUnknown", "explicitInputsOnly", "runtimeDependenciesUnknown"]
    }
    if directives:
        plan["compilerDirectives"] = directives
    if options:
        plan["compilerOptions"] = options
    if aliases:
        plan["unitAliases"] = aliases
    if 'buildMode' in request:
        plan['buildMode'] = mode
    return plan


def revalidate(request, plan_hash, cancel=None):
    current = snapshot(request, cancel=cancel)
    check(digest(current) == plan_hash, "planChanged")
    return current


def result(state, reason=None):
    return {
        "schemaVersion": VERSION, "state": state, "reason": reason, "executionKind": "none",
        "executionId": None, "compileSucceeded": False, "started": False, "planHash": None,
        "exitCode": None, "termination": "notStarted", "diagnostics": [], "logRefs": {},
        "inputsBefore": None, "inputsAfter": None, "newArtifacts": [], "unexpectedArtifacts": [],
        "boundaryEvidence": {"fileIsolation": False}, "limitations": list(BLOCKERS)
    }


def _plan(request, cancel):
    check(type(request) is dict, "invalidRequest")
    encoded = canonical(request)
    check(len(encoded) <= 524288, "requestTooLarge")
    plan = snapshot(json.loads(encoded), cancel=cancel)
    key, fingerprint = token_hex(16), digest(plan)
    with _lock:
        if len(_cache) >= 16:
            _cache.popitem(last=False)
        _cache[key] = (monotonic() + 300, encoded, fingerprint)
    return dict(result("plannedBlocked"), plan=plan, planId=key, planHash=fingerprint)


def _check_execution(plan_id, plan_hash, approval_ref, cancel):
    check(type(plan_id) is str and type(plan_hash) is str, "invalidPlan")
    with _lock:
        saved = _cache.pop(plan_id, None)
    check(saved and saved[0] > monotonic(), "expiredOrUnknownPlan")
    check(plan_hash == saved[2], "planMismatch")
    check(type(approval_ref) is str and re.fullmatch(r"[A-Za-z0-9_-]{8,96}", approval_ref),
          "invalidApprovalReference")
    revalidate(json.loads(saved[1]), plan_hash, cancel)
    # No provider exists. A reference, request flag, or local record cannot grant authority.
    return dict(result("blocked", "trustedApprovalUnavailable"), planId=plan_id, planHash=plan_hash)


async def _safe(fn, *args):
    cancel = Event()
    try:
        return await asyncio.to_thread(fn, *args, cancel)
    except asyncio.CancelledError:
        cancel.set()
        raise
    except Rejected as exc:
        return result("rejected", str(exc))
    except Exception:
        return result("failed", "inspectionFailed")


async def plan_delphi7_build(request: dict) -> dict:
    """Return a blocked D7 plan for explicit local inputs. No compiler execution."""
    return await _safe(_plan, request)


async def execute_delphi7_build(plan_id: str, plan_hash: str, approval_ref: str) -> dict:
    """Consume and recheck one plan. Always blocked until trusted execution prerequisites exist."""
    return await _safe(_check_execution, plan_id, plan_hash, approval_ref)

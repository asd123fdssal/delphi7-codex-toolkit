"""Unregistered D7 file-build candidate. No change to the blocked v1 MCP tools.

Only the simulation entry below is enabled. The private process adapter is tested
with subprocess mocked; connecting it to MCP requires a separate reviewed host
execution contract. Path checks are evidence, not OS isolation.
"""
from hashlib import sha256
from pathlib import Path

from . import delphi7 as plans
from .d7_paths import ReadBudget, check, child, evidence, local
from .d7_transport import run_bounded

LOG_LIMIT = 4 << 20


def execute_file_build(request, plan_hash):
    """Reserved host entry: request flags/records cannot enable real execution."""
    return plans.result("blocked", "fileBuildHostContractUnavailable")


def _invoke_dcc32(plan, cancel=None):
    """Private future MCP adapter, with exact image/cwd/environment checks.

    The bounded transport joins the existing Windows job before child code runs.
    It is still unregistered and does not grant file-access isolation/approval.
    """
    argv = tuple(plan["proposedArgv"])
    check(argv and Path(argv[0]).name.lower() == "dcc32.exe" and
          argv[0] == plan["compiler"]["path"], "invalidCompiler")
    check(evidence(local(argv[0])) == plan["compiler"], "compilerChanged")
    evidence(local(plan["cwd"]), True)
    env = plan.get("environment")
    check(type(env) is dict and set(env) == {"SystemRoot", "TEMP", "TMP"} and
          env["TEMP"] == plan["cwd"] and env["TMP"] == plan["cwd"], "explicitEnvironmentRequired")
    receipt = run_bounded(argv, plan["cwd"], env, plan["timeoutSeconds"], cap=LOG_LIMIT, cancel=cancel)
    if receipt["termination"] == "exited" and receipt.get("activeProcesses") == 0:
        receipt["termination"] = "directProcessExited"
    return receipt


def _copy_inputs(request, plan, stage):
    expected = {i["path"]: i for i in plan["inputs"]}
    copied = []
    for relative in request["files"]:
        source = child(local(request["projectRoot"]), relative)
        original = expected[str(source)]
        check(evidence(source) == original, "inputChangedBeforeCopy")
        with source.open("rb") as stream:
            data = stream.read(ReadBudget.per_file + 1)
        check(len(data) == original["length"] and
              sha256(data).hexdigest() == original["sha256"], "inputChangedDuringCopy")
        target = child(stage, relative)
        target.parent.mkdir(parents=True, exist_ok=True)
        evidence(target.parent, True)
        with target.open("xb") as stream:
            stream.write(data)
        item = evidence(target)
        check(item["sha256"] == original["sha256"] and
              item["length"] == original["length"], "stagingMismatch")
        copied.append(item)
    return copied


def _artifacts(out, expected):
    found = []
    budget = ReadBudget()
    # Flat output profile: directories, links and unplanned files are not accepted.
    entries = []
    for path in out.iterdir():
        check(len(entries) < 256, "tooManyArtifacts")
        entries.append(path)
    for path in sorted(entries):
        item = evidence(path, budget=budget)
        item["name"] = path.name
        found.append(item)
    names = {i["name"] for i in found}
    return found, sorted(set(expected) - names), sorted(names - set(expected))


def _logs(receipt, directory, result):
    refs, missing = result["logRefs"], result["missingLogs"]
    result["logErrors"] = []
    for name in ("stdout", "stderr"):
        raw = receipt.get(name)
        if raw is None:
            missing.append(name)
            refs[name] = {"state": "unavailable", "path": None}
            continue
        try:
            check(type(raw) is bytes, "nonBinaryLog")
            check(len(raw) <= LOG_LIMIT, "logLimitExceeded")
            p = directory / (name + ".bin")
            with p.open("xb") as stream:
                stream.write(raw)
            refs[name] = dict(evidence(p), state="empty" if not raw else "captured")
        except Exception as exc:
            error = {"channel": name, "type": type(exc).__name__, "message": str(exc)}
            refs[name] = {"state": "collectionFailed", "error": error}
            result["logErrors"].append(error)


def _owned_extras(work, staged):
    """Bounded inventory of owned directories only; never follow unknown nodes."""
    stage = work / "stage"
    allowed = {work: {"stage", "out", "logs"}, stage: set(),
               work / "logs": {"stdout.bin", "stderr.bin"}}
    for item in staged:
        node = Path(item["path"])
        while node != stage:
            allowed.setdefault(node.parent, set()).add(node.name)
            node = node.parent
    extras, count = [], 0
    for directory, names in allowed.items():
        evidence(directory, True)
        for item in directory.iterdir():
            count += 1
            check(count <= 8192, "ownedInventoryLimit")
            if item.name not in names:
                extras.append(str(item.relative_to(work)))
    return sorted(extras)


def simulate_file_build(request, plan_hash, simulator):
    """Exercise real staging/collection with an in-process test double only.

    This callable injection is a unit-test seam, never an authorization provider.
    No real compiler or other subprocess may be passed as simulator.
    """
    return _file_build(request, plan_hash, simulator)


def _file_build(request, plan_hash, invoke, *, execution_kind="simulation"):
    """Internal orchestration only. This argument is not an authorization token."""
    check(execution_kind in ("simulation", "compiler"), "invalidExecutionKind")
    result = plans.result("failed")
    result.update(executionKind=execution_kind, candidateChecksPassed=False,
                  originalProtected=None, stagedProtected=None, workspaceProtected=None, firstError=None,
                  missingArtifacts=[], missingLogs=[], simulatedInvocation=False)
    plan = None
    staged = []
    try:
        plan = plans.revalidate(request, plan_hash)
        result.update(planHash=plan_hash, inputsBefore=plan["inputs"])
        # Freeze the caller's JSON containers before any callback or write.
        import json
        request = json.loads(plans.canonical(request))
        if request["entry"].lower().endswith(".dpk"):
            suffixes = {Path(f).suffix.lower() for f in plan["expected"]}
            check({".bpl", ".dcp"} <= suffixes, "packageOutputsIncomplete")
        declared = {i["path"] for i in plan["inputs"]}
        for cfg in plan["configCandidates"][1:]:
            check(cfg.get("absent") or cfg["path"] in declared, "projectConfigNotDeclared")
        stage, out = Path(plan["cwd"]), Path(plan["out"])
        work = local(request["workRoot"])
        logs = work / "logs"
        for directory in (stage, out, logs):
            directory.mkdir(exist_ok=False)
            evidence(directory, True)
        staged = _copy_inputs(request, plan, stage)
        # Recheck compiler, configs, input bytes and identities immediately before handoff.
        check(plans.digest(plans.snapshot(request, after=True)) == plan_hash, "protectedChangedBeforeInvoke")
        result["simulatedInvocation"] = execution_kind == "simulation"
        # Callback gets a detached plan so it cannot corrupt the verification baseline.
        receipt = invoke(json.loads(plans.canonical(plan)))
        check(type(receipt) is dict, "invalidReceipt")
        result.update(exitCode=receipt.get("exitCode"), termination=receipt.get("termination"),
                      firstError=receipt.get("firstError"))
        if execution_kind == "compiler":
            result["started"] = receipt.get("started") is True
            result["processEvidence"] = {k: v for k, v in receipt.items() if k not in ('stdout', 'stderr')}
        _logs(receipt, logs, result)
        artifacts, missing, unexpected = _artifacts(out, plan["expected"])
        result.update(newArtifacts=artifacts, missingArtifacts=missing, unexpectedArtifacts=unexpected)
        code = result["exitCode"]
        check(type(code) is int, "exitCodeUnavailable")
        check(not result["logErrors"], "logCollectionFailed")
        check(not result["missingLogs"], "outputCaptureUnavailable")
        check(result["firstError"] is None and result["termination"] == "directProcessExited", "processIncomplete")
        if execution_kind == "compiler":
            check(result["started"] and receipt.get("activeProcesses") == 0, "jobTerminationUnconfirmed")
        check(code == 0, "compilerFailure")
        check(not missing and not unexpected and all(i["length"] for i in artifacts), "artifactMismatch")
        result.update(state="simulatedPassed" if execution_kind == "simulation" else "functionalChecksPassed",
                      candidateChecksPassed=True)
    except Exception as exc:
        result.update(state="failed", reason=str(exc), candidateChecksPassed=False)
        if result["firstError"] is None:
            result["firstError"] = {"type": type(exc).__name__, "message": str(exc)}
    finally:
        if plan is not None:
            try:
                after = plans.snapshot(request, after=True)
                result["inputsAfter"] = after["inputs"]
                result["originalProtected"] = plans.digest(after) == plan_hash
            except Exception as exc:
                result["originalProtected"] = False
                result.setdefault("protectionErrors", []).append(str(exc))
            try:
                result["stagedProtected"] = len(staged) == len(plan["inputs"]) and all(
                    evidence(Path(i["path"])) == i for i in staged)
                extras = _owned_extras(local(request["workRoot"]), staged)
                result["unexpectedWorkEntries"] = extras
                result["workspaceProtected"] = not extras
                if any(Path(p).parts[0] == "stage" for p in extras):
                    result["stagedProtected"] = False
            except Exception as exc:
                result["stagedProtected"] = False
                result["workspaceProtected"] = False
                result.setdefault("protectionErrors", []).append(str(exc))
            if not result["originalProtected"] or not result["stagedProtected"] or not result["workspaceProtected"]:
                result.update(state="failed", candidateChecksPassed=False)
                result.setdefault("protectionErrors", []).append("byteOrIdentityProtectionFailed")
        # Neither simulations nor this bounded fixture prove full configuration equivalence.
        result.update(compileSucceeded=False, configurationEquivalent=False,
                      boundaryEvidence={"fileIsolation": False})
        if execution_kind == "simulation":
            result["started"] = False
    return result

"""Host-pinned DPR/DPK manifest adapter. Does not provide OS isolation.

No tool-supplied paths/options/approval. Default execution authorization is empty.
Only a separately approved host may bind exact plan hashes for reviewed inputs.
"""
import asyncio
from hashlib import sha256
import json
from pathlib import Path
import re
from threading import Event, Lock

from . import delphi7 as plans
from .d7_file_candidate import _file_build, _invoke_dcc32
from .d7_paths import ReadBudget, check, evidence, local

SCHEMA = 'd7.reviewed-projects.v1'
_SELF = sha256(Path(__file__).read_bytes()).hexdigest()


def _load(path, fingerprint, project_id):
    check(type(project_id) is str and re.fullmatch(r'[A-Za-z0-9_-]{1,48}', project_id), 'invalidProjectId')
    check(sha256(Path(__file__).read_bytes()).hexdigest() == _SELF, 'projectHostCodeChanged')
    file = local(str(path))
    ev = evidence(file)
    check(ev['length'] <= 524288 and ev['sha256'] == fingerprint, 'hostManifestChanged')
    raw = file.read_bytes()
    check(sha256(raw).hexdigest() == fingerprint, 'hostManifestChanged')
    data = json.loads(raw)
    check(type(data) is dict and data.keys() == {'schemaVersion', 'projects'} and
          data['schemaVersion'] == SCHEMA and type(data['projects']) is dict and
          1 <= len(data['projects']) <= 16 and project_id in data['projects'], 'invalidHostManifest')
    item = data['projects'][project_id]
    check(type(item) is dict and item.keys() == {'request', 'rtlRoot', 'systemRoot', 'pins'}, 'invalidProjectProfile')
    pins = item['pins']
    check(type(pins) is list and 1 <= len(pins) <= 8192, 'invalidProjectPins')
    budget, indexed = ReadBudget(), {}
    for pin in pins:
        check(type(pin) is dict and pin.keys() == {'path', 'length', 'sha256'} and
              type(pin['length']) is int and pin['length'] >= 0 and type(pin['sha256']) is str and
              re.fullmatch(r'[0-9a-f]{64}', pin['sha256']), 'invalidProjectPin')
        target = local(pin['path'])
        key = str(target).casefold()
        check(key not in indexed, 'duplicateProjectPin')
        actual = evidence(target, budget=budget)
        check(actual['length'] == pin['length'] and actual['sha256'] == pin['sha256'], 'projectPinChanged')
        indexed[key] = pin
    return item, indexed


def _prepare(path, fingerprint, project_id):
    item, pins = _load(path, fingerprint, project_id)
    request = item['request']
    plan = plans.snapshot(request)
    entry = Path(request['entry'])
    # Explicit limitation of this first adapter: root entry and no opaque local CFG.
    check(entry.parent == Path('.'), 'nestedEntryNeedsReview')
    check(all(c.get('absent') for c in plan['configCandidates'][1:]) and
          all(Path(f).suffix.lower() not in {'.cfg', '.dof'} for f in request['files']), 'projectConfigNeedsReview')
    stage, out = plan['cwd'], plan['out']
    rtl = local(item['rtlRoot'])
    check(rtl == local(request['compilerRoot']).parent / 'Lib', 'externalRtlNeedsReview')
    rtl_identity = evidence(rtl, True)
    system = local(item['systemRoot'])
    system_identity = evidence(system, True)
    for protected in (rtl, system):
        for root in (local(request['projectRoot']), local(request['workRoot'])):
            check(not root.is_relative_to(protected) and not protected.is_relative_to(root),
                  'protectedDependencyRootOverlap')
    for folders in request['search'].values():
        for folder in folders:
            check(any(Path(f).is_relative_to(Path(folder)) for f in request['files']),
                  'unpopulatedSearchDirectory')
    required = [x['path'] for x in plan['inputs']] + [plan['compiler']['path']]
    required += [c['path'] for c in plan['configCandidates'] if not c.get('absent')]
    required += [str(Path(request['compilerRoot']) / 'DCC70.DLL')]
    required += [str(rtl / n) for n in ('System.dcu', 'SysInit.dcu', 'rtl.dcp')]
    check(all(name.casefold() in pins for name in required), 'requiredPinMissing')
    argv = [plan['compiler']['path'], '-M' if plan.get('buildMode') == 'make' else '-B',
            '-E' + out, '-N' + out]
    if entry.suffix.lower() == '.dpk':
        check({entry.stem + ext for ext in ('.bpl', '.dcp', '.dcu')} <= set(request['expected']), 'packageOutputsIncomplete')
        argv += ['-LE' + out, '-LN' + out]
    argv.extend(plan.get('compilerDirectives', []))
    argv.extend(plan.get('compilerOptions', []))
    if plan.get('unitAliases'):
        argv.append('-A' + ';'.join(plan['unitAliases']))
    if request['defines']:
        argv += ['-D' + ';'.join(request['defines'])]
    for kind, flag in plans.SEARCH.items():
        folders = [str(Path(stage) / value) for value in request['search'][kind]]
        if kind == 'unit':
            folders = [stage, *folders, str(rtl)]
        if folders:
            argv.append(flag + ';'.join(folders))
    argv.append(str(Path(stage) / request['entry']))
    env = dict(SystemRoot=str(system), TEMP=stage, TMP=stage)
    binding = dict(snapshot=plan, argv=argv, environment=env, profileHash=fingerprint,
                   projectId=project_id, rtl=rtl_identity, systemRoot=system_identity, hostCodeHash=_SELF)
    return request, plan, argv, env, plans.digest(binding)


def register_project_tools(mcp, profile_path, profile_sha256, *, approved_plan_hashes=()):
    """Host configuration is not a user approval provider or a sandbox.

    The caller of this Python registration must obtain separate installation and
    exact reviewed-project execution approval. MCP callers cannot supply grants.
    """
    check(type(approved_plan_hashes) in (tuple, frozenset) and
          all(type(h) is str and re.fullmatch(r'[0-9a-f]{64}', h) for h in approved_plan_hashes), 'invalidHostGrants')
    grants, consumed, lock = frozenset(approved_plan_hashes), set(), Lock()

    async def inspect_delphi7_project(project_id: str) -> dict:
        try:
            request, plan, argv, env, digest = _prepare(profile_path, profile_sha256, project_id)
            return dict(state='prepared', projectId=project_id, planHash=digest, request=request,
                        plan=plan, argv=argv, environment=env, executionEnabled=digest in grants,
                        fileIsolation=False, dependencyClosureVerified=False, configurationEquivalent=False,
                        limitations=['reviewedExplicitInputsOnly', 'projectCfgUnsupported',
                                     'nestedEntryUnsupported', 'implicitCompilerConfigRetained',
                                     'dependencySelectionUnverified', 'noUntrustedProjectAuthorization'])
        except Exception as exc:
            return dict(state='blocked', reason=str(exc), started=False, compileSucceeded=False)

    def run(project_id, plan_hash, cancel):
        result = None
        try:
            with lock:
                check(type(plan_hash) is str and plan_hash in grants, 'hostPlanNotApproved')
                check(type(project_id) is str and project_id not in consumed, 'projectAlreadyConsumed')
                request, plan, argv, env, current = _prepare(profile_path, profile_sha256, project_id)
                check(current == plan_hash, 'planChanged')
                consumed.add(project_id)
                def invoke(snapshot):
                    _load(profile_path, profile_sha256, project_id)
                    check(not cancel.is_set(), 'cancelledBeforeStart')
                    snapshot['proposedArgv'], snapshot['environment'] = argv, env
                    return _invoke_dcc32(snapshot, cancel)
                result = _file_build(request, plans.digest(plan), invoke, execution_kind='compiler')
                result.update(projectId=project_id, hostPlanHash=current, profileSha256=profile_sha256)
                try:
                    _load(profile_path, profile_sha256, project_id)
                except Exception as exc:
                    result.update(state='failed', candidateChecksPassed=False, pinnedDependencyError=str(exc))
                with (Path(request['workRoot']) / 'result.json').open('x', encoding='utf-8', newline='\n') as stream:
                    json.dump(result, stream, indent=2)
                return result
        except Exception as exc:
            if result is not None:
                result.update(state='failed', candidateChecksPassed=False,
                              evidenceWriteError=dict(type=type(exc).__name__, message=str(exc)))
                return result
            return dict(state='blocked', reason=str(exc), started=False, compileSucceeded=False)

    async def compile_delphi7_project_files(project_id: str, plan_hash: str) -> dict:
        cancel = Event()
        try:
            return await asyncio.to_thread(run, project_id, plan_hash, cancel)
        except asyncio.CancelledError:
            cancel.set()
            raise

    mcp.tool()(inspect_delphi7_project)
    mcp.tool()(compile_delphi7_project_files)

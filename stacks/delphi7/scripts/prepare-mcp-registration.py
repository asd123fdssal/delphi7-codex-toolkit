"""Windows registration proposal only; never install, import a host or grant execution."""
import argparse
import hashlib
import importlib
import json
import os
from pathlib import Path
import re
import sys
import types

MODULES = ('delphi7.py', 'd7_paths.py', 'd7_project_bridge.py',
           'd7_file_candidate.py', 'd7_transport.py', 'd7_job.py')


def unique_object(pairs):
    value = dict(pairs)
    if len(value) != len(pairs):
        raise ValueError('duplicateKey')
    return value


def prepare(profile_path, profile_sha256, runtime_pins, output_path):
    # Only the shipped sibling helper is imported, never input/host directories.
    backend = Path(__file__).absolute().parents[1] / 'backend'
    package = types.ModuleType('d7_registration_cli')
    package.__path__ = [str(backend)]
    sys.modules[package.__name__] = package
    paths = importlib.import_module(package.__name__ + '.d7_paths')
    check = paths.check

    class TextBudget(paths.ReadBudget):
        per_file = 524288
        def hash(self, stream, size):
            check(size <= self.per_file and size <= self.remaining, 'fileTooLarge')
            self.remaining -= size
            self.raw = stream.read(size + 1)
            check(len(self.raw) == size, 'fileChanged')
            return hashlib.sha256(self.raw).hexdigest()

    captured = []
    def read_json(filename):
        budget = TextBudget()
        item = paths.evidence(paths.local(filename), budget=budget)
        captured.append(item)
        return item, json.loads(budget.raw.decode('utf-8'), object_pairs_hook=unique_object)

    check(type(profile_sha256) is str and re.fullmatch('[0-9a-f]{64}', profile_sha256), 'invalidProfileHash')
    profile, data = read_json(profile_path)
    check(profile['sha256'] == profile_sha256, 'profileHashMismatch')
    check(type(data) is dict and data.keys() == {'schemaVersion', 'projects'} and
          data['schemaVersion'] == 'd7.reviewed-projects.v1' and type(data['projects']) is dict and
          1 <= len(data['projects']) <= 16 and all(
              re.fullmatch('[A-Za-z0-9_-]{1,48}', key) and type(value) is dict
              for key, value in data['projects'].items()), 'invalidProfileEnvelope')
    pin_document, pins = read_json(runtime_pins)
    check(type(pins) is dict and set(pins) == set(MODULES), 'runtimePinSet')
    modules = []
    for name in MODULES:
        pin = pins[name]
        check(type(pin) is dict and pin.keys() == {'byteLength', 'sha256'} and
              type(pin['byteLength']) is int and 0 <= pin['byteLength'] <= 1048576 and
              type(pin['sha256']) is str and re.fullmatch('[0-9a-f]{64}', pin['sha256']), 'invalidRuntimePin')
        budget = paths.ReadBudget()
        budget.per_file = 1048576
        item = paths.evidence(backend / name, budget=budget)
        check(item['length'] == pin['byteLength'] and item['sha256'] == pin['sha256'], 'runtimeHashMismatch')
        captured.append(item)
        modules.append(dict(source=item, targetName=name))
    output = paths.local(output_path)
    check(output.suffix.lower() == '.json', 'jsonOutputRequired')
    parent = paths.evidence(output.parent, True)
    check(not output.exists(), 'outputExists')
    snippet = ('from .d7_project_bridge import register_project_tools\n'
               f'register_project_tools(mcp, {profile_path!r}, {profile_sha256!r}, approved_plan_hashes=())\n')
    proposal = dict(schemaVersion=1, state='registrationProposal', profile=profile,
                    runtimePinDocument=pin_document, modules=modules,
                    projectIds=sorted(data['projects']), registrationSnippet=snippet,
                    approvedPlanHashes=[], executionEnabled=False, installationPerformed=False,
                    profileValidation='envelopeOnly', projectInputsValidated=False,
                    loadedHostVerified=False, fileIsolation=False,
                    limitations=['Host must supply its existing MCP object and relative package layout',
                                 'No profile pin or project input is read or approved by this proposal',
                                 'Review host mapping, backup/restore and reconnect separately',
                                 'Read-only live inspection must validate inputs before any later grant',
                                 'Local paths and identities are private; do not publish this proposal'])
    raw = (json.dumps(proposal, indent=2, ensure_ascii=True) + '\n').encode('utf-8')
    def unchanged():
        for item in captured:
            check(paths.evidence(Path(item['path'])) == item, 'inputChanged')
        check(paths.evidence(output.parent, True) == parent, 'outputParentChanged')
    unchanged()
    with output.open('xb') as stream:
        stream.write(raw)
        stream.flush()
        os.fsync(stream.fileno())
    observed = paths.evidence(output)
    check(observed['length'] == len(raw) and observed['sha256'] == hashlib.sha256(raw).hexdigest(), 'outputChanged')
    unchanged()
    return dict(state='written', output=observed, moduleCount=6, executionEnabled=False,
                installationPerformed=False, projectInputsValidated=False)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--profile', required=True)
    parser.add_argument('--profile-sha256', required=True)
    parser.add_argument('--runtime-pins', default=str(Path(__file__).absolute().parents[1] / 'config/mcp-runtime.json'))
    parser.add_argument('--output', required=True)
    args = parser.parse_args()
    try:
        result = prepare(args.profile, args.profile_sha256, args.runtime_pins, args.output)
        code = 0
    except (ValueError, OSError, UnicodeError, RecursionError) as exc:
        # Keep arbitrary profile contents and OS path details out of errors.
        reason = str(exc) if type(exc).__name__ == 'Rejected' else 'proposalUnavailable'
        result = dict(state='blocked', reason=reason, executionEnabled=False,
                      installationPerformed=False, residualOutput='preserveIfPresent')
        code = 2
    print(json.dumps(result, ensure_ascii=True))
    return code


if __name__ == '__main__':
    sys.dont_write_bytecode = True
    raise SystemExit(main())

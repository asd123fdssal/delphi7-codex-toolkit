"""Read-only Windows CLI: --request-json or --inspect-json <absolute path>.

The UTF-8 JSON object must supply the nine prepare_review_manifest arguments.
Use codecs={} for ASCII-only sources. Explicit null search/defines retain CFG
proposals. Output contains local paths and fingerprints. No execution mode.
Inspection accepts project_root/entry/codecs plus optional external_inventory;
this is a list of exact registered file pins, not an external search path.
Explicit codecs are
reading assumptions, not encoding confirmation or an executable manifest.
"""
import importlib
import json
from pathlib import Path
import sys
import types


FIELDS = {'project_root', 'entry', 'compiler_root', 'dcc32', 'work_root',
          'timeout_seconds', 'codecs', 'search', 'defines'}
INSPECT_FIELDS = {'project_root', 'entry', 'codecs'}


def unique_object(pairs):
    obj = dict(pairs)
    if len(obj) != len(pairs):
        raise ValueError('duplicateKey')
    return obj


def review(filename, *, inspect_only=False):
    # Bind only this toolkit's backend. Never add the input tree to sys.path.
    pkg = types.ModuleType('d7_review_cli')
    pkg.__path__ = [str(Path(__file__).absolute().parents[1] / 'backend')]
    sys.modules[pkg.__name__] = pkg
    paths = importlib.import_module(pkg.__name__ + '.d7_paths')
    inputs = importlib.import_module(pkg.__name__ + '.d7_project_inputs')
    try:
        # Read the request from the same verified handle under the 1 MiB text cap.
        budget = inputs._TextBudget()
        paths.evidence(paths.local(filename), budget=budget)
        try:
            request = json.loads(budget.raw.decode('utf-8'), object_pairs_hook=unique_object)
        except (ValueError, RecursionError):
            return blocked('invalidRequestJson')
        fields = INSPECT_FIELDS if inspect_only else FIELDS
        valid_fields = (fields, fields | {'external_inventory'}) if inspect_only else (fields,)
        paths.check(type(request) is dict and set(request) in valid_fields, 'invalidRequest')
        paths.check(type(request['codecs']) is dict, 'invalidCodecMap')
        if inspect_only:
            inspection = importlib.import_module(pkg.__name__ + '.d7_project_inspection')
            result = inspection.inspect_project(**request)
            paths.check(result['state'] == 'inspectionPartial' and result['approvalGranted'] is False
                        and result['executionEnabled'] is False and result['writeEnabled'] is False,
                        'unexpectedInspectionState')
            return result, 0
        result = inputs.prepare_review_manifest(**request)
        paths.check(result['state'] == 'pendingReview' and result['approvalGranted'] is False
                    and result['executionEnabled'] is False, 'unexpectedReviewState')
        return result, 0
    except inputs.ConfigRejected as exc:
        result, status = blocked(str(exc))
        result['diagnostic'] = dict(file=exc.file, line=exc.line,
                                  stage='projectConfiguration',
                                  action='Review this setting manually; do not remove it or treat it as a compiler error.')
        return result, status
    except paths.Rejected as exc:
        return blocked(str(exc))


def blocked(reason, code=2):
    return dict(state='blocked', reason=reason, approvalGranted=False, executionEnabled=False), code


def main(args):
    if len(args) != 2 or args[0] not in ('--request-json', '--inspect-json'):
        return blocked('invalidArguments')
    try:
        return review(args[1], inspect_only=args[0] == '--inspect-json')
    except OSError:
        return blocked('inputInspectionFailed')
    except Exception:
        # Keep OS diagnostics, input contents and tracebacks out of the CLI protocol.
        return blocked('reviewUnavailable', 1)


if __name__ == '__main__':
    sys.dont_write_bytecode = True
    response, status = main(sys.argv[1:])
    print(json.dumps(response, ensure_ascii=True, allow_nan=False))
    sys.exit(status)

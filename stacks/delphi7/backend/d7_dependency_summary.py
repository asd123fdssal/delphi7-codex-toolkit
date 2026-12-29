"""Pure bounded summaries of inspection metadata; never dependency resolution.

Only relative metadata paths are retained. No source, filesystem, host catalog,
or compiler is accessed. Host-name hints come solely from the nine local KB
records S01-S09 in stacks/delphi7/references/SOURCES.md; matching a name does not
prove any installed unit, selected file, package, or search order.
"""
import re


_MAX_REFERENCES = 4096
_MAX_GROUPS = 512
_MAX_PATH_LENGTH = 260
_MAX_CANDIDATES = 64
_MAX_PATH_ITEMS = 16384
_IDENTIFIER = re.compile(r'[A-Za-z_][A-Za-z0-9_]{0,63}')
_KINDS = frozenset(('unit', 'package', 'include', 'resource', 'object'))
_STATUSES = (
    'localCandidate', 'unresolvedInInspectedFolders', 'ambiguousCandidates',
    'externalNotInspected', 'pathRejected', 'unsupportedFileType',
)
_CLASSIFICATIONS = ('projectUnit', 'projectFile', 'verifiedRTL', 'verifiedVCL',
                   'declaredExternal', 'thirdParty', 'unresolved', 'ambiguous',
                   'conflicting', 'notClassified')
_HOST_NAMES = {
    'system': ('rtl', 'S01'), 'classes': ('rtl', 'S02'),
    'sysutils': ('rtl', 'S03'), 'forms': ('vcl', 'S04'),
    'controls': ('vcl', 'S05'), 'syncobjs': ('rtl', 'S06'),
    'windows': ('rtl', 'S07'), 'contnrs': ('rtl', 'S08'), 'db': ('vcl', 'S09'),
}


def _require(condition):
    if not condition:
        raise ValueError('invalidDependencySummaryInput')


def _limit(condition):
    if not condition:
        raise ValueError('dependencySummaryLimitExceeded')


def _path(value):
    _require(type(value) is str and 0 < len(value) <= _MAX_PATH_LENGTH)
    _require(not any(ord(c) < 32 or ord(c) == 127 for c in value))
    _require(not any(c in value for c in ':<>|"*?$%'))
    _require(all(part not in ('', '.', '..')
                 for part in value.replace('\\', '/').split('/')))
    return value


def _path_key(value):
    return value.replace('\\', '/').casefold()


def _ordered(values):
    return sorted(values.values(), key=lambda value: (_path_key(value), value))


def _condition_stack(value):
    _require(type(value) is list)
    _limit(len(value) <= 32)
    key, copied = [], []
    for condition in value:
        _require(type(condition) is dict
                 and set(condition) == {'directive', 'symbol', 'branch'})
        directive, symbol, branch = (condition['directive'], condition['symbol'],
                                     condition['branch'])
        _require(type(directive) is str and directive in ('IFDEF', 'IFNDEF'))
        _require(type(symbol) is str and _IDENTIFIER.fullmatch(symbol) is not None)
        _require(type(branch) is str and branch in ('then', 'else'))
        key.append((directive, symbol.casefold(), branch))
        copied.append(dict(directive=directive, symbol=symbol, branch=branch))
    return tuple(key), copied


def summarize_dependencies(dependencies, *, host_names=()):
    """Summarize a dependency list or an inspection report's dependencies field.

    Limit: 4096 occurrences, 512 kind/name groups, 64 candidates per input list,
    260 characters per relative path, 64 per identifier, 16384 retained input
    path items. Invalid input and exceeded limits raise fixed ValueError codes.
    host_names is a list/tuple of at most 4096 caller-supplied unit stems, never
    paths or proof of installation. Each conditions list has at most 32 lexical
    frames; each group retains at most 64 unique condition stacks. Extra fields
    are ignored, never copied. Counts preserve every occurrence; file-kind
    groups use relative reference paths plus the owner's directory context when
    present, otherwise a named bucket. This distinguishes literal lookup scopes;
    it does not select the root-relative or owner-relative candidate.
    """
    _require(type(host_names) in (tuple, list))
    _limit(len(host_names) <= 4096)
    catalog = set()
    for name in host_names:
        _require(type(name) is str and _IDENTIFIER.fullmatch(name) is not None)
        catalog.add(name.casefold())
    if type(dependencies) is dict:
        dependencies = dependencies.get('dependencies')
    _require(type(dependencies) is list)
    _limit(len(dependencies) <= _MAX_REFERENCES)
    groups = {}
    totals = dict.fromkeys(_STATUSES, 0)
    classification_totals = dict.fromkeys(_CLASSIFICATIONS, 0)
    path_items = 0
    for row in dependencies:
        _require(type(row) is dict)
        kind, name, status = row.get('kind'), row.get('name'), row.get('status')
        _require(type(kind) is str and kind in _KINDS)
        _require(type(name) is str and _IDENTIFIER.fullmatch(name) is not None)
        _require(type(status) is str and status in _STATUSES)
        owner = _path(row.get('owner'))
        classification = row.get('classification', 'notClassified')
        _require(type(classification) is str and classification in _CLASSIFICATIONS)
        external = row.get('externalCandidates', [])
        _require(type(external) is list)
        _limit(len(external) <= _MAX_CANDIDATES)
        for candidate in external:
            _require(type(candidate) is dict and type(candidate.get('library')) is str
                     and _IDENTIFIER.fullmatch(candidate['library']) is not None)
            _path(candidate.get('relative'))
        path_items += len(external)
        explicit = row.get('explicit', False)
        _require(type(explicit) is bool)
        if 'selectionVerified' in row:
            _require(type(row['selectionVerified']) is bool)
        if 'reference' in row:
            _path(row['reference'])
        candidates = row.get('candidates', [])
        dcu_candidates = row.get('dcuCandidates', [])
        for values in (candidates, dcu_candidates):
            _require(type(values) is list)
            _limit(len(values) <= _MAX_CANDIDATES)
            for value in values:
                _path(value)
        path_items += 1 + ('reference' in row) + len(candidates) + len(dcu_candidates)
        _limit(path_items <= _MAX_PATH_ITEMS)
        context_absent = 'conditionsContext' not in row
        context_unavailable = False
        if not context_absent:
            context = row['conditionsContext']
            _require(type(context) is str and _IDENTIFIER.fullmatch(context) is not None)
            context_unavailable = context != 'lexicalFileOnly'
        conditions_key, conditions = _condition_stack(row.get('conditions', []))
        owner_directory = None
        if kind in ('unit', 'package'):
            grouping_type, normalized_key = 'name', name.casefold()
        elif 'reference' in row:
            owner_directory = _path_key(owner).rpartition('/')[0]
            grouping_type, normalized_key = 'reference', _path_key(row['reference'])
            if owner_directory:
                grouping_type = 'ownerRelativeReference'
                normalized_key = owner_directory + ':' + normalized_key
            else:
                owner_directory = '.'
        else:
            grouping_type, normalized_key = 'missingReferenceBucket', name.casefold()
        key = (kind, grouping_type, normalized_key)
        if key not in groups:
            _limit(len(groups) < _MAX_GROUPS)
            groups[key] = dict(kind=kind, name=name, normalizedName=name.casefold(),
                               occurrences=0, statusCounts=dict.fromkeys(_STATUSES, 0),
                               classificationCounts=dict.fromkeys(_CLASSIFICATIONS, 0),
                               externalCandidateHints={},
                               owners={}, candidates={}, dcuCandidates={},
                               explicitEntryCandidates={}, explicitEntryOccurrences=0,
                               groupingType=grouping_type,
                               groupingKey=':'.join(key),
                               referenceOwnerDirectory=owner_directory,
                               groupingLimitation=('genericBucketWithoutReference'
                                   if grouping_type == 'missingReferenceBucket' else None),
                               conditionalOccurrences=0, conditions={},
                               conditionContextAbsentOccurrences=0,
                               conditionContextUnavailableOccurrences=0)
        group = groups[key]
        group['occurrences'] += 1
        group['conditionContextAbsentOccurrences'] += int(context_absent)
        group['conditionContextUnavailableOccurrences'] += int(context_unavailable)
        if conditions:
            group['conditionalOccurrences'] += 1
            if conditions_key not in group['conditions']:
                _limit(len(group['conditions']) < 64)
                group['conditions'][conditions_key] = conditions
        group['statusCounts'][status] += 1
        totals[status] += 1
        group['classificationCounts'][classification] += 1
        classification_totals[classification] += 1
        for candidate in external:
            hint_key = (candidate['library'].casefold(), _path_key(candidate['relative']))
            group['externalCandidateHints'].setdefault(hint_key,
                dict(library=candidate['library'], relative=candidate['relative'],
                     compilerSelectionVerified=False, provenanceAuthenticated=False,
                     verificationBasis='callerDeclaredProvenanceAndPinnedBytesOnly'))
        group['owners'].setdefault(_path_key(owner), owner)
        for target, values in (('candidates', candidates), ('dcuCandidates', dcu_candidates)):
            for value in values:
                group[target].setdefault(_path_key(value), value)
        if explicit and owner.lower().endswith(('.dpr', '.dpk')):
            group['explicitEntryOccurrences'] += 1
            for value in candidates:
                group['explicitEntryCandidates'].setdefault(_path_key(value), value)

    result_groups = []
    for key in sorted(groups):
        group = groups[key]
        for field in ('owners', 'candidates', 'dcuCandidates', 'explicitEntryCandidates'):
            group[field] = _ordered(group[field])
        group['conditions'] = [group['conditions'][context]
                               for context in sorted(group['conditions'])]
        hint = _HOST_NAMES.get(group['normalizedName']) if group['kind'] == 'unit' else None
        group['hostCatalogMatch'] = bool(
            group['kind'] == 'unit' and group['normalizedName'] in catalog)
        group['hostCatalogIsResolution'] = False
        group['nameHint'] = (dict(family=hint[0], sourceId=hint[1],
                                  isResolution=False) if hint else None)
        group['possibleHostNameCollision'] = bool(
            (hint or group['hostCatalogMatch'])
            and (group['candidates'] or group['dcuCandidates']))
        group['unresolvedOccurrences'] = group['statusCounts']['unresolvedInInspectedFolders']
        group['ambiguousOccurrences'] = group['statusCounts']['ambiguousCandidates']
        group['mixedStatuses'] = sum(count > 0 for count in group['statusCounts'].values()) > 1
        group['selectionVerified'] = False
        group['compilerSelectionVerified'] = False
        group['provenanceAuthenticated'] = False
        group['verificationBasis'] = 'callerDeclaredProvenanceAndPinnedBytesOnly'
        group['classificationEvidenceVerifiedBySummary'] = False
        group['externalCandidateHints'] = [group['externalCandidateHints'][k]
                                           for k in sorted(group['externalCandidateHints'])]
        result_groups.append(group)
    return dict(
        schemaVersion=1, referenceCount=len(dependencies), groupCount=len(result_groups),
        groups=result_groups, statusCounts=totals,
        classificationCounts=classification_totals, classificationEvidenceVerifiedBySummary=False,
        compilerSelectionVerified=False, provenanceAuthenticated=False,
        verificationBasis='callerDeclaredProvenanceAndPinnedBytesOnly',
        unresolvedOccurrences=totals['unresolvedInInspectedFolders'],
        ambiguousOccurrences=totals['ambiguousCandidates'],
        unresolvedUnitCount=sum(group['kind'] == 'unit' and group['unresolvedOccurrences'] > 0
                                for group in result_groups),
        selectionVerified=False, executionEnabled=False, dependencyClosureVerified=False,
        nameHintsAreResolution=False,
        hostCatalogNameCount=len(catalog), hostCatalogIsResolution=False,
        conditionalOccurrences=sum(group['conditionalOccurrences'] for group in result_groups),
        conditionsContext='lexicalOnlyNotEvaluated',
        conditionContextAbsentOccurrences=sum(
            group['conditionContextAbsentOccurrences'] for group in result_groups),
        conditionContextUnavailableOccurrences=sum(
            group['conditionContextUnavailableOccurrences'] for group in result_groups),
        limits=dict(references=_MAX_REFERENCES, groups=_MAX_GROUPS,
                    pathLength=_MAX_PATH_LENGTH, identifierLength=64,
                    candidatesPerList=_MAX_CANDIDATES, totalPathItems=_MAX_PATH_ITEMS,
                    hostNames=4096, conditionDepth=32, conditionStacksPerGroup=64),
    )

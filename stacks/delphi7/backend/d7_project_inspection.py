"""Bounded read-only inventory, deliberately separate from build acceptance.

Never choose compiler search paths or promote uncertain configuration/encoding.
Only literal in-tree candidates or exact registered external files can be read.
Reports retain local paths and should be handled as private inspection evidence.
"""
from collections import deque
from pathlib import Path
import re

from .d7_config_inventory import inventory_config, compare_configurations
from .d7_dependency_summary import summarize_dependencies
from .d7_external_inventory import ExternalInventory
from .d7_project_inputs import _Project, _relative, _lex, _decode, _IDENT, configuration_support
from .d7_paths import Rejected, ReadBudget, check, child, evidence


_CONFIG_HINT_LOOKUPS = 2048
_CONFIG_HINT_RESULTS = 512
_CANDIDATE_LOOKUPS = 8192


class _Inspection:
    def __init__(self, root, codecs, external_inventory=None):
        self.project = _Project(root, codecs)
        self.result = dict(schemaVersion='d7.project-inspection.v1', state='inspectionPartial',
                           approvalGranted=False, executionEnabled=False, writeEnabled=False,
                           configurationEquivalent=False, dependencyClosureVerified=False,
                           configurations=[], configurationPaths=[], files=[], dependencies=[], issues=[], pins=[])
        self.seen = set()
        self.queue = deque()
        self.references = 0
        self.declared_units = {}
        self.declaration_references = {}
        self.unit_headers = {}
        self.lookups = 0
        self.result['candidateLookupTruncated'] = False
        self.external = ExternalInventory(external_inventory, self.project.root)
        self.result['externalInventory'] = self.external.report
        self.result['compilerSelectionVerified'] = False

    def issue(self, code, file, **details):
        check(len(self.result['issues']) < 2048, 'inspectionIssueLimit')
        self.result['issues'].append(dict(code=code, file=str(file), **details))

    def read_text(self, path):
        p = self.project
        check(len(p.pins) < 512, 'projectFileLimit')
        info = evidence(child(p.root, str(path)), budget=p.text_budget)
        pin = {k: info[k] for k in ('path', 'length', 'sha256', 'volumeFileId')}
        check(path not in p.pins or p.pins[path] == pin, 'inspectionInputsChanged')
        p.pins[path] = pin
        raw = p.text_budget.raw
        codec = p.codecs.get(path, 'ascii')
        file = dict(file=str(path), length=len(raw), sha256=pin['sha256'],
                    crlf=raw.count(b'\r\n'), loneLf=raw.count(b'\n') - raw.count(b'\r\n'),
                    bom=raw.startswith((b'\xef\xbb\xbf', b'\xff\xfe', b'\xfe\xff')),
                    codec=codec, encodingConfirmed=False, asciiOnly=all(b < 128 for b in raw),
                    codecBasis='explicitReadAssumption' if path in p.codecs else 'asciiDefault')
        self.result['files'].append(file)
        try:
            return _decode(raw, codec)
        except Rejected as exc:
            candidates = []
            if str(exc) == 'textCodecMismatch':
                for candidate in ('cp949', 'utf-8'):
                    try:
                        _decode(raw, candidate)
                        candidates.append(candidate)
                    except Rejected:
                        pass
            file['codecCandidates'] = candidates
            self.issue(str(exc), path, codecCandidates=candidates,
                       action='Supply a per-file reading assumption; do not convert source bytes.')
            return None

    def pin_binary(self, path):
        if path in self.project.pins:
            return
        check(len(self.project.pins) < 512, 'projectFileLimit')
        info = evidence(child(self.project.root, str(path)), budget=self.project.data_budget)
        self.project.pins[path] = {k: info[k] for k in ('path', 'length', 'sha256', 'volumeFileId')}

    def candidate_folders(self, owner, kind, explicit):
        # This is a list of inspected locations, not DCC32 search precedence.
        rows = [dict(path=Path(), source='projectRoot')]
        if not explicit:
            if owner.parent != Path():
                rows.append(dict(path=owner.parent, source='ownerDirectory'))
            for setting in self.result['configurationPaths']:
                if setting['kind'] != kind:
                    continue
                for value in setting['values']:
                    if value['status'] == 'inTreeDirectory':
                        rows.append(dict(path=Path(value['relative']), source='recordedSearchPath',
                                         file=setting['file'], line=setting['line'], position=value['position']))
        return rows

    def find_candidate(self, path, owner):
        if self.lookups >= _CANDIDATE_LOOKUPS:
            if not self.result['candidateLookupTruncated']:
                self.issue('candidateLookupLimit', owner)
                self.result['candidateLookupTruncated'] = True
            return None
        self.lookups += 1
        try:
            return self.project.find(path)
        except (Rejected, OSError) as exc:
            self.issue(str(exc) if isinstance(exc, Rejected) else 'candidateReadFailed', owner)
            return None

    def reference(self, owner, kind, name, target, explicit=False, conditions=(), conditions_known=True):
        self.references += 1
        check(self.references <= 2048, 'dependencyLimit')
        row = dict(referenceIndex=self.references, owner=str(owner), kind=kind, name=name, explicit=explicit,
                   status='unresolvedInInspectedFolders',
                   selectionVerified=False, condition='notEvaluated',
                   conditions=list(conditions), conditionsContext=(
                       'lexicalFileOnly' if conditions_known else 'unavailableAfterUnsupportedConditional'))
        self.result['dependencies'].append(row)
        row.update(candidateOnly=True, compilerSelectionVerified=False)
        row['externalCandidates'] = self.external.candidates(kind, name) if not explicit else []
        if kind == 'package':
            row['status'] = 'externalNotInspected'
            return
        try:
            relative = _relative(target)
        except Rejected as exc:
            row['status'] = 'pathRejected'
            row['reason'] = str(exc)
            return
        suffixes = {'unit': ('.pas',), 'include': ('.inc',),
                    'resource': ('.dfm', '.res'), 'object': ('.obj',)}[kind]
        if relative.suffix.lower() not in suffixes:
            row['status'] = 'unsupportedFileType'
            return
        row['reference'] = str(relative)
        # Read only recorded in-tree search directories. All candidates are retained;
        # neither these directories nor a name hint choose the compiler's input.
        locations = self.candidate_folders(owner, kind, explicit)
        row['inspectedLocations'] = [dict(item, path=str(item['path'])) for item in locations]
        row['searchOrderVerified'] = False
        folders = list(dict.fromkeys(item['path'] for item in locations))
        candidates = []
        for folder in folders:
            try:
                found = self.find_candidate(folder / relative, owner)
                if found is not None and found not in candidates:
                    candidates.append(found)
            except (Rejected, OSError) as exc:
                self.issue(str(exc) if isinstance(exc, Rejected) else 'candidateReadFailed', owner,
                           reference=name)
        local_candidates = set(candidates)
        if kind == 'unit' and not explicit:
            candidates = sorted(set(candidates) | self.declared_units.get(name.casefold(), set()), key=str)
        if kind == 'unit' and explicit and owner.suffix.lower() in ('.dpr', '.dpk'):
            self.declared_units.setdefault(name.casefold(), set()).update(candidates)
            origins = self.declaration_references.setdefault(name.casefold(), {})
            for candidate in candidates:
                origins.setdefault(candidate, []).append(row['referenceIndex'])
        row['candidates'] = list(map(str, candidates))
        declared = self.declared_units.get(name.casefold(), set()) if kind == 'unit' else set()
        row['candidateEvidence'] = [dict(path=str(p), sources=(
            (['literalProjectPath'] if explicit and p in local_candidates else []) +
            (['inspectedLocalLocation'] if not explicit and p in local_candidates else []) +
            (['entryDeclaration'] if p in declared else []))) for p in candidates]
        if kind == 'unit':
            compiled = {(folder / relative).with_suffix('.dcu') for folder in folders}
            compiled.update(p.with_suffix('.dcu') for p in candidates)
            row['dcuCandidates'] = list(map(str, sorted({found for p in compiled
                if (found := self.find_candidate(p, owner)) is not None}, key=str)))
            for binary in row['dcuCandidates']:
                try:
                    self.pin_binary(Path(binary))
                except (Rejected, OSError) as exc:
                    row.setdefault('candidateErrors', []).append(dict(path=binary,
                        code=str(exc) if isinstance(exc, Rejected) else 'candidateReadFailed'))
        if not candidates:
            row['status'] = 'unresolvedInInspectedFolders'
            return
        row['status'] = 'ambiguousCandidates' if len(candidates) > 1 else 'localCandidate'
        for candidate in candidates:
            if kind in ('unit', 'include'):
                if candidate not in self.seen:
                    self.seen.add(candidate)
                    self.queue.append(candidate)
            else:
                try:
                    self.pin_binary(candidate)
                except (Rejected, OSError) as exc:
                    row.setdefault('candidateErrors', []).append(dict(path=str(candidate),
                        code=str(exc) if isinstance(exc, Rejected) else 'candidateReadFailed'))

    def source(self, path, text):
        # Lexer handles strings/comments; directives are reported, not executed.
        tokens = []
        try:
            for token in _lex(text):
                self.project.remaining_tokens -= 1
                check(self.project.remaining_tokens >= 0, 'tokenLimit')
                tokens.append(token)
        except Rejected as exc:
            # Only already-yielded tokens are trustworthy. Retain complete
            # prefix references, but never resume lexing beyond the error.
            self.issue(str(exc), path, inspectedRegion='lexicalPrefixOnly',
                       remainderInspected=False)
        header = [t for t in tokens[:16] if t[0] != 'directive']
        if len(header) >= 2 and header[0][0] == header[1][0] == 'word':
            if header[0][1].lower() in ('unit', 'program', 'library', 'package'):
                self.unit_headers[str(path)] = header[1][1]
                if path.suffix.lower() in ('.dpr', '.dpk'):
                    self.result['entryKind'] = header[0][1].lower()
        conditions = []
        conditions_known = True

        def current_conditions():
            return [dict(c) for c in conditions] if conditions_known else []

        def directive(value):
            nonlocal conditions_known
            key = re.match(r'[A-Za-z]+', value)
            keyword = key.group().upper() if key else 'unknown'
            if (keyword.startswith('IF') and keyword not in ('IFDEF', 'IFNDEF')) or keyword == 'ELSEIF':
                conditions_known = False
                self.issue('conditionalContextUnavailable', path, directive=keyword)
                return 'unsupported'
            if not conditions_known and keyword in ('IFDEF', 'IFNDEF', 'ELSE', 'ENDIF', 'IFEND'):
                return 'unsupported'
            match = re.fullmatch(r'(IFDEF|IFNDEF)[ \t]+([A-Za-z_][A-Za-z_0-9]{0,63})', value, re.I | re.ASCII)
            if match:
                check(len(conditions) < 32, 'conditionalDepthLimit')
                conditions.append(dict(directive=match[1].upper(), symbol=match[2], branch='then'))
                return 'conditional'
            if keyword in ('IFDEF', 'IFNDEF'):
                conditions_known = False
                self.issue('conditionalContextUnavailable', path, directive=keyword)
                return 'unsupported'
            upper = value.upper()
            if upper in ('ELSE', 'ENDIF'):
                if not conditions or (upper == 'ELSE' and conditions[-1]['branch'] == 'else'):
                    self.issue('unmatchedConditionDirective', path, directive=upper)
                    conditions_known = False
                    self.issue('conditionalContextUnavailable', path, directive=upper,
                               reason='unmatchedConditionDirective')
                    return 'invalid'
                if upper == 'ELSE':
                    conditions[-1]['branch'] = 'else'
                else:
                    conditions.pop()
                return 'transition'
            if keyword == 'APPTYPE':
                app = re.fullmatch(r'APPTYPE[ \t]+(CONSOLE|GUI)', value, re.I | re.ASCII)
                self.issue('directiveNotEvaluated', path, directive='APPTYPE',
                           recordedApplicationType=app[1].upper() if app else 'unsupported',
                           effectiveApplicationTypeKnown=False, conditions=current_conditions(),
                           conditionsContext=('lexicalFileOnly' if conditions_known else
                                              'unavailableAfterUnsupportedConditional'))
                return 'unsupported'
            match = re.fullmatch(r'(I|INCLUDE|R|RESOURCE|L|LINK)[ \t]+(.+)', value, re.I | re.ASCII)
            if not match:
                key = re.match(r'[A-Za-z]+', value)
                self.issue('directiveNotEvaluated', path,
                           directive=key.group().upper() if key else 'unknown')
                return 'unsupported'
            name = match[2]
            if name.startswith("'") and name.endswith("'"):
                name = name[1:-1]
            if name.lower() in ('*.dfm', '*.res'):
                if path.suffix.lower() == '.inc':
                    self.issue('includeWildcardContextRequired', path)
                    return 'unsupported'
                name = path.stem + name[1:]
            kind = {'I': 'include', 'R': 'resource', 'L': 'object'}[match[1][0].upper()]
            self.reference(path, kind, kind, name, conditions=current_conditions(),
                           conditions_known=conditions_known)
            return 'reference'

        i = 0
        while i < len(tokens):
            tag, value = tokens[i]
            i += 1
            if tag == 'directive':
                directive(value)
            if tag != 'word' or value.lower() not in ('uses', 'contains', 'requires'):
                continue
            clause = value.lower()
            while i < len(tokens):
                while i < len(tokens) and tokens[i][0] == 'directive':
                    kind = directive(tokens[i][1])
                    if kind not in ('conditional', 'transition'):
                        self.issue('dependencyClauseDirectiveNotExpanded', path)
                    i += 1
                if i == len(tokens):
                    self.issue('dependencyClauseNotFullyParsed', path)
                    break
                tag, name = tokens[i]
                i += 1
                if tag != 'word' or not _IDENT.fullmatch(name):
                    self.issue('dependencyClauseNotFullyParsed', path)
                    break
                target, explicit = name + '.pas', False
                context = current_conditions()
                context_known = conditions_known
                if i < len(tokens) and tokens[i][0] == 'word' and tokens[i][1].lower() == 'in':
                    i += 1
                    if i >= len(tokens) or tokens[i][0] != 'string':
                        self.issue('dependencyClauseNotFullyParsed', path)
                        break
                    target, explicit = tokens[i][1], True
                    i += 1
                transition = False
                while i < len(tokens) and tokens[i][0] == 'directive':
                    directive_kind = directive(tokens[i][1])
                    transition = directive_kind == 'transition' or transition
                    if directive_kind not in ('conditional', 'transition'):
                        self.issue('dependencyClauseDirectiveNotExpanded', path)
                    i += 1
                if i >= len(tokens) or (tokens[i] not in (('symbol', ','), ('symbol', ';'))
                                       and not (transition and tokens[i][0] == 'word')):
                    self.issue('dependencyClauseNotFullyParsed', path)
                    break
                separator = tokens[i][1] if tokens[i][0] == 'symbol' else ','
                if tokens[i][0] == 'symbol':
                    i += 1
                self.reference(path, 'package' if clause == 'requires' else 'unit', name, target, explicit,
                               conditions=context, conditions_known=context_known)
                if separator == ';':
                    break
        if conditions and conditions_known:
            self.issue('conditionContextIncomplete', path)

    def config_paths(self, path, text, inventory):
        # Only safe in-tree relative path *metadata* is queried. No search path
        # is applied to reference resolution and no external/macro path is opened.
        mapping = {'searchpath': 'unit', 'includepath': 'include', 'resourcepath': 'resource',
                   'objpath': 'object', 'outputdir': 'output', 'unitoutputdir': 'output',
                   'packagedlloutputdir': 'output', 'packagedcpoutputdir': 'output'}
        cfg = {'U': 'unit', 'I': 'include', 'R': 'resource', 'O': 'object',
               'E': 'output', 'N': 'output', 'LE': 'output', 'LN': 'output'}
        lines = re.split(r'\r\n?|\n', text)
        for item in inventory['entries']:
            line = lines[item['line']-1].strip(' \t')
            if inventory['format'] == 'CFG' and item.get('option') in cfg:
                key = item['option']
                kind, value = cfg[key], line[len(key)+1:]
            elif item.get('section', '').casefold() == 'directories' and item.get('key', '').casefold() in mapping:
                kind, value = mapping[item['key'].casefold()], line.partition('=')[2].strip()
            else:
                continue
            if (len(value) >= 2 and value.startswith('"') and value.endswith('"')
                    and value.count('"') == 2):
                value = value[1:-1]
            row = dict(file=str(path), line=item['line'], kind=kind,
                       appliedToResolution=False, values=[])
            self.result['configurationPaths'].append(row)
            check(len(self.result['configurationPaths']) <= 128, 'configurationPathLimit')
            if not value:
                row['status'] = 'emptySetting'
                continue
            parts = value.split(';')
            check(len(parts) <= 32, 'configurationPathLimit')
            row['status'] = 'inspectionOnly'
            for number, part in enumerate(parts, 1):
                if (len(part) >= 2 and part.startswith('"') and part.endswith('"')
                        and part.count('"') == 2):
                    part = part[1:-1]
                try:
                    relative = _relative(part)
                except Rejected:
                    row['values'].append(dict(position=number, status='notInspected'))
                    continue
                if kind == 'output':
                    row['values'].append(dict(position=number, relative=str(relative), status='outputNotOpened'))
                    continue
                try:
                    found = self.project.find(relative)
                    if found is None:
                        row['values'].append(dict(position=number, relative=str(relative), status='missingInTree'))
                    else:
                        evidence(child(self.project.root, str(found)), True)
                        row['values'].append(dict(position=number, relative=str(found), status='inTreeDirectory'))
                except (Rejected, OSError) as exc:
                    row['values'].append(dict(position=number, relative=str(relative), status='notInspected'))
                    self.issue(str(exc) if isinstance(exc, Rejected) else 'configurationPathReadFailed', path)

    def configured_unit_hints(self):
        # Directory-entry hints only: never open/parse the leaf, select a unit,
        # change resolution status or add a configured path to the source queue.
        report = dict(entries=[], lookups=0, truncated=False,
                      limits=dict(lookups=_CONFIG_HINT_LOOKUPS, entries=_CONFIG_HINT_RESULTS),
                      directoryEntriesOnly=True, fileContentRead=False,
                      selectionVerified=False, appliedToResolution=False)
        self.result['configuredUnitHints'] = report
        folders = {}
        for index, setting in enumerate(self.result['configurationPaths']):
            if setting['kind'] != 'unit':
                continue
            for value in setting['values']:
                if value['status'] == 'inTreeDirectory':
                    folders.setdefault(Path(value['relative']), set()).add(index)
        names = {}
        for row in self.result['dependencies']:
            if (row['kind'] == 'unit' and not row['explicit']
                    and _IDENT.fullmatch(row['name'])
                    and row.get('reference') and len(Path(row['reference']).parts) == 1):
                names.setdefault(row['name'].casefold(), row['name'])
        for name in sorted(names.values(), key=str.casefold):
            for folder, indexes in sorted(folders.items(), key=lambda item: str(item[0])):
                for suffix in ('.pas', '.dcu'):
                    if (report['lookups'] >= _CONFIG_HINT_LOOKUPS
                            or len(report['entries']) >= _CONFIG_HINT_RESULTS):
                        report['truncated'] = True
                        return
                    report['lookups'] += 1
                    # find() verifies ancestor directories and shares the global
                    # filename budget. The leaf may be a directory or link; no
                    # regular-file, current existence or integrity claim is made.
                    found = self.project.find(folder / (name + suffix))
                    if found is not None:
                        sources = [self.result['configurationPaths'][i] for i in sorted(indexes)]
                        report['entries'].append(dict(unit=name, path=str(found),
                            status='directoryEntryObservedOnly',
                            settings=[dict(file=s['file'], line=s['line']) for s in sources[:8]],
                            settingsOmitted=max(0, len(sources)-8)))

    def run(self, entry):
        name = _relative(entry)
        check(len(name.parts) == 1 and name.suffix.lower() in ('.dpr', '.dpk'), 'invalidEntry')
        path = self.project.find(name)
        check(path is not None, 'missingEntry')
        config_texts = {}
        config_texts_available = True
        for ext in ('.cfg', '.dof'):
            config = self.project.find(path.with_suffix(ext))
            if config is not None:
                text = self.read_text(config)
                if text is not None:
                    config_texts[ext] = text
                    inventory = inventory_config(text, ide=ext == '.dof')
                    self.result['configurations'].append(dict(file=str(config), **inventory,
                        reviewSupport=configuration_support(text, ext == '.dof')))
                    self.config_paths(config, text, inventory)
                else:
                    config_texts_available = False
        self.result['configurationComparison'] = (compare_configurations(
            config_texts.get('.cfg'), config_texts.get('.dof')) if config_texts_available else
            dict(available=False, reason='configurationTextUnavailable',
                 configurationEquivalent=False, executionEnabled=False, precedenceChosen=False))
        self.queue.append(path)
        self.seen.add(path)
        while self.queue:
            current = self.queue.popleft()
            try:
                text = self.read_text(current)
                if text is not None:
                    self.source(current, text)
            except (Rejected, OSError) as exc:
                if str(exc) in ('inspectionInputsChanged', 'fileChanged'):
                    raise
                self.issue(str(exc) if isinstance(exc, Rejected) else 'candidateReadFailed', current,
                           remainderInspected=False)
        self.configured_unit_hints()
        # Recheck every read file from a verified handle before returning the report.
        budget = ReadBudget()
        for pin in self.project.pins.values():
            now = evidence(Path(pin['path']), budget=budget)
            check(all(now[k] == pin[k] for k in ('length', 'sha256', 'volumeFileId')), 'inspectionInputsChanged')
        self.external.revalidate()
        self.result['pins'] = list(self.project.pins.values())
        self.classify_candidates()
        try:
            self.result['dependencySummary'] = summarize_dependencies(self.result['dependencies'])
        except ValueError as exc:
            self.result['dependencySummary'] = dict(available=False,
                selectionVerified=False, executionEnabled=False)
            self.issue(str(exc), path)
        self.result['summary'] = dict(readFiles=len(self.project.pins),
            references=len(self.result['dependencies']), issues=len(self.result['issues']),
            configurationIssues=sum(len(c['issues']) for c in self.result['configurations']),
            configurationTruncated=any(c['truncated'] for c in self.result['configurations']),
            unresolved=sum(d['status'] != 'localCandidate' for d in self.result['dependencies']))
        self.result['summary'].update(candidateLookups=self.lookups, candidateLookupLimit=_CANDIDATE_LOOKUPS,
            classifiedUnresolved=sum(d['classification'] == 'unresolved' for d in self.result['dependencies']))
        self.result['limitations'] = ['literalReferencesOnly', 'conditionsAndSearchPrecedenceNotEvaluated',
            'externalFilesOnlyFromExplicitPinnedInventory', 'externalSourceContentsNotParsed',
            'provenanceIsUnauthenticatedCallerAssertion', 'nonAsciiCodecsAreReadingAssumptions',
            'notABuildManifest', 'notCompilerOrIdeEquivalence']
        return self.result

    def classify_candidates(self):
        for row in self.result['dependencies']:
            # Origin IDs address dependencies[ID - 1], retaining the declaration's
            # owner and lexical conditions without copying or evaluating them.
            # Resolve after all entry declarations; the lexer supplies no lines.
            origins = self.declaration_references.get(row['name'].casefold(), {}) if row['kind'] == 'unit' else {}
            for candidate in row.get('candidateEvidence', []):
                candidate['declarationReferences'] = list(origins.get(Path(candidate['path']), ()))
            source = row.get('candidates', [])
            compiled = row.get('dcuCandidates', [])
            external = row.get('externalCandidates', [])
            paths = source + compiled
            row['candidatePins'] = [self.project.pins[Path(p)] for p in paths
                                    if Path(p) in self.project.pins]
            mismatch = [p for p in source if row['kind'] == 'unit' and p in self.unit_headers
                        and self.unit_headers[p].casefold() != row['name'].casefold()]
            row['unitDeclarationMismatches'] = mismatch
            row['possibleShadowing'] = bool(paths and external) or len(source) > 1
            row['verificationBasis'] = 'candidateLocationsAndPinnedBytesOnly'
            row['provenanceAuthenticated'] = False
            if row.get('candidateErrors') or any(Path(p) not in self.project.pins for p in paths):
                category = 'unresolved'
            elif mismatch or (source and compiled) or (paths and external):
                category = 'conflicting'
            elif len(paths) > 1:
                category = 'ambiguous'
            elif paths:
                category = 'projectUnit' if row['kind'] == 'unit' else 'projectFile'
            elif external:
                suffixes = {Path(r['relative']).suffix.lower() for r in external}
                if '.pas' in suffixes and '.dcu' in suffixes:
                    category = 'conflicting'
                elif len(external) > 1:
                    category = 'ambiguous'
                else:
                    category = external[0]['classification']
                row['verificationBasis'] = 'callerDeclaredProvenanceAndPinnedBytesOnly'
            else:
                category = 'unresolved'
            row['classification'] = category


def inspect_project(project_root, entry, *, codecs, external_inventory=None):
    """Read metadata/literal candidates only; no compiler/work root or execution path."""
    try:
        return _Inspection(project_root, codecs, external_inventory).run(entry)
    except OSError:
        raise Rejected('inputInspectionFailed') from None

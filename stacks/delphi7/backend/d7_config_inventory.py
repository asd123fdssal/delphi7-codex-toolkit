"""Bounded, value-free CFG/DOF inventory; never execution configuration.

The caller owns decoding and the byte limit. This module accepts only text and
does not open paths, resolve macros, run tools, or modify the compiler parser.
Path types are lexical hints, not validation or configuration equivalence.
"""
import re


_LIMIT = 512
_IDENTIFIER = re.compile(r'[A-Za-z_][A-Za-z0-9_]{0,63}')
_KNOWN_SECTIONS = frozenset({
    'compiler', 'linker', 'directories', 'parameters', 'versioninfo',
    'versioninfokeys', 'excludedpackages', 'includedpackages', 'language',
    'fileversion',
})
_SECTION_ALIASES = {'version info': 'VersionInfo',
                    'version info keys': 'VersionInfoKeys',
                    'excluded packages': 'ExcludedPackages'}
_PATH_KEYS = frozenset({
    'searchpath', 'outputdir', 'unitoutputdir', 'packagedlloutputdir',
    'packagedcpoutputdir', 'objpath', 'includepath', 'resourcepath',
})
_OUTPUT_KEYS = _PATH_KEYS - {'searchpath', 'objpath', 'includepath', 'resourcepath'}


def _name(value):
    return value if _IDENTIFIER.fullmatch(value) else 'unknown'


def _path_type(value):
    # Report the strongest visible lexical concern in a list; do not normalize,
    # expand, validate, or return any path value.
    value = value.strip()
    # An IDE can quote the complete semicolon list. Only a single enclosing
    # pair is removed; per-item or malformed quotes retain the existing checks.
    if value.startswith('"') and value.endswith('"') and value.count('"') == 2:
        value = value[1:-1]
    kinds = set()
    for item in value.split(';'):
        item = item.strip()
        if item.startswith('"') and item.endswith('"') and len(item) >= 2:
            item = item[1:-1]
        if not item or '"' in item or any(ord(c) < 32 for c in item):
            kinds.add('unknown')
        elif '$' in item or '%' in item:
            kinds.add('macro')
        elif item.startswith(('\\', '/')) or re.match(r'^[A-Za-z]:[\\/]', item):
            kinds.add('absolute')
        elif ':' in item or item.startswith('@'):
            kinds.add('unknown')
        elif '..' in item.replace('\\', '/').split('/'):
            kinds.add('parent')
        else:
            kinds.add('relative')
    for kind in ('unknown', 'macro', 'absolute', 'parent', 'relative'):
        if kind in kinds:
            return kind
    return 'unknown'


def _cfg_entry(line, number):
    entry = dict(line=number, kind='unknown', option='unknown', pathType='unknown')
    issues = []
    if line in ('-CG', '-CC', '-cg'):
        entry.update(kind='codeGeneration', option=line[1:])
    elif line == '-M':
        entry.update(kind='buildMode', option='M')
    elif line.startswith(('-w-', '-w+')):
        entry.update(kind='warning', option='w')
    elif line.startswith('-K$'):
        entry.update(kind='imageBase', option='K')
    elif re.fullmatch(r'-\$M[0-9]+,[0-9]+', line):
        entry.update(kind='stackSize', option='$M')
    elif re.fullmatch(r'-H[+-]', line):
        entry.update(kind='hint', option='H')
    elif line.startswith('@'):
        entry['kind'] = 'responseFile'
        entry['option'] = '@'
        entry['pathType'] = _path_type(line[1:])
        issues.append('responseFileNotRead')
    elif line.startswith(('$', '-$')):
        match = re.match(r'^-?\$([A-Za-z])', line)
        entry['kind'] = 'directive'
        if match:
            entry['option'] = '$' + match[1].upper()
        else:
            issues.append('malformedDirective')
    elif line.startswith('-'):
        match = re.match(r'^-(LE|LN|[A-Z])(.*)$', line)
        if not match:
            issues.append('unknownOption')
            return entry, issues
        key, value = match.groups()
        if key in ('LE', 'LN', 'E', 'N'):
            kind = 'output'
        elif key in 'UIRO':
            kind = 'searchPath'
        elif key == 'A':
            kind = 'alias'
        elif key == 'W':
            kind = 'warning'
        elif key == 'D':
            kind = 'define'
        elif key in 'BHJKMPQTVYZ' and value in ('', '+', '-'):
            kind = 'other'
        else:
            issues.append('unknownOption')
            return entry, issues
        entry.update(kind=kind, option=key)
        if kind in ('searchPath', 'output'):
            entry['pathType'] = _path_type(value)
            if kind == 'output' and entry['pathType'] != 'relative':
                issues.append('outputPathNeedsReview')
        if kind in ('searchPath', 'output', 'alias', 'define') and not value.strip():
            issues.append('emptyValue')
    else:
        issues.append('malformedCfgLine')
    return entry, issues


def inventory_config(text, ide=False):
    """Return bounded metadata only; ide=True selects DOF section/key syntax.

    entries and issues each contain at most 512 items. truncated also marks an
    issue limit reached. A report is never an authorization or parser input.
    Names outside the ASCII identifier grammar are replaced by "unknown".
    """
    if type(text) is not str or type(ide) is not bool:
        raise TypeError('inventoryRequiresTextAndBoolean')
    report = dict(format='DOF' if ide else 'CFG', entries=[], issues=[],
                  interpretedForExecution=False, executionEnabled=False,
                  approvalGranted=False, configurationEquivalent=False,
                  valuesOmitted=True, truncated=False)
    sections, keys = set(), set()
    section = None

    def issue(code, number):
        if len(report['issues']) < _LIMIT:
            report['issues'].append(dict(line=number, code=code))
        else:
            report['truncated'] = True

    lines = re.split(r'\r\n?|\n', text)
    if lines[-1] == '':
        lines.pop()
    for number, raw in enumerate(lines, 1):
        if len(report['entries']) == _LIMIT:
            report['truncated'] = True
            break
        line = raw.strip(' \t')
        if not line or line.startswith((';', '#')):
            entry = dict(line=number, kind='blank' if not line else 'comment')
            if not ide:
                entry.update(option='unknown', pathType='unknown')
            report['entries'].append(entry)
            continue
        if any(ord(c) < 32 and c != '\t' for c in line):
            if ide and line.startswith('['):
                section = None
            entry = dict(line=number, kind='unknown')
            if not ide:
                entry.update(option='unknown', pathType='unknown')
            report['entries'].append(entry)
            issue('controlCharacter', number)
            continue
        if not ide:
            entry, codes = _cfg_entry(line, number)
            report['entries'].append(entry)
            for code in codes:
                issue(code, number)
            continue
        if line.startswith('['):
            if not line.endswith(']') or line.count('[') != 1 or line.count(']') != 1:
                section = None
                report['entries'].append(dict(line=number, kind='unknown'))
                issue('malformedSection', number)
                continue
            section = line[1:-1].strip()
            section = _SECTION_ALIASES.get(section.casefold(), section)
            normalized = section.casefold()
            report['entries'].append(dict(line=number, kind='section',
                                          section=_name(section)))
            if not _IDENTIFIER.fullmatch(section):
                issue('invalidIdentifier', number)
            if normalized in sections:
                issue('duplicateSection', number)
            sections.add(normalized)
            if normalized not in _KNOWN_SECTIONS:
                issue('unknownSection', number)
            continue
        name, eq, value = line.partition('=')
        if not eq:
            report['entries'].append(dict(line=number, kind='unknown'))
            issue('malformedSetting', number)
            continue
        name = name.strip()
        entry = dict(line=number, kind='setting', section=_name(section or ''),
                     key=_name(name), pathType='unknown')
        report['entries'].append(entry)
        if not _IDENTIFIER.fullmatch(name):
            issue('invalidIdentifier', number)
        if section is None:
            issue('missingSection', number)
        pair = (None if section is None else section.casefold(), name.casefold())
        if pair in keys:
            issue('duplicateKey', number)
        keys.add(pair)
        if not value.strip():
            issue('emptyValue', number)
        if section is not None and section.casefold() == 'directories':
            if name.casefold() in _PATH_KEYS:
                entry['pathType'] = _path_type(value)
                if name.casefold() in _OUTPUT_KEYS and entry['pathType'] != 'relative':
                    issue('outputPathNeedsReview', number)
    return report


def _compiler_directive_observations(text, report):
    """Limited recorded-value normalization, with no effective-option inference."""
    items = {}
    lines = re.split(r'\r\n?|\n', text)
    section = None
    compiler_sections = 0
    ambiguous_section = malformed_setting = False
    ide = report['format'] == 'DOF'
    for entry in report['entries']:
        raw = lines[entry['line'] - 1].strip(' \t')
        if not ide:
            # Numeric -$M is a stack pair, distinct from the RTTI M directive.
            if re.fullmatch(r'-\$M[0-9]+,[0-9]+', raw):
                continue
            candidate = re.match(r'^-?\$([A-Z])', raw, re.I | re.ASCII)
            if not candidate:
                continue
            letter = candidate[1].upper()
            value = raw if re.fullmatch(r'-\$(A[1248]|[B-X][+-]|Y[D+-]|Z[124])', raw) else None
        else:
            if entry['kind'] == 'section':
                section = entry['section'].casefold()
                compiler_sections += section == 'compiler'
                continue
            if raw.startswith('['):
                section = None
                ambiguous_section = True
                continue
            if section != 'compiler' or entry['kind'] in ('blank', 'comment'):
                continue
            if entry['kind'] == 'unknown':
                malformed_setting = True
            name, eq, recorded = raw.partition('=')
            letter = name.strip(' \t').upper()
            if len(letter) != 1 or letter not in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ':
                continue
            recorded = recorded.strip(' \t')
            allowed = (('1', '2', '4', '8') if letter == 'A' else
                       ('1',) if letter in ('Y', 'Z') else ('0', '1'))
            value = None
            if eq and recorded in allowed and entry['kind'] == 'setting':
                suffix = (recorded if letter in ('A', 'Z') else 'D' if letter == 'Y'
                          else '+' if recorded == '1' else '-')
                value = '-$' + letter + suffix
        items.setdefault(letter, []).append((entry['line'], value))
    issue = ('notComparedAmbiguousSection' if ambiguous_section else
             'notComparedDuplicateSection' if compiler_sections > 1 else
             'notComparedMalformed' if malformed_setting else None)
    return items, issue


def _recorded_stack(parts):
    if not all(re.fullmatch(r'[1-9][0-9]{0,9}', part) for part in parts):
        return None
    low, high = map(int, parts)
    return (low, high) if 1024 <= low <= high <= 2147483647 else None


def _compiler_option_observations(text, report):
    """Normalize recorded diagnostic, stack and image values, never defaults."""
    records = {key: [] for key in ('Hint', 'Warning', 'Stack', 'Min', 'Max', 'ImageBase')}
    issues, sections = {}, {'compiler': 0, 'linker': 0}
    lines = re.split(r'\r\n?|\n', text)
    section, ambiguous = None, False
    ide = report['format'] == 'DOF'
    for entry in report['entries']:
        raw = lines[entry['line'] - 1].strip(' \t')
        if not ide:
            if raw.startswith('-K'):
                key = 'ImageBase'
                match = re.fullmatch(r'-K\$([0-9A-Fa-f]{1,8})', raw)
                value = int(match[1], 16) if match else None
            elif raw.startswith(('-H', '-W')):
                key = 'Hint' if raw[1] == 'H' else 'Warning'
                value = raw[-1] == '+' if re.fullmatch(r'-[HW][+-]', raw) else None
            elif re.match(r'^-?\$M', raw, re.I | re.ASCII) and raw not in ('-$M+', '-$M-'):
                key = 'Stack'
                match = re.fullmatch(r'-\$M([1-9][0-9]{0,9}),([1-9][0-9]{0,9})', raw)
                value = _recorded_stack(match.groups()) if match else None
            else:
                continue
        else:
            if entry['kind'] == 'section':
                section = entry['section'].casefold()
                header = raw[1:-1].strip()
                if (not _IDENTIFIER.fullmatch(_SECTION_ALIASES.get(header.casefold(), header))
                        and not re.fullmatch(r'HistoryLists\\[A-Za-z_][A-Za-z0-9_]{0,63}',
                                             raw[1:-1], re.I | re.ASCII)):
                    ambiguous = True
                if section in sections:
                    sections[section] += 1
                continue
            if raw.startswith('['):
                section, ambiguous = None, True
                continue
            if section not in sections or entry['kind'] in ('blank', 'comment'):
                continue
            if entry['kind'] == 'unknown':
                for affected in (('Hint', 'Warning') if section == 'compiler' else ('Stack', 'ImageBase')):
                    issues[affected] = 'notComparedMalformed'
            name, eq, recorded = raw.partition('=')
            key = ({'showhints': 'Hint', 'showwarnings': 'Warning'} if section == 'compiler'
                   else {'minstacksize': 'Min', 'maxstacksize': 'Max', 'imagebase': 'ImageBase'}).get(name.strip().casefold())
            if key is None:
                continue
            recorded = recorded.strip(' \t')
            value = None
            if eq and entry['kind'] == 'setting':
                if key in ('Hint', 'Warning') and recorded in ('0', '1'):
                    value = recorded == '1'
                elif key in ('Min', 'Max') and re.fullmatch(r'[1-9][0-9]{0,9}', recorded):
                    value = recorded
                elif key == 'ImageBase' and re.fullmatch(r'[1-9][0-9]{0,9}', recorded):
                    value = int(recorded)
        if key == 'ImageBase' and value is not None:
            if not (0x10000 <= value <= 0xFFFFFFFF and value % 0x10000 == 0):
                value = None
        records[key].append((entry['line'], value))
    observations = {}
    for key in ('Hint', 'Warning', 'Stack', 'ImageBase'):
        groups = [records['Min'], records['Max']] if ide and key == 'Stack' else [records[key]]
        found = [item for group in groups for item in group]
        value, status = None, None
        owner = 'linker' if key in ('Stack', 'ImageBase') else 'compiler'
        if ambiguous:
            status = 'notComparedAmbiguousSection'
        elif sections[owner] > 1:
            status = 'notComparedDuplicateSection'
        elif key in issues:
            status = issues[key]
        elif any(len(group) > 1 for group in groups):
            status = 'notComparedDuplicate'
        elif any(item[1] is None for item in found):
            status = 'notComparedUnsupportedValue'
        elif any(not group for group in groups):
            status = 'notComparedMissingSetting'
        else:
            value = (_recorded_stack([group[0][1] for group in groups]) if ide and key == 'Stack'
                     else found[0][1])
            if value is None:
                status = 'notComparedUnsupportedValue'
        observations[key] = dict(lines=sorted(item[0] for item in found), value=value, status=status)
    return observations


def _directory_context_issue(text, report):
    """Hold path/define comparisons when the recorded DOF owner is ambiguous."""
    lines = re.split(r'\r\n?|\n', text)
    malformed_lines = {i['line'] for i in report['issues'] if i['code'] in
                       ('malformedSetting', 'invalidIdentifier', 'controlCharacter')}
    section, count = None, 0
    ambiguous = malformed = False
    for entry in report['entries']:
        raw = lines[entry['line'] - 1].strip(' \t')
        if entry['kind'] == 'section':
            header = raw[1:-1].strip()
            normalized = _SECTION_ALIASES.get(header.casefold(), header)
            if (not _IDENTIFIER.fullmatch(normalized) and not re.fullmatch(
                    r'HistoryLists\\[A-Za-z_][A-Za-z0-9_]{0,63}', header, re.I | re.ASCII)):
                ambiguous = True
            section = entry['section'].casefold()
            count += section == 'directories'
        elif raw.startswith('['):
            section, ambiguous = None, True
        elif section == 'directories' and entry['line'] in malformed_lines:
            malformed = True
    return ('notComparedAmbiguousSection' if ambiguous else
            'notComparedDuplicateSection' if count > 1 else
            'notComparedMalformed' if malformed else None)


def compare_configurations(cfg_text, dof_text):
    """Compare recorded text for shared keys, never compiler/IDE semantics.

    None means no file; empty text means a present empty file. Values and paths
    are not returned or expanded. Only whitespace and one enclosing quote pair
    are ignored. Case, list order and macros remain literal text. The caller
    retains the input byte limit used for inventory_config.
    compilerDirectiveComparisons is separate: reviewed A-Z CFG forms and
    their DOF numeric spellings are normalized, never IDE effective settings.
    compilerOptionComparisons separately reports only hints, warnings and a
    validated stack pair; imageBaseComparison compares only explicit numeric
    records. Missing settings never supply defaults or select effective values.
    """
    keys = {'searchpath': 'U', 'includepath': 'I', 'resourcepath': 'R',
            'objpath': 'O', 'conditionals': 'D', 'outputdir': 'E',
            'unitoutputdir': 'N', 'packagedlloutputdir': 'LE',
            'packagedcpoutputdir': 'LN'}
    sources, truncated = [], False
    directory_issue = None
    directive_sources, directive_issue = [], None
    option_sources = []
    for text, ide in ((cfg_text, False), (dof_text, True)):
        items = {}
        sources.append(items)
        if text is None:
            directive_sources.append({})
            option_sources.append({})
            continue
        report = inventory_config(text, ide)
        if ide:
            directory_issue = _directory_context_issue(text, report)
        truncated = truncated or report['truncated']
        directives, issue = _compiler_directive_observations(text, report)
        directive_sources.append(directives)
        directive_issue = directive_issue or issue
        option_sources.append(_compiler_option_observations(text, report))
        lines = re.split(r'\r\n?|\n', text)
        for entry in report['entries']:
            raw = lines[entry['line'] - 1].strip(' \t')
            if not ide and entry.get('option') in keys.values():
                key = entry['option']
                value = raw[len(key) + 1:]
            elif (ide and entry.get('section', '').casefold() == 'directories'
                  and entry.get('key', '').casefold() in keys):
                key = keys[entry['key'].casefold()]
                value = raw.partition('=')[2]
            else:
                continue
            value = value.strip(' \t')
            if len(value) >= 2 and value.startswith('"') and value.endswith('"'):
                value = value[1:-1]
            items.setdefault(key, []).append((entry['line'], value))
    rows = []
    cfg, dof = sources
    for key in sorted(cfg.keys() | dof.keys()):
        left, right = cfg.get(key, []), dof.get(key, [])
        if truncated:
            status = 'notComparedTruncated'
        elif directory_issue:
            status = directory_issue
        elif len(left) > 1 or len(right) > 1:
            status = 'notComparedDuplicate'
        elif not left or not right:
            status = 'oneSourceOnly'
        else:
            status = 'sameRecordedText' if left[0][1] == right[0][1] else 'differentRecordedText'
        rows.append(dict(option=key, cfgLines=[p[0] for p in left],
                         dofLines=[p[0] for p in right], status=status))
    directive_rows = []
    for letter in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ':
        left, right = (source.get(letter, []) for source in directive_sources)
        if truncated:
            status = 'notComparedTruncated'
        elif directive_issue:
            status = directive_issue
        elif len(left) > 1 or len(right) > 1:
            status = 'notComparedDuplicate'
        elif any(value is None for _, value in left + right):
            status = 'notComparedUnsupportedValue'
        elif not left or not right:
            status = 'notComparedMissingSetting'
        else:
            status = 'sameNormalizedValue' if left[0][1] == right[0][1] else 'differentNormalizedValue'
        directive_rows.append(dict(setting=letter, cfgLines=[p[0] for p in left],
                                   dofLines=[p[0] for p in right], status=status))
    option_rows = []
    for setting in ('Hint', 'Warning', 'Stack', 'ImageBase'):
        left, right = (source.get(setting, dict(lines=[], value=None, status='notComparedMissingSetting'))
                       for source in option_sources)
        status = next((candidate for candidate in (
            'notComparedAmbiguousSection', 'notComparedDuplicateSection', 'notComparedMalformed',
            'notComparedDuplicate', 'notComparedUnsupportedValue', 'notComparedMissingSetting')
                       if candidate in (left['status'], right['status'])), None)
        if truncated:
            status = 'notComparedTruncated'
        if status is None:
            status = 'sameNormalizedValue' if left['value'] == right['value'] else 'differentNormalizedValue'
        row = dict(setting=setting, cfgLines=left['lines'], dofLines=right['lines'], status=status)
        if setting == 'ImageBase':
            image_row = dict(**row, effectiveValueChosen=False, precedenceChosen=False)
        else:
            option_rows.append(row)
    return dict(comparisons=rows, cfgPresent=cfg_text is not None,
                dofPresent=dof_text is not None, truncated=truncated, valuesOmitted=True,
                configurationEquivalent=False, executionEnabled=False,
                precedenceChosen=False, comparison='recordedTextOnly',
                compilerDirectiveComparisons=directive_rows, compilerOptionComparisons=option_rows,
                imageBaseComparison=image_row)

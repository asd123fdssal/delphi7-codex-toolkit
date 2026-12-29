"""Read-only D7 project discovery for a trusted, stable, local source tree.

This is a constrained review aid, not a Pascal compiler, sandbox or MCP grant.
Option vocabulary is limited to the reviewed compiler contract. Treat
DOF [Directories]/[Compiler]/[Linker]/[FileVersion] as IDE metadata only. Only prepare_review_manifest reads
the specified compiler and its adjacent dcc32.cfg, if present, for fingerprints.
"""
from hashlib import sha256
from operator import itemgetter
import os
from pathlib import Path
import re

from .d7_paths import ReadBudget, Rejected, check, child, evidence, local


_SEARCH = {'U': 'unit', 'I': 'include', 'R': 'resource', 'O': 'object'}
_DOF = {'searchpath': 'U', 'conditionals': 'D', 'outputdir': 'E',
        'unitoutputdir': 'N', 'packagedlloutputdir': 'LE', 'packagedcpoutputdir': 'LN'}
_COMPILER = frozenset('$' + letter for letter in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ')
_STACK = ('MinStackSize', 'MaxStackSize')
_NAMED_WARNINGS = {'unsafetype': 'UNSAFE_TYPE', 'unsafecode': 'UNSAFE_CODE',
                   'unsafecast': 'UNSAFE_CAST'}
_WARNING_KEYS = tuple('warning:' + name for name in _NAMED_WARNINGS.values())
_DECIMAL = re.compile(r'[1-9][0-9]{0,9}')
_IDENT = re.compile(r'[A-Za-z_][A-Za-z0-9_]{0,63}')
_CODECS = ('ascii', 'cp949', 'utf-8')
_CLAUSES = ('uses', 'contains', 'requires')


def _relative(value):
    # Validate before Path normalization. Exclude drive/UNC/ADS, dot components,
    # macro expansion, alternate command tokens and short-name aliases.
    check(type(value) is str and 0 < len(value) <= 220, 'invalidRelativePath')
    for part in value.replace('/', '\\').split('\\'):
        check(re.fullmatch(r'[A-Za-z0-9_가-힣][A-Za-z0-9_가-힣 .-]*', part)
              and part[-1] not in '. ' and not os.path.isreserved(part), 'invalidRelativePath')
    return Path(value)


def _options(key, values):
    if key == 'BuildMode':
        check(values == ['make'], 'invalidBuildMode')
        return values
    if key == 'DofNamespacePrefix':
        # Preserve the observed empty IDE record; never a compiler argument.
        check(values == [''], 'unsupportedDofSetting')
        return values
    if key == 'DofFormatVersion':
        check(values == ['7.0'], 'unsupportedDofSetting')
        return values
    if key == 'A':
        from .delphi7 import unit_aliases
        return unit_aliases(values)
    if key in ('ApplicationType', 'ImageBase'):
        check(type(values) is list and len(values) == 1 and type(values[0]) is str,
              'invalidCompilerOption')
        check(values[0] in ('-CG', '-CC', '-cg') if key == 'ApplicationType' else
              re.fullmatch(r'-K\$[0-9A-Fa-f]{1,8}', values[0]), 'invalidCompilerOption')
        from .delphi7 import compiler_options
        return compiler_options(values)
    if key in ('H', 'W') or key in _WARNING_KEYS:
        from .delphi7 import compiler_options
        return compiler_options(values)
    if key in _STACK:
        check(len(values) == 1 and _DECIMAL.fullmatch(values[0]), 'unsupportedDofSetting')
        return values
    if key in _COMPILER:
        from .delphi7 import compiler_directives
        return compiler_directives(values)
    check(type(values) is list and 1 <= len(values) <= 32
          and all(type(v) is str for v in values), 'invalidOptionList')
    if key == 'D':
        check(all(_IDENT.fullmatch(v) for v in values), 'invalidDefinition')
    else:
        if key not in _SEARCH:
            check(len(values) == 1, 'multipleOutputDirectories')
        values = [str(_relative(v)) for v in values]
    check(len({v.casefold() for v in values}) == len(values), 'duplicateOptionValue')
    return values


class ConfigRejected(Rejected):
    """Fixed rejection code plus a location, never configuration contents."""

    def __init__(self, code, line, *, file=None):
        super().__init__(code)
        self.line = line
        self.file = file


def configuration_support(text, ide=False):
    """Bounded diagnostic view of the strict grammar, never execution input.

    Independent line checks expose later blockers without removing or accepting
    any input. Whole-file validation retains ordering and duplicate checks.
    """
    from .d7_config_inventory import inventory_config

    inventory = inventory_config(text, ide)
    lines = re.split(r'\r\n?|\n', text)
    result = dict(groups=[], firstRejection=None, truncated=inventory['truncated'],
                  wholeFileStatus='notCheckedTruncated', valuesOmitted=True,
                  lineChecksAreIndependent=True, executionEnabled=False,
                  approvalGranted=False, configurationEquivalent=False,
                  precedenceChosen=False, inputModified=False,
                  analysisCanContinue=True,
                  analysisStatus='partial' if inventory['truncated'] else 'inventoryComplete')
    if not inventory['truncated']:
        try:
            _parse_config(text, ide)
            result['wholeFileStatus'] = 'grammarRecognizedOnly'
        except ConfigRejected as exc:
            result['wholeFileStatus'] = 'rejected'
            result['firstRejection'] = dict(line=exc.line, code=str(exc))
    groups = {}
    section = None
    section_supported = False
    # Recorded D7 IDE key names only, not a mapping to compiler switches.
    diagnostic_names = set(('ShowHints ShowWarnings SymbolDeprecated SymbolLibrary SymbolPlatform '
        'UnitLibrary UnitPlatform UnitDeprecated HResultCompat HidingMember HiddenVirtual Garbage '
        'BoundsError ZeroNilCompat StringConstTruncated ForLoopVarVarPar TypedConstVarPar '
        'AsgToTypedConst CaseLabelRange ForVariable ConstructingAbstract ComparisonFalse '
        'ComparisonTrue ComparingSignedUnsigned CombiningSignedUnsigned UnsupportedConstruct '
        'FileOpen FileOpenUnitSrc BadGlobalSymbol DuplicateConstructorDestructor InvalidDirective '
        'PackageNoLink PackageThreadVar ImplicitImport HPPEMITIgnored NoRetVal UseBeforeDef '
        'ForLoopVarUndef UnitNameMismatch NoCFGFileFound MessageDirective ImplicitVariants '
        'UnicodeToLocale LocaleToUnicode ImagebaseMultiple SuspiciousTypecast PrivatePropAccessor '
        'UnsafeType UnsafeCode UnsafeCast').casefold().split())
    actions = {
        'applicationType': 'Review source APPTYPE and recorded CFG/DOF values together; no precedence is inferred.',
        'compilerSettings': 'Provide evidence for unsupported compiler settings; do not drop them to prepare a build.',
        'diagnostics': 'Review global and named warning settings together, including ordering.',
        'linkerAndOutputs': 'Review image/map/stack and all output effects before proposing compiler arguments.',
        'buildMode': 'Make preparation requires a fresh stage without compiled project inputs; host CFG/RTL behavior still requires review.',
        'paths': 'Review explicit relative search/output paths and preserve empty or external settings for review.',
        'packages': 'Review package use and dependency selection; presence is not resolution.',
        'ideMetadata': 'Keep IDE-only metadata separate from compiler arguments.',
        'runtimeDebug': 'Preserve launch/debug settings for inspection; never execute or apply them.',
        'unknown': 'Review the original numbered line; unsupported content is not skipped by build preparation.',
    }
    for entry in inventory['entries']:
        number = entry['line']
        raw = lines[number - 1].strip(' \t')
        if not raw:
            continue
        if ide and raw.startswith('['):
            section = raw
            try:
                _parse_config(section, True)
                section_supported = True
            except ConfigRejected:
                section_supported = False
        name = entry.get('key', '').casefold()
        owner = entry.get('section', '').casefold()
        kind = entry['kind']
        if not ide:
            family = ('applicationType' if raw in ('-CG', '-CC', '-cg') else
                      'buildMode' if raw == '-M' else
                      'diagnostics' if kind in ('hint', 'warning') else
                      'linkerAndOutputs' if kind in ('imageBase', 'stackSize') else
                      'paths' if kind in ('searchPath', 'output') else
                      'compilerSettings' if kind in ('directive', 'define', 'alias') else 'unknown')
        else:
            family = ('applicationType' if owner == 'linker' and name == 'consoleapp' else
                      'diagnostics' if owner == 'compiler' and name in diagnostic_names else
                      'compilerSettings' if owner == 'compiler' else
                      'linkerAndOutputs' if owner == 'linker' else
                      'packages' if owner == 'directories' and name in ('packages', 'usepackages') else
                      'paths' if owner == 'directories' else
                      'runtimeDebug' if entry.get('classification') == 'runtimeDebug' else
                      'packages' if owner in ('packages', 'includedpackages', 'excludedpackages') else
                      'unknown' if 'unsupported' in entry.get('categories', []) else 'ideMetadata')
        status, reason = 'lineGrammarRecognized', None
        if ide and not raw.startswith('[') and not section_supported:
            status, reason = 'contextRequired', 'unsupportedOrMissingSection'
        else:
            sample = section + '\n' + raw if ide and not raw.startswith('[') else raw
            try:
                _parse_config(sample, ide)
            except ConfigRejected as exc:
                reason = str(exc)
                status = 'contextRequired' if reason == 'incompleteStackSetting' else 'reviewRequired'
        group = groups.setdefault(family, dict(group=family, lines=[], action=actions[family]))
        row = dict(line=number, status=status,
                   classification=entry.get('classification', 'unsupported'),
                   categories=entry.get('categories', ['unsupported']),
                   inspectionRecognized=entry.get('recognizedForInspection', False))
        if reason:
            row['code'] = reason
        group['lines'].append(row)
    result['groups'] = [groups[key] for key in sorted(groups)]
    return result


def _parse_config(text, ide):
    # Preserve the exact line where the strict configuration grammar rejects input.
    lines = re.split(r'\r\n?|\n', text)
    current = 0

    def located_lines():
        nonlocal current
        for current, raw in enumerate(lines, 1):
            yield current, raw

    try:
        return _parse_config_lines(located_lines(), ide)
    except ConfigRejected:
        raise
    except Rejected as exc:
        raise ConfigRejected(str(exc), current or 1) from None


def _parse_config_lines(lines, ide):
    result = {}
    section = None
    sections = set()
    for line_no, raw in lines:
        line = raw.strip(' \t')
        if not line:
            continue
        if ide:
            if line.startswith('['):
                header = line.casefold()
                check(header in ('[directories]', '[compiler]', '[linker]', '[fileversion]'),
                      'unsupportedDofSetting')
                check(header not in sections, 'duplicateDofSection')
                sections.add(header)
                section = header
                continue
            name, eq, value = line.partition('=')
            check(section and eq, 'unsupportedDofSetting')
            value = value.strip()
            if section == '[compiler]' and name.strip().casefold() == 'unitaliases':
                key = 'A'
            elif section == '[compiler]' and name.strip().casefold() == 'namespaceprefix':
                key = 'DofNamespacePrefix'
            elif section == '[compiler]' and name.strip().casefold() in _NAMED_WARNINGS:
                warning = _NAMED_WARNINGS[name.strip().casefold()]
                key = 'warning:' + warning
                check(value in ('0', '1'), 'unsupportedDofSetting')
                value = '-w' + ('+' if value == '1' else '-') + warning
            elif section == '[compiler]' and name.strip().casefold() in ('showhints', 'showwarnings'):
                key = 'H' if name.strip().casefold() == 'showhints' else 'W'
                check(value in ('0', '1'), 'unsupportedDofSetting')
                value = '-' + key + ('+' if value == '1' else '-')
            elif section == '[compiler]':
                letter = name.strip().upper()
                key = '$' + letter
                check(key in _COMPILER, 'unsupportedDofSetting')
                if letter in ('Y', 'Z'):
                    check(value == '1', 'unverifiedDofEncoding')
                    value = '-$YD' if letter == 'Y' else '-$Z1'
                else:
                    check(value in (('1', '2', '4', '8') if letter == 'A' else ('0', '1')),
                          'unsupportedDofSetting')
                    value = '-$' + letter + (value if letter == 'A' else '+' if value == '1' else '-')
            elif section == '[linker]':
                key = {'minstacksize': _STACK[0], 'maxstacksize': _STACK[1]}.get(name.strip().casefold())
                check(key, 'unsupportedDofSetting')
            elif section == '[fileversion]':
                check(name.strip().casefold() == 'version', 'unsupportedDofSetting')
                key = 'DofFormatVersion'
            else:
                key = _DOF.get(name.strip().casefold())
                check(key, 'unsupportedDofSetting')
        else:
            # One attached argument per line. Reject arbitrary compiler switches,
            # response files, package settings and combined switches.
            stack = re.fullmatch(r'-\$M([1-9][0-9]{0,9}),([1-9][0-9]{0,9})', line)
            if stack:
                check(not any(key in result for key in _STACK), 'duplicateConfigOption')
                for key, value in zip(_STACK, stack.groups()):
                    result[key] = dict(line=line_no, values=[value])
                continue
            if line.startswith('-A'):
                key, value = 'A', line[2:]
            elif line == '-M':
                key, value = 'BuildMode', 'make'
            elif line in ('-CG', '-CC', '-cg'):
                key, value = 'ApplicationType', line
            elif line.startswith('-K$'):
                check(re.fullmatch(r'-K\$[0-9A-Fa-f]{1,8}', line), 'unsupportedCfgOption')
                key, value = 'ImageBase', line
            elif warning := re.fullmatch(r'-w[+-](UNSAFE_(?:TYPE|CODE|CAST))', line):
                key, value = 'warning:' + warning[1], line
            elif re.fullmatch(r'-[HW][+-]', line):
                key, value = line[1], line
            elif line.startswith('-$'):
                check(re.fullmatch(r'-\$(A[1248]|[B-X][+-]|Y[D+-]|Z[124])', line), 'unsupportedCfgOption')
                key, value = '$' + line[2], line
            else:
                match = re.fullmatch(r'-(LE|LN|[UIRODEN])(.+)', line)
                check(match, 'unsupportedCfgOption')
                key, value = match.groups()
                if value.startswith('"') and value.endswith('"') and key != 'D':
                    value = value[1:-1]
                else:
                    check(not re.search(r'\s', value), 'invalidCfgArgument')
        check(key not in result, 'duplicateConfigOption')
        if key == 'A' and value.endswith(';'):
            value = value[:-1]
        result[key] = dict(line=line_no, values=_options(key, value.split(';')))
    check(not ide or section, 'missingDofSection')
    if not ide and 'W' in result:
        warning_line = result['W']['line']
        if any(result[key]['line'] < warning_line for key in _WARNING_KEYS if key in result):
            raise ConfigRejected('warningOrderRequiresReview', warning_line)
    stack_rows = [result[key] for key in _STACK if key in result]
    if stack_rows:
        line = max(row['line'] for row in stack_rows)
        if len(stack_rows) != 2:
            raise ConfigRejected('incompleteStackSetting', line)
        try:
            _selected_compiler_options({key: result[key]['values'] for key in _STACK})
        except Rejected as exc:
            raise ConfigRejected(str(exc), line) from None
    return result


def _selected_compiler_options(values):
    from .delphi7 import compiler_options
    tokens = [value for key in ('ApplicationType', 'ImageBase', 'H', 'W', *_WARNING_KEYS)
              for value in values.get(key, [])]
    if any(key in values for key in _STACK):
        check(all(key in values for key in _STACK), 'incompleteStackSetting')
        tokens.append('-$M' + ','.join(values[key][0] for key in _STACK))
    return compiler_options(tokens)


def _merge(cfg, dof, search, defines, *, cfg_file=None, dof_file=None):
    check(type(search) is dict and search.keys() <= set(_SEARCH.values()), 'invalidSearch')
    host = {k: search[v] for k, v in _SEARCH.items() if v in search}
    if defines is not None:
        host['D'] = defines
    selected = {key: item['values'] for key, item in cfg.items()}
    for key, values in host.items():
        if values != []:
            host[key] = values = _options(key, values)
        if key in selected and not _same(selected[key], values):
            raise ConfigRejected('conflictingHostOption', cfg[key]['line'], file=cfg_file)
        selected[key] = values
    for key, item in dof.items():
        # IDE-only options are reported, never promoted to compiler arguments.
        if key in selected and not _same(selected[key], item['values']):
            raise ConfigRejected('conflictingIdeSetting', item['line'], file=dof_file)
    return dict(projectCfg=cfg, ideDof=dof, host=host,
                source={key: 'host' if key in host else 'projectCfg' for key in selected},
                ideOnly=sorted(set(dof) - selected.keys()),
                outputRedirects={k: dict(requested=v[0], proposed='workRoot/out')
                                 for k, v in selected.items() if k in ('E', 'N', 'LE', 'LN')},
                implicitCompilerConfig='unverified', dofApplied=False), selected


def _same(left, right):
    return [s.casefold() for s in left] == [s.casefold() for s in right]


class _TextBudget(ReadBudget):
    """Obtain the parsing bytes from the same verified handle as their pin."""
    total = 16 << 20

    def hash(self, stream, size):
        check(size <= 1 << 20 and size <= self.remaining, 'textReadLimit')
        self.remaining -= size
        self.raw = stream.read(size + 1)
        check(len(self.raw) == size, 'fileChanged')
        return sha256(self.raw).hexdigest()


def _decode(raw, codec):
    check(not raw.startswith((b'\xef\xbb\xbf', b'\xff\xfe', b'\xfe\xff')), 'unsupportedBom')
    try:
        text = raw.decode(codec, 'strict')
        check(text.encode(codec, 'strict') == raw, 'nonRoundTripText')
    except UnicodeError:
        raise Rejected('textCodecMismatch') from None
    check(not re.search(r'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f-\x9f\u2028\u2029\ufeff]', text),
          'unexpectedTextControl')
    return text


def _conditional_tokens(text, defined):
    # Only command-line assertions establish a symbol's value. An absent
    # symbol might be predefined by DCC or the installed CFG. Do not infer false.
    # Each include must balance its own directives. DEFINE/UNDEF are unsupported.
    stack = []
    active = True
    for tag, value in _lex(text):
        if tag == 'directive':
            test = re.fullmatch(r'(IFDEF|IFNDEF)[ \t]+([A-Za-z_][A-Za-z_0-9]{0,63})',
                                value, re.I | re.ASCII)
            if test:
                check(len(stack) < 32, 'conditionalDepthLimit')
                if active:
                    check(test[2].lower() in defined, 'unknownCondition')
                stack.append((active, False))
                active = active and test[1].upper() == 'IFDEF'
                continue
            if value.upper() == 'ELSE':
                check(stack and not stack[-1][1], 'unmatchedElse')
                outer, _ = stack[-1]
                active = outer and not active
                stack[-1] = (outer, True)
                continue
            if value.upper() == 'ENDIF':
                check(stack, 'unmatchedEndif')
                active, _ = stack.pop()
                continue
            check(re.match(r'(I|INCLUDE|R|RESOURCE|L|LINK|APPTYPE)[ \t]', value, re.I | re.ASCII),
                  'unsupportedDirective')
        if active:
            yield tag, value
    check(not stack, 'unterminatedCondition')


def _lex(text):
    """Recognize comments, strings with doubled quotes and directive delimiters."""
    i = 0
    while i < len(text):
        if text[i] in ' \r\n\t':
            i += 1
        elif text.startswith('//', i):
            i = re.compile(r'//[^\r\n]*').match(text, i).end()
        elif text[i] == '{' or text.startswith('(*', i):
            opening, closing = ('{', '}') if text[i] == '{' else ('(*', '*)')
            start = i + len(opening)
            end = text.find(closing, start)
            check(end >= 0, 'unterminatedComment')
            body = text[start:end]
            check('{' not in body and '(*' not in body, 'ambiguousComment')
            if body.startswith('$'):
                yield 'directive', body[1:].strip(' \t')
            else:
                check(not body.lstrip().startswith('$'), 'ambiguousDirective')
            i = end + len(closing)
        elif text[i] == "'":
            match = re.compile(r"'(?:''|[^'\r\n])*'").match(text, i)
            check(match, 'unterminatedString')
            yield 'string', match.group()[1:-1].replace("''", "'")
            i = match.end()
        else:
            match = re.compile('[A-Za-z0-9_]+').match(text, i)
            if match:
                yield 'word', match.group()
                i = match.end()
            else:
                check(text[i].isascii() and text[i] != '}' and not text.startswith('*)', i),
                      'ambiguousSourceToken')
                yield 'symbol', text[i]
                i += 1


class _Project:
    def __init__(self, root, codecs):
        self.root = local(root)
        self.codecs = {}
        check(type(codecs) is dict and len(codecs) <= 512, 'invalidCodecMap')
        for name, codec in codecs.items():
            path = _relative(name)
            check(codec in _CODECS and path not in self.codecs, 'invalidCodec')
            self.codecs[path] = codec
        self.directories, self.pins, self.texts, self.decoding = {}, {}, {}, {}
        self.text_budget, self.data_budget = _TextBudget(), ReadBudget()
        self.files, self.units, self.active, self.edges = {}, {}, set(), []
        self.remaining_names, self.remaining_tokens = 16384, 200000
        self.expanded_remaining = 16 << 20

    def find(self, path):
        """Case-insensitive lookup without passing guessed spellings to evidence()."""
        folder = Path()
        for part in path.parts:
            if folder not in self.directories:
                directory = self.root if folder == Path() else child(self.root, str(folder))
                evidence(directory, True)
                names = {}
                for item in directory.iterdir():
                    self.remaining_names -= 1
                    check(self.remaining_names >= 0, 'directoryScanLimit')
                    key = item.name.casefold()
                    check(key not in names, 'ambiguousPathCase')
                    names[key] = item.name
                self.directories[folder] = names
            spelling = self.directories[folder].get(part.casefold())
            if spelling is None:
                return None
            folder /= spelling
        child(self.root, str(folder))
        return folder

    def read(self, path, *, metadata=False, binary=False):
        if path not in self.pins:
            check(len(self.pins) < 512, 'projectFileLimit')
            budget = self.data_budget if binary else self.text_budget
            info = evidence(child(self.root, str(path)), budget=budget)
            self.pins[path] = {k: info[k] for k in ('path', 'length', 'sha256')}
            if not metadata:
                self.files[path] = str(path)
            if not binary:
                codec = self.codecs.get(path, 'ascii')
                self.texts[path] = _decode(budget.raw, codec)
                self.decoding[str(path)] = codec
        return self.texts.get(path)

    def configure(self, entry, search, defines):
        check(self.find(Path('dcc32.cfg')) is None, 'localCompilerCfgUnsupported')
        parsed = []
        config_files = []
        for ext in ('.cfg', '.dof'):
            path = self.find(entry.with_suffix(ext))
            config_files.append(str(path) if path else None)
            try:
                parsed.append(_parse_config(self.read(path, metadata=True), ext == '.dof') if path else {})
            except ConfigRejected as exc:
                exc.file = str(path)
                raise
        config, values = _merge(*parsed, search, defines,
                               cfg_file=config_files[0], dof_file=config_files[1])
        self.compiler_directives = [value for key in sorted(_COMPILER) for value in values.get(key, [])]
        self.compiler_options = _selected_compiler_options(values)
        self.build_mode = values.get('BuildMode', [None])[0]
        check(entry.suffix.lower() == '.dpr' or not any(
            t in ('-CG', '-CC', '-cg') or t.startswith('-K$') for t in self.compiler_options),
            'applicationImageOptionsRequireProgram')
        target = values.get('ApplicationType', [])
        self.application_type = ('CONSOLE' if target[0] == '-CC' else 'GUI') if target else None
        self.source_application_type = None
        self.unit_aliases = values.get('A', [])
        self.aliases = {source.casefold(): target for source, target in
                        (token.split('=') for token in self.unit_aliases)}
        self.search = {kind: [] for kind in _SEARCH.values()}
        for key, kind in _SEARCH.items():
            for value in values.get(key, []):
                folder = self.find(Path(value))
                check(folder, 'missingSearchFolder')
                evidence(child(self.root, str(folder)), True)
                self.search[kind].append(str(folder))
        # The reviewed host supplies these external dependencies. A matching
        # local candidate changes selection and cannot be projected silently.
        for folder in [Path(), *map(Path, self.search['unit'])]:
            for leaf in ('System.pas', 'System.dcu', 'SysInit.pas', 'SysInit.dcu', 'rtl.dcp'):
                check(not self.find(folder / leaf), 'competingRtlInput')
        self.defined = {symbol.lower() for symbol in values.get('D', [])}
        return config, values.get('D', [])

    def resolve(self, owner, kind, name, *, explicit=False):
        target = _relative(name)
        folders = {Path(), owner.parent, *map(Path, self.search[kind])}
        candidates = {p for folder in folders if (p := self.find(folder / target))}
        if kind == 'unit':
            for folder in folders | {target.parent}:
                check(not self.find(folder / target.with_suffix('.dcu').name), 'competingDcu')
                if other := self.find(folder / target.name):
                    candidates.add(other)
        check(candidates, 'missingDependency')
        check(len(candidates) == 1, 'ambiguousDependency')
        path = candidates.pop()
        check(not explicit or path == target, 'explicitUnitMismatch')
        check(len(self.edges) < 2048, 'dependencyLimit')
        self.edges.append(dict(owner=str(owner), kind=kind, file=str(path)))
        return path

    def tokens(self, path, source):
        check(path not in self.active, 'dependencyCycle')
        check(len(self.active) < 40, 'dependencyDepthLimit')
        self.active.add(path)
        text = self.read(path)
        self.expanded_remaining -= self.pins[path]['length']
        check(self.expanded_remaining >= 0, 'expandedSourceLimit')
        for tag, value in _conditional_tokens(text, self.defined):
            self.remaining_tokens -= 1
            check(self.remaining_tokens >= 0, 'tokenLimit')
            if tag != 'directive':
                yield tag, value
                continue
            app = re.fullmatch(r'APPTYPE[ \t]+(CONSOLE|GUI)', value, re.I | re.ASCII)
            if app and source.suffix.lower() == '.dpr':
                check(self.source_application_type is None, 'duplicateSourceApplicationType')
                check(self.application_type is None or self.application_type == app[1].upper(),
                      'conflictingSourceApplicationType')
                self.source_application_type = app[1].upper()
                continue
            match = re.fullmatch(r'(I|INCLUDE|R|RESOURCE|L|LINK)[ \t]+(.+)', value, re.I | re.ASCII)
            check(match, 'unsupportedDirective')
            key, name = match.groups()
            if name.startswith("'") and name.endswith("'"):
                name = name[1:-1]
            else:
                check(not re.search(r'\s', name), 'ambiguousDirectivePath')
            if name.lower() in ('*.dfm', '*.res'):
                check(path == source, 'ambiguousIncludeWildcard')
                name = source.stem + name[1:]
            kind, suffixes = {'I': ('include', ('.inc',)), 'R': ('resource', ('.dfm', '.res')),
                              'L': ('object', ('.obj',))}[key[0].upper()]
            check(Path(name).suffix.lower() in suffixes, 'unsupportedDirectiveFile')
            dep = self.resolve(path, kind, name)
            if kind == 'include':
                yield from self.tokens(dep, source)
            else:
                self.read(dep, binary=True)
        self.active.remove(path)

    def visit(self, path, header):
        check(path not in self.active, 'dependencyCycle')
        tokens = iter(self.tokens(path, path))
        def take():
            item = next(tokens, None)
            check(item, 'unfinishedSource')
            return item

        tag, word = take()
        check(tag == 'word' and word.casefold() == header, 'wrongSourceKind')
        tag, name = take()
        check(tag == 'word' and _IDENT.fullmatch(name) and name.casefold() == path.stem.casefold()
              and take() == ('symbol', ';'), 'sourceNameMismatch')
        for tag, value in tokens:
            if tag != 'word' or value.lower() not in _CLAUSES:
                continue
            clause = value.lower()
            check((clause == 'uses') == (header != 'package'), 'unexpectedClause')
            seen = set()
            effective_seen = set()
            while True:
                tag, name = take()
                check(tag == 'word' and _IDENT.fullmatch(name) and name.lower() not in seen,
                      'invalidDependencyName')
                seen.add(name.lower())
                sep = take()
                if clause == 'requires':
                    check(name.lower() == 'rtl', 'externalPackageUnsupported')
                    check(len(self.edges) < 2048, 'dependencyLimit')
                    self.edges.append(dict(owner=str(path), kind='requires', hostPin='rtl.dcp'))
                else:
                    check(name.lower() not in ('system', 'sysinit'), 'competingRtlInput')
                    explicit = sep[0] == 'word' and sep[1].lower() == 'in'
                    alias = self.aliases.get(name.casefold())
                    if alias:
                        check(clause != 'contains', 'aliasContainsUnsupported')
                        check(not explicit, 'aliasExplicitUnitUnsupported')
                    effective = alias or name
                    check(effective.casefold() not in effective_seen, 'invalidDependencyName')
                    effective_seen.add(effective.casefold())
                    target = effective + '.pas'
                    if explicit:
                        tag, target = take()
                        check(tag == 'string' and Path(target).name.lower() == name.lower() + '.pas',
                              'invalidExplicitUnit')
                        sep = take()
                    dep = self.resolve(path, 'unit', target, explicit=explicit)
                    if alias:
                        self.edges[-1].update(aliasSource=name, aliasTarget=alias)
                    check(dep not in self.active, 'dependencyCycle')
                    previous = self.units.get(effective.casefold())
                    check(not previous or previous == dep, 'ambiguousUnitName')
                    if not previous:
                        self.units[effective.casefold()] = dep
                        self.visit(dep, 'unit')
                if sep == ('symbol', ';'):
                    break
                check(sep == ('symbol', ','), 'malformedDependencyList')


def discover(project_root, entry, *, codecs=None, search=None, defines=None):
    """Return pending v1 request fields and project pins, never a runnable profile.

    Text defaults to ASCII. Supply confirmed per-file codecs by relative path.
    Search and defines are optional host assertions, never conflict overrides.
    A caller must separately pin/revalidate compiler, global CFG, RTL and roots,
    review implicit dependencies, and handle local CFG/DOF before any live use.
    """
    try:
        project = _Project(project_root, {} if codecs is None else codecs)
        name = _relative(entry)
        check(len(name.parts) == 1 and name.suffix.lower() in ('.dpr', '.dpk'), 'invalidEntry')
        path = project.find(name)
        check(path, 'missingEntry')
        config, definitions = project.configure(path, {} if search is None else search, defines)
        package = path.suffix.lower() == '.dpk'
        project.visit(path, 'package' if package else 'program')
        check(project.codecs.keys() <= project.texts.keys(), 'unusedCodec')
        expected = [path.stem + ext for ext in (('.bpl', '.dcp', '.dcu') if package else ('.exe',))]
        expected += [p.stem + '.dcu' for p in project.units.values()]
        check(len(expected) <= 256 and len(set(x.lower() for x in expected)) == len(expected),
              'invalidExpectedOutputs')
        for folders in project.search.values():
            for folder in folders:
                check(any(p.is_relative_to(folder) for p in project.files), 'unpopulatedSearchDirectory')
        result = dict(state='pendingReview', executionEnabled=False, dependencyClosureVerified=False,
                    configurationEquivalent=False, projectRoot=project_root, entry=str(path),
                    files=list(project.files.values()), search=project.search, defines=definitions,
                    expected=expected, pins=list(project.pins.values()), configuration=config,
                    unresolvedPackages=['rtl'] if any(e['kind'] == 'requires' for e in project.edges) else [],
                    codecs=project.decoding, dependencies=project.edges)
        if project.compiler_directives:
            result['compilerDirectives'] = project.compiler_directives
        if project.compiler_options:
            result['compilerOptions'] = project.compiler_options
        if project.build_mode is not None:
            result['buildMode'] = project.build_mode
        if project.unit_aliases:
            result['unitAliases'] = project.unit_aliases
        return result
    except OSError:
        raise Rejected('inputInspectionFailed') from None


def prepare_review_manifest(project_root, entry, *, compiler_root, dcc32, work_root,
                            timeout_seconds, codecs, search, defines):
    """Inspect caller-specified roots and return a review draft, never a host grant.

    Pass {} for ASCII-only inputs and None for search/defines to use project
    proposals without host assertions. The request points to the original tree.
    If projectionRequired, review and separately pin a config-free byte copy
    before submitting anything to the host. This function creates no files.
    """
    from . import delphi7 as plans

    review = discover(project_root, entry, codecs=codecs, search=search, defines=defines)
    fields = ('projectRoot', 'entry', 'files', 'expected', 'search', 'defines')
    request = {key: review.pop(key) for key in fields}
    if 'compilerDirectives' in review:
        request['compilerDirectives'] = review.pop('compilerDirectives')
    if 'compilerOptions' in review:
        request['compilerOptions'] = review.pop('compilerOptions')
    if 'buildMode' in review:
        request['buildMode'] = review.pop('buildMode')
    if 'unitAliases' in review:
        request['unitAliases'] = review.pop('unitAliases')
    request.update(schemaVersion=plans.VERSION, compilerRoot=compiler_root, dcc32=dcc32,
                   workRoot=work_root, timeoutSeconds=timeout_seconds)
    try:
        plan = plans.snapshot(request)
    except OSError:
        raise Rejected('reviewInspectionFailed') from None

    # Snapshot reads the files again. Do not combine old dependency decisions
    # with changed source bytes, or with a new, removed or changed local CFG/DOF.
    compiler_cfg, *local_cfg = plan['configCandidates']
    configs = [item for item in local_cfg if not item.get('absent')]

    def pin(item):
        return {key: item[key] for key in ('path', 'length', 'sha256')}

    observed = [pin(item) for item in plan['inputs'] + configs]
    by_path = itemgetter('path')
    check(sorted(review['pins'], key=by_path) == sorted(observed, key=by_path),
          'reviewInputsChanged')
    review['pins'].append(pin(plan['compiler']))
    if not compiler_cfg.get('absent'):
        review['pins'].append(pin(compiler_cfg))
    review.update(schemaVersion='d7.project-review.v1', approvalGranted=False, request=request,
                  projectionRequired=bool(configs), projectConfigs=[item['path'] for item in configs],
                  compilerConfig=compiler_cfg, limitations=plan['limitations'],
                  hostReviewRequired=['rtlRoot', 'systemRoot', 'DCC70.DLL', 'System.dcu',
                                      'SysInit.dcu', 'rtl.dcp'])
    return review

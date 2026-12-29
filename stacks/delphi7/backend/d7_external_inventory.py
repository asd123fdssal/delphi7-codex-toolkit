"""Explicit pinned external files for inspection; no enumeration or source parsing.

A registration is a caller assertion, not authenticated vendor provenance or
evidence of the file a compiler would select. No execution fields are accepted.
"""
from pathlib import Path
import re

from .d7_paths import ReadBudget, Rejected, check, child, evidence, local
from .d7_project_inputs import _relative, _IDENT

_BASIS = 'callerDeclaredProvenanceAndPinnedBytesOnly'
_FAMILIES = {'rtl': 'verifiedRTL', 'vcl': 'verifiedVCL',
             'declaredExternal': 'declaredExternal', 'thirdParty': 'thirdParty'}
_KINDS = {'.pas': 'unit', '.dcu': 'unit', '.dcp': 'package', '.bpl': 'package'}


class ExternalInventory:
    """Validate the entire registration before reading any registered file."""
    def __init__(self, request, project_root):
        self.rows, self.roots = [], []
        self.report = dict(supplied=request is not None, state='notSupplied', libraries=[],
                           files=[], pins=[], issues=[], directoryEnumeration=False,
                           sourceContentsParsed=False, provenanceAuthenticated=False,
                           compilerSelectionVerified=False, verificationBasis=_BASIS)
        if request is None:
            return
        try:
            registrations = self._validate(request, project_root)
        except Rejected as exc:
            self.report.update(state='registrationRejected', issues=[dict(code=str(exc))])
            return
        budget = ReadBudget()
        for library, files in registrations:
            record = dict(id=library['id'], root=library['root'], family=library['family'],
                          provenance=library.get('provenance'), provenanceAuthenticated=False,
                          verificationBasis=_BASIS, state='notVerified')
            self.report['libraries'].append(record)
            try:
                root = local(library['root'])
                root_pin = evidence(root, True)
                rows = []
                for item in files:
                    info = evidence(child(root, item['path']), budget=budget)
                    check(info['length'] == item['length'] and info['sha256'] == item['sha256'],
                          'externalPinMismatch')
                    rows.append(dict(library=library['id'], relative=item['path'],
                        name=item['unit'], kind=_KINDS[Path(item['path']).suffix.lower()],
                        family=library['family'], classification=_FAMILIES[library['family']],
                        pin=info, bytesVerified=True, selectionVerified=False,
                        compilerSelectionVerified=False, provenanceAuthenticated=False,
                        verificationBasis=_BASIS))
                # A mismatch cannot publish a verified prefix of a library.
                self.roots.append(root_pin)
                self.rows.extend(rows)
                record['state'] = 'registeredBytesVerified'
            except (Rejected, OSError) as exc:
                record['state'] = 'verificationFailed'
                code = str(exc) if isinstance(exc, Rejected) else 'externalReadFailed'
                self.report['issues'].append(dict(library=library['id'], code=code))
        self.report['state'] = 'partial' if self.report['issues'] else 'registeredBytesVerified'
        self.report['files'] = [dict(row) for row in self.rows]
        self.report['pins'] = [row['pin'] for row in self.rows]

    @staticmethod
    def _validate(request, project_root):
        check(type(request) is dict and set(request) == {'schemaVersion', 'libraries'}
              and type(request['schemaVersion']) is int and request['schemaVersion'] == 1,
              'invalidExternalInventory')
        libraries = request['libraries']
        check(type(libraries) is list and 0 < len(libraries) <= 32, 'externalInventoryLimit')
        identifiers, paths, total, result = set(), set(), 0, []
        for lib in libraries:
            check(type(lib) is dict and set(lib) in (
                {'id', 'root', 'family', 'files'}, {'id', 'root', 'family', 'files', 'provenance'}),
                'invalidExternalLibrary')
            check(type(lib['id']) is str and _IDENT.fullmatch(lib['id'])
                  and lib['id'].casefold() not in identifiers, 'invalidExternalLibraryId')
            identifiers.add(lib['id'].casefold())
            check(type(lib['family']) is str and lib['family'] in _FAMILIES,
                  'invalidExternalFamily')
            root = local(lib['root'])
            check(root != project_root and root not in project_root.parents
                  and project_root not in root.parents, 'externalRootOverlapsProject')
            if lib['family'] in ('rtl', 'vcl') or 'provenance' in lib:
                p = lib.get('provenance')
                check(type(p) is dict and set(p) == {'product', 'version', 'reviewId'}
                      and p['product'] == 'Delphi' and p['version'] in ('7', '7.0', '7.1')
                      and type(p['reviewId']) is str and _IDENT.fullmatch(p['reviewId']),
                      'externalDelphiProvenanceRequired')
            files = lib['files']
            check(type(files) is list and 0 < len(files) <= 256, 'externalInventoryLimit')
            total += len(files)
            check(total <= 512, 'externalInventoryLimit')
            for item in files:
                check(type(item) is dict and set(item) == {'path', 'unit', 'length', 'sha256'},
                      'invalidExternalFile')
                relative = _relative(item['path'])
                check(relative.suffix.lower() in _KINDS and type(item['unit']) is str
                      and _IDENT.fullmatch(item['unit']) and relative.stem.casefold() == item['unit'].casefold(),
                      'invalidExternalUnit')
                key = str(child(root, str(relative))).casefold()
                check(key not in paths, 'duplicateExternalFile')
                paths.add(key)
                check(type(item['length']) is int and 0 <= item['length'] <= ReadBudget.per_file
                      and type(item['sha256']) is str and re.fullmatch('[0-9a-f]{64}', item['sha256']),
                      'invalidExternalPin')
            result.append((lib, files))
        return result

    def candidates(self, kind, name):
        return [dict(row) for row in self.rows
                if row['kind'] == kind and row['name'].casefold() == name.casefold()]

    def revalidate(self):
        budget = ReadBudget()
        for pin in self.roots:
            check(evidence(Path(pin['path']), True) == pin, 'externalInventoryChanged')
        for row in self.rows:
            check(evidence(Path(row['pin']['path']), budget=budget) == row['pin'],
                  'externalInventoryChanged')

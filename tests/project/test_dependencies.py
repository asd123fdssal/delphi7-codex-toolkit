"""Public synthetic Windows/Python 3.13 tests. No Delphi installation or compiler.

Fixtures are newly created under LocalAppData/Temp and retained for diagnosis.
The external RTL/VCL labels below are invented caller registrations, not vendor
source or evidence of an authenticated Delphi installation.
"""
import copy
import hashlib
import importlib
import json
import os
from pathlib import Path
import subprocess
import sys
import types
import unittest
from unittest import mock
import uuid

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[2]
PACKAGE = types.ModuleType('toolkit_dependency_tests')
PACKAGE.__path__ = [str(ROOT / 'stacks/delphi7/backend')]
sys.modules[PACKAGE.__name__] = PACKAGE
inspection = importlib.import_module(PACKAGE.__name__ + '.d7_project_inspection')
external = importlib.import_module(PACKAGE.__name__ + '.d7_external_inventory')
inputs = importlib.import_module(PACKAGE.__name__ + '.d7_project_inputs')
summary = importlib.import_module(PACKAGE.__name__ + '.d7_dependency_summary')
paths = importlib.import_module(PACKAGE.__name__ + '.d7_paths')


@unittest.skipUnless(sys.platform == 'win32' and sys.version_info >= (3, 13), 'Windows/Python 3.13 required')
class DependencyTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.fixture_root = Path(os.environ.get('D7_TEST_EVIDENCE_ROOT', str(Path(os.environ['LOCALAPPDATA']) / 'Temp'))) / ('d7-deps-' + uuid.uuid4().hex)
        cls.fixture_root.mkdir(parents=True)
        cls.number = 0

    def setUp(self):
        type(self).number += 1
        self.folder = self.fixture_root / ('case%03d' % self.number)
        self.project = self.folder / 'project'
        self.project.mkdir(parents=True)

    def write(self, name, content, codec='ascii', root=None):
        path = (root or self.project) / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(content if isinstance(content, bytes) else content.encode(codec))
        return path

    def unit(self, name, imports='', tail=''):
        return 'unit %s; interface %s implementation %s end.' % (
            name, ('uses ' + imports + ';') if imports else '', tail)

    def fingerprints(self):
        return {str(p.relative_to(self.folder)): hashlib.sha256(p.read_bytes()).hexdigest()
                for p in self.folder.rglob('*') if p.is_file()}

    def inspect(self, entry='Demo.dpr', **kwargs):
        before = self.fingerprints()
        result = inspection.inspect_project(str(self.project), entry, codecs=kwargs.pop('codecs', {}), **kwargs)
        self.assertEqual(before, self.fingerprints())
        self.assertEqual(result['state'], 'inspectionPartial')
        for key in ('approvalGranted', 'executionEnabled', 'writeEnabled', 'dependencyClosureVerified',
                    'compilerSelectionVerified'):
            self.assertIs(result[key], False)
        for row in result['dependencies']:
            self.assertIs(row['selectionVerified'], False)
            self.assertIs(row['compilerSelectionVerified'], False)
        return result

    def row(self, result, name):
        return next(r for r in result['dependencies'] if r['name'].lower() == name.lower())

    def registration(self, family='declaredExternal', name='ExtUnit', content=None, suffix='.pas', ident='External'):
        root = self.folder / ident
        root.mkdir()
        file = self.write(name + suffix, content or self.unit(name), root=root)
        lib = dict(id=ident, root=str(root), family=family,
                   files=[dict(path=file.name, unit=name, length=file.stat().st_size,
                               sha256=hashlib.sha256(file.read_bytes()).hexdigest())])
        if family in ('rtl', 'vcl'):
            lib['provenance'] = dict(product='Delphi', version='7', reviewId='SyntheticUntrustedClaim')
        return dict(schemaVersion=1, libraries=[lib]), file

    def test_conditional_entry_declarations_reach_candidate_evidence(self):
        self.write('Demo.dpr', "program Demo; uses {$IFDEF MODE_A} "
                   "Shared in 'a/Shared.pas', {$ELSE} "
                   "Shared in 'b/Shared.pas', {$ENDIF} Consumer; begin end.")
        self.write('a/Shared.pas', self.unit('Shared'))
        self.write('b/Shared.pas', self.unit('Shared'))
        self.write('Consumer.pas', self.unit('Consumer', 'Shared'))
        result = self.inspect()
        row = next(r for r in result['dependencies'] if r['owner'] == 'Consumer.pas')
        self.assertEqual(row['classification'], 'ambiguous')
        self.assertEqual(row['conditions'], [])
        origins = {Path(item['path']).as_posix(): item['declarationReferences']
                   for item in row['candidateEvidence']}
        self.assertEqual(origins, {'a/Shared.pas': [1], 'b/Shared.pas': [2]})
        for index, branch in ((1, 'then'), (2, 'else')):
            declaration = result['dependencies'][index - 1]
            self.assertEqual(declaration['referenceIndex'], index)
            self.assertEqual(declaration['owner'], 'Demo.dpr')
            self.assertEqual(declaration['conditionsContext'], 'lexicalFileOnly')
            self.assertEqual(declaration['conditions'],
                [dict(directive='IFDEF', symbol='MODE_A', branch=branch)])
    def test_entry_declaration_origins_duplicate_and_unknown(self):
        self.write('Demo.dpr', "program Demo; uses Shared in 'a/Shared.pas', "
                   "{$IFOPT R+} Shared in 'a/Shared.pas', Consumer; begin end.")
        self.write('a/Shared.pas', self.unit('Shared'))
        self.write('Consumer.pas', self.unit('Consumer', 'Shared'))
        result = self.inspect()
        refs = result['dependencies']
        self.assertEqual([r['referenceIndex'] for r in refs], list(range(1, len(refs) + 1)))
        for row in (r for r in refs if r['name'] == 'Shared'):
            self.assertEqual(row['candidateEvidence'][0]['declarationReferences'], [1, 2])
            self.assertEqual(row['classification'], 'projectUnit')
        self.assertEqual(refs[0]['conditions'], [])
        self.assertEqual(refs[0]['conditionsContext'], 'lexicalFileOnly')
        self.assertEqual(refs[1]['conditions'], [])
        self.assertEqual(refs[1]['conditionsContext'], 'unavailableAfterUnsupportedConditional')
        consumer = next(r for r in refs if r['name'] == 'Consumer')
        self.assertEqual(consumer['candidateEvidence'][0]['declarationReferences'], [])

    def test_entry_declaration_origin_budget(self):
        # More than 64 origins remain: use the existing reference budget,
        # not a new silently truncating provenance limit.
        self.write('Demo.dpr', 'program Demo; uses ' +
                   ','.join("Shared in 'a/Shared.pas'" for _ in range(65)) +
                   ',Consumer; begin end.')
        self.write('a/Shared.pas', self.unit('Shared'))
        self.write('Consumer.pas', self.unit('Consumer', 'Shared'))
        result = self.inspect()
        row = next(r for r in result['dependencies'] if r['owner'] == 'Consumer.pas')
        self.assertEqual(row['candidateEvidence'][0]['declarationReferences'], list(range(1, 66)))
        self.assertEqual(row['classification'], 'projectUnit')
        self.assertEqual(len(result['dependencies']), 67)
        self.assertFalse(any('conditions' in item for item in row['candidateEvidence']))

    def test_missing_standard_units_do_not_stop_local_diagnostics(self):
        self.write('Demo.dpr', "program Demo; uses SysUtils, Forms, Main in 'src/Main.pas'; begin end.")
        self.write('src/Main.pas', self.unit('Main', 'MissingOther', '{$R *.dfm}'))
        self.write('src/Main.dfm', 'object Main: TMain\r\nend\r\n')
        r = self.inspect()
        self.assertEqual(self.row(r, 'SysUtils')['classification'], 'unresolved')
        self.assertEqual(self.row(r, 'Forms')['classification'], 'unresolved')
        self.assertEqual(self.row(r, 'Main')['classification'], 'projectUnit')
        self.assertIn('MissingOther', [x['name'] for x in r['dependencies']])
        self.assertTrue(any(p['path'].endswith('Main.dfm') for p in r['pins']))
        hint = next(g for g in r['dependencySummary']['groups'] if g['name'] == 'Forms')
        self.assertFalse(hint['nameHint']['isResolution'])

    def test_strict_discovery_still_rejects_missing_dependency(self):
        self.write('Demo.dpr', 'program Demo; uses SysUtils; begin end.')
        with self.assertRaisesRegex(paths.Rejected, 'missingDependency'):
            inputs.discover(str(self.project), 'Demo.dpr')

    def test_program_console_library_and_package_headers(self):
        for entry, source, kind in (
            ('Demo.dpr', 'program Demo; {$APPTYPE CONSOLE} uses Missing; begin end.', 'program'),
            ('Lib.dpr', 'library Lib; uses Missing; begin end.', 'library'),
            ('Pack.dpk', "package Pack; requires rtl, Vendor; contains Local in 'Local.pas'; end.", 'package')):
            self.write(entry, source)
            self.write('Local.pas', self.unit('Local'))
            r = self.inspect(entry)
            self.assertEqual(r['entryKind'], kind)
            self.assertTrue(r['dependencies'])

    def test_recorded_search_paths_find_candidates_without_selecting_order(self):
        self.write('Demo.dpr', 'program Demo; uses A, B; begin end.')
        self.write('Demo.cfg', '-U"second;first"\r\n')
        self.write('first/A.pas', self.unit('A'))
        self.write('second/B.pas', self.unit('B'))
        r = self.inspect()
        self.assertEqual(self.row(r, 'A')['classification'], 'projectUnit')
        locations = self.row(r, 'A')['inspectedLocations']
        self.assertEqual([p['path'] for p in locations if p['source'] == 'recordedSearchPath'], ['second', 'first'])
        self.assertFalse(self.row(r, 'A')['searchOrderVerified'])

    def test_root_and_search_path_collision_keeps_both_files(self):
        self.write('Demo.dpr', 'program Demo; uses Same; begin end.')
        self.write('Demo.cfg', '-Ulib\r\n')
        self.write('Same.pas', self.unit('Same', 'RootMissing'))
        self.write('lib/Same.pas', self.unit('Same', 'LibMissing'))
        r = self.inspect()
        self.assertEqual(self.row(r, 'Same')['classification'], 'ambiguous')
        self.assertTrue(self.row(r, 'Same')['possibleShadowing'])
        self.assertTrue({'RootMissing', 'LibMissing'} <= {x['name'] for x in r['dependencies']})

    def test_pas_dcu_collision_and_dcu_only_are_pinned(self):
        self.write('Demo.dpr', 'program Demo; uses Same, BinaryOnly; begin end.')
        self.write('Same.pas', self.unit('Same'))
        self.write('Same.dcu', b'synthetic opaque DCU bytes')
        self.write('BinaryOnly.dcu', b'not a real compiled unit')
        r = self.inspect()
        self.assertEqual(self.row(r, 'Same')['classification'], 'conflicting')
        self.assertEqual(len(self.row(r, 'Same')['candidatePins']), 2)
        self.assertEqual(self.row(r, 'BinaryOnly')['classification'], 'projectUnit')
        self.assertFalse(self.row(r, 'BinaryOnly')['selectionVerified'])

    def test_unit_header_mismatch_is_conflicting(self):
        self.write('Demo.dpr', 'program Demo; uses Wrong; begin end.')
        self.write('Wrong.pas', self.unit('Different'))
        r = self.inspect()
        self.assertEqual(self.row(r, 'Wrong')['classification'], 'conflicting')
        self.assertEqual(self.row(r, 'Wrong')['unitDeclarationMismatches'], ['Wrong.pas'])

    def test_shared_include_resource_and_implementation_tail_are_inspected(self):
        self.write('Demo.dpr', "program Demo; uses Main in 'src/Main.pas'; begin end.")
        self.write('Demo.cfg', '-Ishared\r\n-Rshared\r\n')
        self.write('src/Main.pas', self.unit('Main', tail="procedure P; begin end; {$I Common.inc} {$R Common.res}"))
        self.write('shared/Common.inc', 'const N = 1;')
        self.write('shared/Common.res', b'synthetic resource')
        r = self.inspect()
        names = {Path(p['path']).name for p in r['pins']}
        self.assertTrue({'Common.inc', 'Common.res'} <= names)

    def test_korean_paths_and_cp949_preserve_bytes(self):
        self.write('Demo.dpr', "program Demo; uses Main in '한글 폴더/Main.pas'; begin end.", 'cp949')
        self.write('한글 폴더/Main.pas', self.unit('Main', tail="const Caption = '한글';"), 'cp949')
        r = self.inspect(codecs={'Demo.dpr': 'cp949', '한글 폴더/Main.pas': 'cp949'})
        self.assertEqual(self.row(r, 'Main')['classification'], 'projectUnit')
        self.assertTrue(all(not f['encodingConfirmed'] for f in r['files']))

    def test_ambiguous_encoding_reports_candidates_without_conversion(self):
        self.write('Demo.dpr', "program Demo; begin S := '한글'; end.", 'cp949')
        r = self.inspect()
        self.assertTrue(any(i['code'] == 'textCodecMismatch' for i in r['issues']))
        self.assertIn('cp949', r['files'][0]['codecCandidates'])

    def test_conditional_branches_are_not_evaluated(self):
        self.write('Demo.dpr', 'program Demo; uses {$IFDEF X} A {$ELSE} B {$ENDIF}; begin end.')
        r = self.inspect()
        self.assertEqual({x['name'] for x in r['dependencies']}, {'A', 'B'})
        for row in r['dependencies']:
            self.assertEqual(row['condition'], 'notEvaluated')
            self.assertTrue(row['conditions'])

    def test_large_reference_list_and_limit_preserve_partial_report(self):
        self.write('Demo.dpr', 'program Demo; uses ' + ','.join('Missing%03d' % i for i in range(300)) + '; begin end.')
        r = self.inspect()
        self.assertEqual(r['dependencySummary']['referenceCount'], 300)
        self.assertEqual(r['dependencySummary']['classificationCounts']['unresolved'], 300)
        self.write('Demo.dpr', 'program Demo; uses ' + ','.join(['Missing'] * 2050) + '; begin end.')
        r = self.inspect()
        self.assertEqual(len(r['dependencies']), 2048)
        self.assertIn('dependencyLimit', [i['code'] for i in r['issues']])

    def test_each_registered_category_is_pinned_but_not_authenticated(self):
        self.write('Demo.dpr', 'program Demo; uses ExtUnit; begin end.')
        for index, (family, classification) in enumerate((('rtl', 'verifiedRTL'), ('vcl', 'verifiedVCL'),
                ('declaredExternal', 'declaredExternal'), ('thirdParty', 'thirdParty'))):
            request, _ = self.registration(family, ident='External%d' % index)
            r = self.inspect(external_inventory=request)
            row = self.row(r, 'ExtUnit')
            self.assertEqual(row['classification'], classification)
            self.assertFalse(row['provenanceAuthenticated'])
            self.assertEqual(row['verificationBasis'], 'callerDeclaredProvenanceAndPinnedBytesOnly')
            self.assertFalse(r['externalInventory']['sourceContentsParsed'])
            self.assertEqual(r['dependencySummary']['verificationBasis'],
                             'callerDeclaredProvenanceAndPinnedBytesOnly')
            self.assertFalse(r['dependencySummary']['provenanceAuthenticated'])
            self.assertTrue(all(not g['compilerSelectionVerified'] and not g['provenanceAuthenticated']
                                for g in r['dependencySummary']['groups']))

    def test_local_standard_name_and_external_registration_are_conflicting(self):
        self.write('Demo.dpr', 'program Demo; uses Forms; begin end.')
        self.write('Forms.pas', self.unit('Forms'))
        request, _ = self.registration('vcl', 'Forms')
        r = self.inspect(external_inventory=request)
        self.assertEqual(self.row(r, 'Forms')['classification'], 'conflicting')
        self.assertTrue(self.row(r, 'Forms')['possibleShadowing'])

    def test_explicit_entry_path_is_not_replaced_by_external_name(self):
        self.write('Demo.dpr', "program Demo; uses Forms in 'mine/Forms.pas'; begin end.")
        self.write('mine/Forms.pas', self.unit('Forms'))
        request, _ = self.registration('vcl', 'Forms')
        r = self.inspect(external_inventory=request)
        self.assertEqual(self.row(r, 'Forms')['classification'], 'projectUnit')
        self.assertEqual(self.row(r, 'Forms')['externalCandidates'], [])

    def test_bad_pin_never_marks_a_library_prefix_verified(self):
        self.write('Demo.dpr', 'program Demo; uses ExtUnit, Other; begin end.')
        request, path = self.registration()
        other = self.write('Other.pas', self.unit('Other'), root=path.parent)
        request['libraries'][0]['files'].append(dict(path=other.name, unit='Other', length=other.stat().st_size, sha256='0'*64))
        r = self.inspect(external_inventory=request)
        self.assertEqual(r['externalInventory']['state'], 'partial')
        self.assertEqual(r['externalInventory']['pins'], [])
        self.assertEqual(self.row(r, 'ExtUnit')['classification'], 'unresolved')

    def test_invalid_registration_performs_no_external_file_reads(self):
        self.write('Demo.dpr', 'program Demo; uses ExtUnit; begin end.')
        request, _ = self.registration()
        invalids = []
        for key, value in (('path', '../ExtUnit.pas'), ('path', 'ExtUnit.pas:stream'), ('sha256', 'guess')):
            bad = copy.deepcopy(request); bad['libraries'][0]['files'][0][key] = value; invalids.append(bad)
        bad = copy.deepcopy(request); bad['executionEnabled'] = True; invalids.append(bad)
        bad = copy.deepcopy(request); bad['libraries'][0]['family'] = 'rtl'; invalids.append(bad)
        for bad in invalids:
            with mock.patch.object(external, 'evidence', side_effect=AssertionError('External read not authorized')):
                r = self.inspect(external_inventory=bad)
            self.assertEqual(r['externalInventory']['state'], 'registrationRejected')
            self.assertEqual(self.row(r, 'ExtUnit')['classification'], 'unresolved')

    def test_only_listed_external_files_read_and_never_parsed(self):
        self.write('Demo.dpr', 'program Demo; uses ExtUnit; begin end.')
        request, path = self.registration(content=b'not even Pascal: {$I Unlisted.inc}')
        unlisted = self.write('Unlisted.inc', 'secret synthetic sentinel', root=path.parent)
        real = external.evidence
        seen = []
        def observe(target, folder=False, **kwargs):
            seen.append(Path(target))
            self.assertNotEqual(Path(target), unlisted)
            return real(target, folder, **kwargs)
        with mock.patch.object(external, 'evidence', side_effect=observe):
            r = self.inspect(external_inventory=request)
        self.assertEqual(self.row(r, 'ExtUnit')['classification'], 'declaredExternal')
        self.assertEqual(set(seen), {path, path.parent})

    def test_raw_project_and_external_changes_are_rechecked(self):
        self.write('Demo.dpr', 'program Demo; uses ExtUnit; begin end.')
        request, path = self.registration()
        real = inspection._Inspection.configured_unit_hints
        def mutate(instance):
            real(instance)
            path.write_bytes(path.read_bytes() + b' changed')
        with mock.patch.object(inspection._Inspection, 'configured_unit_hints', mutate):
            with self.assertRaisesRegex(paths.Rejected, 'externalInventoryChanged'):
                inspection.inspect_project(str(self.project), 'Demo.dpr', codecs={}, external_inventory=request)
        def mutate_project(instance):
            real(instance)
            self.write('Demo.dpr', 'program Demo; begin end.')
        with mock.patch.object(inspection._Inspection, 'configured_unit_hints', mutate_project):
            with self.assertRaisesRegex(paths.Rejected, 'inspectionInputsChanged'):
                inspection.inspect_project(str(self.project), 'Demo.dpr', codecs={})

    def test_original_cli_three_fields_and_optional_inventory(self):
        self.write('Demo.dpr', 'program Demo; uses ExtUnit; begin end.')
        request = dict(project_root=str(self.project), entry='Demo.dpr', codecs={})
        inventory, _ = self.registration()
        for added in ({}, {'external_inventory': inventory}):
            file = self.folder / ('request%d.json' % len(added))
            file.write_text(json.dumps(dict(request, **added)), encoding='utf-8')
            before = self.fingerprints()
            result = subprocess.run([sys.executable, '-I', '-B', str(ROOT / 'stacks/delphi7/scripts/prepare-build-review.py'),
                                     '--inspect-json', str(file)], capture_output=True, timeout=60, check=False)
            self.assertEqual(result.returncode, 0, result.stdout)
            self.assertEqual(result.stderr, b'')
            report = json.loads(result.stdout)
            self.assertFalse(report['executionEnabled'])
            self.assertEqual(before, self.fingerprints())
        request['approvalGranted'] = True
        file.write_text(json.dumps(request), encoding='utf-8')
        result = subprocess.run([sys.executable, '-I', '-B', str(ROOT / 'stacks/delphi7/scripts/prepare-build-review.py'),
                                 '--inspect-json', str(file)], capture_output=True, timeout=60, check=False)
        self.assertEqual(result.returncode, 2)
        self.assertEqual(json.loads(result.stdout)['reason'], 'invalidRequest')


if __name__ == '__main__':
    unittest.main(verbosity=2)

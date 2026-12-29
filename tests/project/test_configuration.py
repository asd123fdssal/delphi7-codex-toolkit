"""Standard-library synthetic CFG/DOF diagnostics. Never invokes a compiler.

Run with python -I -B tests/project/test_configuration.py. A preparation-only
checkout may set D7_TEST_BASELINE_ROOT to a complete Toolkit source checkout;
the candidate modules still take precedence over that read-only import fallback.
"""
import ast
import importlib
import importlib.util
import json
import os
from pathlib import Path
import sys
import tempfile
import types
import unittest
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[2]
BACKEND = ROOT / 'stacks' / 'delphi7' / 'backend'
BASELINE = Path(os.environ['D7_TEST_BASELINE_ROOT']).resolve() if os.environ.get('D7_TEST_BASELINE_ROOT') else None
PACKAGE = '_d7_configuration_tests'
package = types.ModuleType(PACKAGE)
package.__path__ = [str(BACKEND)]
if BASELINE:
    package.__path__.append(str(BASELINE / 'stacks' / 'delphi7' / 'backend'))
sys.modules[PACKAGE] = package
inventory = importlib.import_module(PACKAGE + '.d7_config_inventory')


def codes(report):
    return {item['code'] for item in report['issues']}


def setting(report, key):
    return next(item for item in report['entries'] if item.get('key', '').casefold() == key.casefold())


class InventoryTests(unittest.TestCase):
    def assert_read_only(self, report):
        for key in ('executionEnabled', 'configurationEquivalent'):
            self.assertIs(report[key], False)
        self.assertIs(report['valuesOmitted'], True)
        self.assertIs(report['analysisCanContinue'], True)

    def test_regular_dof_sections_and_empty_runparams(self):
        text = ('[Parameters]\r\nRunParams=\r\nHostApplication=\r\n'
                '[Version Info]\r\nIncludeVerInfo=1\r\nMajorVer=1\r\n'
                '[Version Info Keys]\r\nCompanyName=\r\nFileVersion=1.2.3.4\r\n'
                '[FileVersion]\r\nVersion=7.0\r\n'
                '[Packages]\r\nUsePackages=1\r\nRuntimePackages=rtl;vcl\r\n'
                '[Debugging]\r\nRemoteDebug=0\r\n')
        report = inventory.inventory_config(text, True)
        self.assert_read_only(report)
        self.assertFalse(codes(report) & {'emptyValue', 'unknownSection', 'unknownSetting'})
        self.assertEqual(setting(report, 'RunParams')['classification'], 'runtimeDebug')
        self.assertTrue(setting(report, 'RunParams')['emptyAllowed'])
        self.assertEqual(setting(report, 'CompanyName')['classification'], 'ideMetadata')
        self.assertIn('compilerAffecting', setting(report, 'CompanyName')['categories'])
        self.assertFalse(setting(report, 'CompanyName')['resourceGenerationVerified'])

    def test_path_order_duplicates_and_empty_positions(self):
        report = inventory.inventory_config('-Usrc;..\\shared;$(DELPHI)\\Lib;;SRC\n')
        row = report['entries'][0]
        self.assertEqual([item['position'] for item in row['recordedItems']], [1, 2, 3, 4, 5])
        self.assertEqual(row['recordedItems'][4]['duplicateOf'], 1)
        self.assertTrue(row['recordedItems'][3]['empty'])
        self.assertTrue({'emptyListItem', 'duplicateRecordedItem'} <= codes(report))
        self.assertIn('environmentDependent', row['categories'])
        self.assertNotIn('$(DELPHI)', json.dumps(report))

    def test_alias_conflict_and_terminating_separator(self):
        report = inventory.inventory_config('-AOld=New;OLD=Other;Tail=Dest;\n')
        items = report['entries'][0]['recordedItems']
        self.assertEqual(items[1]['sameAliasAs'], 1)
        self.assertTrue(items[3]['separatorTerminator'])
        self.assertIn('conflictingAliasRecord', codes(report))
        self.assertNotIn('emptyListItem', codes(report))

    def test_defines_keep_duplicates_and_invalid_records(self):
        report = inventory.inventory_config('-DDEBUG;TRACE;DEBUG;;BAD=1\n')
        self.assertTrue({'duplicateRecordedItem', 'emptyListItem', 'invalidDefineRecord'} <= codes(report))
        self.assertEqual(len(report['entries'][0]['recordedItems']), 5)

    def test_unknown_settings_and_response_file_are_not_read(self):
        with patch('builtins.open', side_effect=AssertionError('unexpected file access')):
            report = inventory.inventory_config('@outside.cfg\n-ZDanger\n')
            dof = inventory.inventory_config('[Unknown]\nSecret=opaque-value\n[Compiler]\nMystery=1\n', True)
        self.assertIn('responseFileNotRead', codes(report))
        self.assertIn('risky', report['entries'][0]['categories'])
        self.assertTrue({'unknownSection', 'unknownSetting'} <= codes(dof))
        self.assertNotIn('opaque-value', json.dumps(dof))
        self.assert_read_only(report)

    def test_output_and_include_resource_diagnostics(self):
        report = inventory.inventory_config('[Directories]\nIncludePath=inc;more\nResourcePath=res\n'
                                            'OutputDir=..\\out;other\nPackageDCPOutputDir=$(ROOT)\\dcp\n', True)
        self.assertEqual(setting(report, 'IncludePath')['listKind'], 'path')
        self.assertEqual(setting(report, 'ResourcePath')['pathType'], 'relative')
        self.assertIn('multipleOutputValues', codes(report))
        self.assertIn('risky', setting(report, 'OutputDir')['categories'])

    def test_repeated_settings_preserve_both_lines(self):
        report = inventory.inventory_config('-Usrc\n-Uother\n')
        self.assertEqual([row['line'] for row in report['entries']], [1, 2])
        self.assertEqual(report['entries'][1]['previousSettingLine'], 1)
        self.assertIn('conflictingRecordedSetting', codes(report))
        same = inventory.inventory_config('-Usrc\n-Usrc\n')
        self.assertIn('duplicateRecordedSetting', codes(same))
        self.assertNotIn('conflictingRecordedSetting', codes(same))

    def test_dof_aliases_and_history_metadata(self):
        report = inventory.inventory_config('[Compiler]\nUnitAliases=Old=New;Old=New;\n'
                                            '[HistoryLists\\SearchPath]\nCount=1\n0=previous-path\n', True)
        self.assertIn('duplicateAliasRecord', codes(report))
        self.assertFalse(codes(report) & {'invalidIdentifier', 'unknownSection'})
        self.assertEqual(report['entries'][-1]['classification'], 'ideMetadata')
        self.assertNotIn('previous-path', json.dumps(report))

    def test_item_and_entry_budgets_are_global(self):
        report = inventory.inventory_config('\n'.join('-U' + ';'.join('p' + str(i) for i in range(200)) for _ in range(5)))
        self.assertTrue(report['truncated'])
        self.assertLessEqual(sum(len(row.get('recordedItems', [])) for row in report['entries']), 512)
        self.assertLessEqual(len(report['issues']), 512)
        report = inventory.inventory_config('\n'.join('; comment' for _ in range(700)))
        self.assertEqual(len(report['entries']), 512)
        self.assertTrue(report['truncated'])

    def test_case_sensitive_codegen_options_not_conflated(self):
        report = inventory.inventory_config('-CG\n-cg\n')
        self.assertNotIn('duplicateRecordedSetting', codes(report))

    def test_literal_order_and_alias_comparisons_do_not_choose_precedence(self):
        report = inventory.compare_configurations('-Usrc;lib\n-AOld=New;Tail=Dest\n',
                    '[Directories]\nSearchPath=lib;src\n[Compiler]\nUnitAliases=Old=New;Tail=Dest\n')
        rows = {row['option']: row for row in report['comparisons']}
        self.assertEqual(rows['U']['recordedItemOrder'], 'sameItemsDifferentOrder')
        self.assertEqual(rows['A']['status'], 'sameRecordedText')
        self.assertTrue(report['hasRecordedDifferences'])
        self.assertFalse(report['precedenceChosen'])
        self.assert_read_only(report)

    def test_malformed_and_duplicate_owner_stay_uncompared(self):
        for dof in ('[Directories]\nSearchPath=src\n[Directories]\nSearchPath=src\n',
                    '[Directories]\nSearchPath=src\nBroken\n'):
            row = inventory.compare_configurations('-Usrc\n', dof)['comparisons'][0]
            self.assertTrue(row['status'].startswith('notCompared'))
            self.assertEqual(row['recordedItemOrder'], 'notCompared')

    def test_empty_paths_remain_visible_but_empty_runparams_is_normal(self):
        report = inventory.inventory_config('[Directories]\nSearchPath=\n[Parameters]\nRunParams=\n', True)
        self.assertIn('emptyValue', codes(report))
        self.assertTrue(setting(report, 'SearchPath')['recordedItems'][0]['empty'])
        self.assertFalse(any(issue['line'] == 4 for issue in report['issues']))

    def test_debugging_empty_parameters_are_normal(self):
        report = inventory.inventory_config('[Debugging]\nRunParams=\nWorkingDirectory=\n', True)
        self.assertNotIn('emptyValue', codes(report))
        self.assertTrue(setting(report, 'RunParams')['emptyAllowed'])

    def test_ambiguous_drive_relative_and_wildcard_paths_are_flagged(self):
        for value in ('C:relative', 'src*', '"unclosed'):
            report = inventory.inventory_config('-I' + value)
            self.assertIn('ambiguousPathRecord', codes(report))
            self.assertIn('risky', report['entries'][0]['categories'])
            self.assertFalse(report['executionEnabled'])

    def test_normalized_directive_difference_is_also_reported(self):
        report = inventory.compare_configurations('-$R+\n', '[Compiler]\nR=0\n')
        self.assertTrue(report['hasRecordedDifferences'])
        self.assertFalse(report['configurationEquivalent'])


@unittest.skipUnless(os.name == 'nt', 'Windows project inspection boundary')
class ConfigurationSupportTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.inputs = importlib.import_module(PACKAGE + '.d7_project_inputs')

    def test_strict_grammar_rejection_remains_separate_from_inspection(self):
        text = '[Parameters]\nRunParams=\n[Directories]\nSearchPath=src\n'
        report = self.inputs.configuration_support(text, True)
        self.assertEqual(report['wholeFileStatus'], 'rejected')
        self.assertEqual(report['firstRejection']['line'], 1)
        self.assertTrue(report['analysisCanContinue'])
        self.assertEqual(report['analysisStatus'], 'inventoryComplete')
        self.assertIn('runtimeDebug', {row['group'] for row in report['groups']})
        with self.assertRaises(self.inputs.ConfigRejected):
            self.inputs._parse_config(text, True)

    def test_unsafe_options_still_rejected_by_build_parser(self):
        for text in ('@external.cfg', '-E..\\out', '-U$(DELPHI)\\Lib', '-Usrc\n-Ulib', '-DDEBUG;;TRACE'):
            with self.subTest(text=text), self.assertRaises(self.inputs.ConfigRejected):
                self.inputs._parse_config(text, False)

    @unittest.skipUnless(BASELINE, 'optional frozen source comparison')
    def test_execution_parser_source_is_unchanged(self):
        paths = [BACKEND / 'd7_project_inputs.py', BASELINE / 'stacks/delphi7/backend/d7_project_inputs.py']
        sources = [path.read_text(encoding='utf-8') for path in paths]
        trees = [ast.parse(source) for source in sources]
        for name in ('_parse_config', '_parse_config_lines', '_options', '_merge', '_selected_compiler_options'):
            definitions = [next(node for node in tree.body if isinstance(node, ast.FunctionDef) and node.name == name) for tree in trees]
            self.assertEqual(*(ast.get_source_segment(source, node) for source, node in zip(sources, definitions)), name)

    def test_read_only_project_continues_after_config_conflicts_and_safe_include(self):
        inspect_project = importlib.import_module(PACKAGE + '.d7_project_inspection').inspect_project
        temp_parent = Path(os.environ.get('LOCALAPPDATA', tempfile.gettempdir())) / 'Temp'
        with tempfile.TemporaryDirectory(prefix='d7-config-', dir=temp_parent) as temporary:
            root = Path(temporary).resolve()
            contents = {
                'Sample.dpr': b'program Sample;\r\n{$I local.inc}\r\nbegin\r\nend.\r\n',
                'local.inc': b'{$DEFINE DEMO}\r\n',
                'Sample.cfg': b'-Usrc\r\n-DDEBUG\r\n',
                'Sample.dof': ('[Parameters]\r\nRunParams=\r\n[Directories]\r\nSearchPath=other\r\n'
                               'IncludePath=inc\r\nOutputDir=..\\out\r\n[VersionInfoKeys]\r\nComments=한글\r\n').encode('cp949'),
            }
            for name, data in contents.items():
                (root / name).write_bytes(data)
            for name in ('src', 'other', 'inc'):
                (root / name).mkdir()
            report = inspect_project(str(root), 'Sample.dpr', codecs={'Sample.dof': 'cp949'})
            self.assertEqual(len(report['configurations']), 2)
            self.assertTrue(report['configurationComparison']['hasRecordedDifferences'])
            self.assertTrue({'Sample.dpr', 'local.inc'} <= {row['file'] for row in report['files']})
            self.assertFalse(report['executionEnabled'])
            self.assertFalse(report['writeEnabled'])
            self.assertFalse(report['configurationEquivalent'])
            for name, data in contents.items():
                self.assertEqual((root / name).read_bytes(), data)


if __name__ == '__main__':
    unittest.main(verbosity=2)

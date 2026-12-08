"""Tests for tool/catalog_scorecard.py, offline, with tiny made-up files."""
import csv
import io
import os
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import catalog_scorecard as sc  # noqa: E402

INST_COLS = ['UNITID', 'INSTNM', 'CITY', 'STABBR', 'INSTURL', 'CONTROL', 'CURROPER', 'COSTT4_A', 'COSTT4_P',
             'NPT4_PUB', 'NPT4_PRIV', 'C150_4', 'C150_L4', 'DISTANCEONLY']
FOS_COLS = ['UNITID', 'CIPCODE', 'CIPDESC', 'CREDLEV', 'IPEDSCOUNT1', 'IPEDSCOUNT2',
            'DEBT_ALL_STGP_EVAL_MDN', 'EARN_MDN_1YR', 'EARN_MDN_5YR']


def zipped(member, cols, rows):
    text = io.StringIO()
    writer = csv.DictWriter(text, fieldnames=cols)
    writer.writeheader()
    for row in rows:
        writer.writerow({c: row.get(c, 'NA') for c in cols})
    blob = io.BytesIO()
    with zipfile.ZipFile(blob, 'w') as archive:
        archive.writestr(member, text.getvalue().encode('utf-8'))
        archive.writestr('__MACOSX/._' + member, b'junk')
    return blob.getvalue()


SCHOOLS = [
    {'UNITID': '1', 'INSTNM': 'Public U', 'CITY': 'Tampa', 'STABBR': 'FL', 'INSTURL': 'www.pu.edu/',
     'CONTROL': '1', 'CURROPER': '1', 'COSTT4_A': '20000', 'NPT4_PUB': '9000', 'C150_4': '0.6512',
     'DISTANCEONLY': '0'},
    {'UNITID': '2', 'INSTNM': 'Trade School', 'CITY': 'Miami', 'STABBR': 'FL', 'INSTURL': 'http://ts.example',
     'CONTROL': '3', 'CURROPER': '1', 'COSTT4_A': 'NA', 'COSTT4_P': '15000', 'NPT4_PRIV': '-200',
     'C150_4': 'NA', 'C150_L4': '0.7', 'DISTANCEONLY': '1'},
    {'UNITID': '3', 'INSTNM': 'Closed College', 'STABBR': 'GA', 'CURROPER': '0', 'CONTROL': '2'},
    {'UNITID': '4', 'INSTNM': 'No Programs', 'STABBR': 'GA', 'CURROPER': '1', 'CONTROL': '2'},
    {'UNITID': '5', 'INSTNM': 'Bad State', 'STABBR': 'Florida', 'CURROPER': '1', 'CONTROL': '2'},
]
PROGRAMS = [
    {'UNITID': '1', 'CIPCODE': '5138', 'CIPDESC': 'Registered Nursing.', 'CREDLEV': '3',
     'IPEDSCOUNT1': '40', 'IPEDSCOUNT2': 'NA', 'DEBT_ALL_STGP_EVAL_MDN': '25000', 'EARN_MDN_1YR': 'PS',
     'EARN_MDN_5YR': '71000'},
    {'UNITID': '2', 'CIPCODE': '4806', 'CIPDESC': 'Welding.', 'CREDLEV': '1',
     'IPEDSCOUNT1': '0', 'IPEDSCOUNT2': '12', 'DEBT_ALL_STGP_EVAL_MDN': 'PS', 'EARN_MDN_1YR': 'PS',
     'EARN_MDN_5YR': 'PS'},
    {'UNITID': '1', 'CIPCODE': '4806', 'CIPDESC': 'Welding.', 'CREDLEV': '1',
     'IPEDSCOUNT1': '0', 'IPEDSCOUNT2': '0'},
    {'UNITID': '3', 'CIPCODE': '5138', 'CIPDESC': 'Registered Nursing.', 'CREDLEV': '3',
     'IPEDSCOUNT1': '9', 'IPEDSCOUNT2': '9'},
    {'UNITID': '1', 'CIPCODE': '51.38', 'CIPDESC': 'Bad code', 'CREDLEV': '3', 'IPEDSCOUNT1': '9'},
]


def parsed(schools=SCHOOLS, programs=PROGRAMS):
    return sc.parse(zipped(sc.INSTITUTION['member'], INST_COLS, schools),
                    zipped(sc.FIELD_OF_STUDY['member'], FOS_COLS, programs))


class ParseTest(unittest.TestCase):
    def test_keeps_operating_schools_with_recent_completers(self):
        data = parsed()
        self.assertEqual([s['unitid'] for s in data['schools']], [1, 2])
        self.assertEqual([(p['unitid'], p['cip4']) for p in data['programs']], [(2, '4806'), (1, '5138')])
        self.assertEqual(data['fields'], [{'cip4': '4806', 'title': 'Welding'},
                                          {'cip4': '5138', 'title': 'Registered Nursing'}])

    def test_suppressed_values_stay_null_never_zero(self):
        data = parsed()
        nursing = next(p for p in data['programs'] if p['cip4'] == '5138')
        self.assertEqual(nursing['median_debt'], 25000)
        self.assertIsNone(nursing['earnings_1yr'])
        self.assertEqual(nursing['earnings_5yr'], 71000)
        welding = next(p for p in data['programs'] if p['cip4'] == '4806')
        self.assertEqual([welding['median_debt'], welding['earnings_1yr'], welding['earnings_5yr']],
                         [None, None, None])

    def test_school_fields(self):
        public, trade = parsed()['schools']
        self.assertEqual(public['website'], 'https://www.pu.edu/')
        self.assertEqual(public['cost_per_year'], 20000)
        self.assertEqual(public['net_price'], 9000)
        self.assertEqual(public['completion_rate'], 0.6512)
        self.assertFalse(public['online_only'])
        self.assertEqual(trade['website'], 'https://ts.example')
        self.assertEqual(trade['cost_per_year'], 15000)
        self.assertEqual(trade['net_price'], -200)
        self.assertEqual(trade['completion_rate'], 0.7)
        self.assertTrue(trade['online_only'])

    def test_a_field_with_two_titles_fails(self):
        programs = PROGRAMS + [{'UNITID': '2', 'CIPCODE': '5138', 'CIPDESC': 'Nursing, other.',
                                'CREDLEV': '2', 'IPEDSCOUNT1': '3'}]
        with self.assertRaises(ValueError):
            parsed(programs=programs)

    def test_helpers(self):
        self.assertIsNone(sc.whole('PrivacySuppressed'))
        self.assertIsNone(sc.whole('-5'))
        self.assertEqual(sc.whole('12.6'), 13)
        self.assertIsNone(sc.rate('1.2'))
        self.assertIsNone(sc.website('www.a b.edu'))


class SafetyTest(unittest.TestCase):
    def test_changed_file_is_refused(self):
        with tempfile.TemporaryDirectory() as folder:
            Path(folder, 'inst.zip').write_bytes(b'not the pinned file')
            with self.assertRaises(ValueError):
                sc.load(sc.INSTITUTION, folder)

    def test_only_the_official_host(self):
        with self.assertRaises(ValueError):
            sc.fetch('https://example.com/Most-Recent-Cohorts-Institution.zip')

    def test_target_refuses_other_projects(self):
        env = {'SUPABASE_URL': 'https://other.supabase.co', 'SUPABASE_SERVICE_ROLE_KEY': 'sb_secret_' + 'x' * 20}
        with mock.patch.dict(os.environ, env, clear=True):
            with self.assertRaises(ValueError):
                sc.target('other', None)
            with self.assertRaises(ValueError):
                sc.target(sc.PROJECT, None)
            with self.assertRaises(ValueError):
                sc.target('', 'https://example.com')
            self.assertEqual(sc.target('', 'http://127.0.0.1:54321')[0], 'http://127.0.0.1:54321')

    def test_import_needs_exactly_one_mode(self):
        with self.assertRaises(ValueError):
            sc.main([])
        with self.assertRaises(ValueError):
            sc.main(['--validate', '--import'])


if __name__ == '__main__':
    unittest.main()

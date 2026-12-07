import pathlib
import subprocess
import tempfile
import unittest
from unittest.mock import patch
from discovery_producer import discover_git, canonical_sha


class DiscoveryTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.repo = pathlib.Path(self.tmp.name)
        self.git('init', '-q')
        self.git('config', 'user.name', 'fixture')
        self.git('config', 'user.email', 'fixture@example.invalid')
        for p, content in {'scripts/renderer.py': 'def read_literal():\n    "OCR text"\n', 'sandbox/unrelated_name.py': 'def parse_pixels():\n    "OCR full screen"\n', 'profiles/ocr-guide.md': 'visual reading', 'services/other.py': 'unrelated', 'docs/notes.txt': 'OCR notes'}.items():
            path = self.repo / p
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content)
        self.git('add', '.')
        self.git('commit', '-qm', 'fixture')
        self.rev = self.git('rev-parse', 'HEAD').strip()
        self.caps = [{'id': 'OCR', 'need': 'Read visible text', 'terms': ['OCR']}]

    def tearDown(self):
        self.tmp.cleanup()

    def git(self, *args):
        return subprocess.check_output(['git', '-C', str(self.repo), *args], text=True)

    def test_content_path_and_sandbox(self):
        result = discover_git(self.repo, self.rev, self.caps)
        self.assertEqual({h['path'] for h in result['hits']}, {'scripts/renderer.py', 'sandbox/unrelated_name.py', 'profiles/ocr-guide.md', 'docs/notes.txt'})
        self.assertEqual(len(result['searches']), 6)
        self.assertFalse(result['semantic_completeness_certified'])
        self.assertFalse(result['write_authorized'])
        digest = result.pop('discovery_sha256')
        self.assertEqual(digest, canonical_sha(result))

    def test_no_match_is_not_semantic_certification(self):
        self.caps[0]['terms'] = ['not present']
        result = discover_git(self.repo, self.rev, self.caps)
        self.assertEqual(result['hits'], [])
        self.assertFalse(result['semantic_completeness_certified'])

    def test_dirty_checkout_not_read(self):
        (self.repo / 'scripts/renderer.py').write_text('changed')
        self.assertIn('scripts/renderer.py', {h['path'] for h in discover_git(self.repo, self.rev, self.caps)['hits']})

    def test_revision_drift(self):
        with self.assertRaisesRegex(ValueError, 'CHECKOUT_DRIFT'):
            discover_git(self.repo, 'a' * 40, self.caps)

    def test_limit_fail_closed(self):
        with patch('lf_skill_discovery_v1.MAX_HITS', 1):
            with self.assertRaisesRegex(ValueError, 'RESULT_LIMIT'):
                discover_git(self.repo, self.rev, self.caps)

    def test_invalid_input(self):
        for terms in [['OCR', 'ocr'], [''], ['OCR\nextra']]:
            self.caps[0]['terms'] = terms
            with self.assertRaises(ValueError):
                discover_git(self.repo, self.rev, self.caps)


if __name__ == '__main__':
    unittest.main()

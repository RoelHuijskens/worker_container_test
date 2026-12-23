import contextlib
import io
import json
import unittest
from unittest.mock import patch

import generate_names


class GenerateNamesTests(unittest.TestCase):
    def test_generates_three_stable_names(self):
        self.assertEqual(
            generate_names.generate_names("my-job"),
            ["my-job-1", "my-job-2", "my-job-3"],
        )
        self.assertEqual(len(generate_names.generate_names("a" * 61)[0]), 63)

    def test_rejects_invalid_prefixes(self):
        for prefix in ("", "UPPER", "-bad", "bad-", "two--hyphens", "a" * 62):
            with self.subTest(prefix=prefix), self.assertRaises(ValueError):
                generate_names.generate_names(prefix)

    @patch.dict("generate_names.os.environ", {"CONTAINER_PREFIX": "test"})
    def test_prints_json_names(self):
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            generate_names.main()
        self.assertEqual(json.loads(output.getvalue()), ["test-1", "test-2", "test-3"])


if __name__ == "__main__":
    unittest.main()

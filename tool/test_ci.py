import subprocess
import unittest
from unittest.mock import patch

import ci


class RunnerTest(unittest.TestCase):
    def test_scanner_failure_is_reported_and_remaining_audits_run(self):
        # A successful final audit must not mask a preceding CI failure.
        with (patch("sys.argv", ["ci.py", "--security"]),
              patch("builtins.print"),
              patch.object(ci, "run", side_effect=[
                  subprocess.CalledProcessError(1, "semgrep"), "", "",
              ]) as run):
            self.assertEqual(ci.main(), 1)
            self.assertEqual([call.args[0] for call in run.call_args_list],
                             ["semgrep", "trivy", "osv-scanner"])


if __name__ == "__main__":
    unittest.main()

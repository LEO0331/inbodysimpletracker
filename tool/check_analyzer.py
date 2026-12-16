"""Block every diagnostic except the audited Flutter material barrel migration."""
import collections
import json
import re
import subprocess
import sys
from pathlib import Path

baseline = collections.Counter(json.loads(Path("tool/analyzer_deprecation_baseline.json").read_text()))
run = subprocess.run(["flutter", "analyze", "--fatal-infos", "--fatal-warnings", "--no-pub"], text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
print(run.stdout)
issues = [line for line in run.stdout.splitlines() if re.search(r"(?:info|warning|error)\s+•", line)]
unexpected = []
for line in issues:
    path = re.search(r"• ([^•]+):\d+:\d+ • deprecated_member_use\s*$", line)
    if path and "'package:flutter/material.dart' is deprecated" in line and baseline[path.group(1).strip()] > 0:
        baseline[path.group(1).strip()] -= 1
    else:
        unexpected.append(line)
if unexpected or (run.returncode != 0 and not issues):
    sys.exit("Analyzer found unexpected diagnostics or failed to run.")
print("Analyzer gate passed; only recorded SDK migration notices allowed.")

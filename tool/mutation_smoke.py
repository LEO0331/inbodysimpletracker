"""Targeted mutation smoke, not a comprehensive mutation score."""
import subprocess
from pathlib import Path

test = ["flutter", "test", "--no-pub", "test/engineering_assurance_test.dart"]
subprocess.run(test, check=True)
mutants = [
    ("lib/data/models/report_measurement.dart", "value <= 0", "value < 0", "zero measurement"),
    ("lib/data/models/report_measurement.dart", "m.value <= w.value", "true", "inconsistent mass"),
    ("lib/core/utils/health_units.dart", "if (!normalized.isFinite)", "if (false)", "overflow"),
]
for filename, before, after, name in mutants:
    path = Path(filename)
    original = path.read_text()
    if original.count(before) != 1:
        raise SystemExit("Mutation target drift: " + name)
    try:
        path.write_text(original.replace(before, after, 1))
        result = subprocess.run(test, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=180)
        if result.returncode == 0 or "Expected:" not in result.stdout:
            raise SystemExit("Mutant not killed by a behavioral assertion: " + name + "\n" + result.stdout[-2000:])
        print("Killed:", name)
    finally:
        path.write_text(original)
print("3/3 selected mutants killed")

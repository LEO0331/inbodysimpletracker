"""Targeted mutation smoke: require a real assertion failure in the named test."""
import subprocess
from pathlib import Path

test = ["flutter", "test", "--no-pub", "--reporter", "expanded",
        "test/engineering_assurance_test.dart"]
subprocess.run(test, check=True, timeout=180)
mutants = [
    ("lib/data/models/report_measurement.dart", "value <= 0", "value < 0",
     "zero measurement", "mutation contract: zero measurement rejected by refinement"),
    ("lib/data/models/report_measurement.dart", "m.value <= w.value", "true",
     "inconsistent mass", "mutation contract: muscle cannot exceed weight"),
    ("lib/core/utils/health_units.dart", "if (!normalized.isFinite)", "if (false)",
     "overflow", "mutation contract: overflow in unit conversion rejected"),
]
for filename, before, after, name, test_name in mutants:
    path = Path(filename)
    original = path.read_bytes()
    old, new = before.encode(), after.encode()
    if original.count(old) != 1:
        raise SystemExit("Mutation target drift: " + name)
    try:
        path.write_bytes(original.replace(old, new, 1))
        result = subprocess.run(
            [*test, "--plain-name", test_name],
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            text=True, timeout=180,
        )
        if (result.returncode != 1 or test_name not in result.stdout
                or "Expected:" not in result.stdout or "Actual:" not in result.stdout
                or "[E]" not in result.stdout):
            raise SystemExit("Mutant not killed by its targeted assertion: "
                             + name + "\n" + result.stdout[-4000:])
        print("Killed:", name)
    finally:
        path.write_bytes(original)
print("3/3 selected mutants killed")

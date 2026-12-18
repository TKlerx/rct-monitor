"""Run repository checks from any directory. Requires Python 3.10+."""

import argparse
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET


ROOT = Path(__file__).resolve().parents[1]


def run(program, *args, cwd=ROOT, capture=False):
    executable = shutil.which(program)
    if not executable:
        raise FileNotFoundError(f"Missing executable on PATH: {program}")
    result = subprocess.run(
        [executable, *args], cwd=cwd, check=False,
        stdout=subprocess.PIPE if capture else None,
    )
    output = result.stdout.decode("utf-8", errors="replace") if capture else ""
    if result.returncode and output:
        print(output)
    result.check_returncode()
    return output


def quality():
    report = json.loads(run("npx", "--yes", "--package=codeint@0.13.0",
                            "codeint", "check", "--format", "json", "--all", capture=True))
    production = report["source_sets"]["production"]
    for metric in ("duplication", "erosion", "cognitive_complexity"):
        print(f"{metric}: {production[metric]['ratio']:.2%}")
    # Keep the largest existing functions from growing under the aggregate budget.
    for metric, field, limit in (("erosion", "cyclomatic_complexity", 50),
                                 ("cognitive_complexity", "cognitive_complexity", 94)):
        for finding in production[metric]["findings"]:
            if finding[field] > limit:
                raise ValueError(f"{finding['path']}:{finding['line']} {field} "
                                 f"{finding[field]} > {limit}")


def mutations():
    run("dart", "pub", "global", "activate", "mutation_test", "1.8.1")
    config = "tool/mutation.xml"
    plan = ET.parse(ROOT / config)
    sources = [(ROOT / file.text).read_text(encoding="utf-8") for file in plan.findall("./files/file")]
    for rule in plan.findall("./rules/literal"):
        if sum(source.count(rule.attrib["text"]) for source in sources) != 1:
            raise ValueError(f"Expected one target for {rule.attrib['id']}")
    expected = len(plan.findall("./rules/literal/mutation"))
    # The mutation tool edits its inputs. Never run it on the working tree.
    with tempfile.TemporaryDirectory(prefix="rct-mutations-") as directory:
        work = Path(directory)
        for folder in ("lib", "test"):
            shutil.copytree(ROOT / folder, work / folder)
        for file in ("pubspec.yaml", "pubspec.lock", config):
            (work / file).parent.mkdir(exist_ok=True)
            shutil.copyfile(ROOT / file, work / file)
        run("flutter", "pub", "get", "--enforce-lockfile", cwd=work)
        (work / "build/quality").mkdir(parents=True, exist_ok=True)
        output = run("dart", "pub", "global", "run", "mutation_test", "--no-builtin",
                     "--verbose", "--format", "none", "--output", "build/quality/mutation",
                     config, cwd=work, capture=True)
        print(output)
        if not expected or not {f"Total tests: {expected}", "Timeouts: 0",
                                "Undetected Mutations: 0 (0.00%)"}.issubset(output.splitlines()):
            raise ValueError(f"Expected {expected} detected mutations without timeouts")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--quick", action="store_true", help="default Dart checks")
    mode.add_argument("--full", action="store_true", help="quick plus security and mutations")
    mode.add_argument("--security", action="store_true", help="only security checks")
    mode.add_argument("--e2e", choices=["android", "linux", "windows"])
    parser.add_argument("--device", help="dedicated Android emulator ID")
    args = parser.parse_args()
    if bool(args.device) != (args.e2e == "android"):
        parser.error("--device is required exclusively for --e2e android")

    results = {}

    def check(name, command, *params):
        print(f"\n--- {name} ---", flush=True)
        try:
            command(*params)
            results[name] = "PASS"
        except (OSError, ValueError, KeyError, subprocess.SubprocessError, ET.ParseError) as error:
            print(error, file=sys.stderr)
            results[name] = "FAIL"

    if not args.security:
        check("Dependencies", run, "flutter", "pub", "get", "--enforce-lockfile")
    if args.e2e == "android":
        check("Android E2E", run, sys.executable, "tool/android_e2e.py", args.device)
    elif args.e2e:
        check("Build", run, "flutter", "build", args.e2e, "--release")
        if results["Build"] == "PASS":
            check("Desktop E2E", run, sys.executable, "tool/desktop_e2e.py")
    elif not args.security:
        check("CI runner", run, sys.executable, "-B", "tool/test_ci.py")
        check("Codeint", quality)
        check("Format", run, "dart", "format", "--output=none", "--set-exit-if-changed",
              "bin", "lib", "test", "integration_test", "tool")
        check("Analyze", run, "flutter", "analyze", "--no-pub")
        check("Tests", run, "flutter", "test", "--no-pub")
        if args.full:
            check("Mutations", mutations)
    if args.security or args.full:
        check("Semgrep", run, "semgrep", "scan", "--config", "tool/semgrep.yml",
              "--error", "--strict", "--metrics=off", "bin", "lib", "tool")
        check("Trivy", run, "trivy", "fs", "--no-progress", "--scanners", "secret,misconfig,vuln",
              "--severity", "HIGH,CRITICAL", "--exit-code", "1", "--skip-dirs", "build",
              "--skip-dirs", ".dart_tool", "--skip-dirs", ".git", ".")
        check("OSV", run, "osv-scanner", "scan", "source", "--lockfile=pubspec.lock")
    print("\n" + "\n".join(f"{status}  {name}" for name, status in results.items()))
    return int("FAIL" in results.values())


if __name__ == "__main__":
    sys.exit(main())

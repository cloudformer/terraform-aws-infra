"""Stage an IdleFree AI agent for Lambda: a released package from PyPI (pure Python, no
dependencies — boto3 comes with the Lambda runtime).

    python3 build.py "leakfree==0.2.0" <out dir>

Terraform runs it at plan time (main.tf). Prints {"dir": "<out dir>"} for the external data source.
The same files serve arm64 and x86_64: nothing is compiled.
"""
import json
import os
import shutil
import subprocess
import sys


def main():
    spec, out = sys.argv[1], os.path.abspath(sys.argv[2])
    stamp = out + ".stamp"
    if os.path.exists(stamp) and open(stamp).read() == spec and os.path.isdir(out):
        print(json.dumps({"dir": out}))
        return
    shutil.rmtree(out, ignore_errors=True)
    os.makedirs(out)
    subprocess.run([sys.executable, "-m", "pip", "install", "--no-deps", "--target", out, spec],
                   check=True, stdout=sys.stderr)
    with open(stamp, "w") as f:
        f.write(spec)
    print(json.dumps({"dir": out}))


if __name__ == "__main__":
    main()

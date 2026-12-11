"""Round spend tracker: metered Modal cost this month minus a baseline.

  uv run python tools/artgen/spend.py --baseline 16.10 --cap 13
Prints the round's spend and exits 1 once it reaches the cap. Modal's billing data can lag by up to an
hour or so, so leave a margin (the GPU scripts also keep their own estimate).
"""
import argparse, json, subprocess, sys

ap = argparse.ArgumentParser()
ap.add_argument("--baseline", type=float, required=True)
ap.add_argument("--cap", type=float, required=True)
a = ap.parse_args()
out = subprocess.run(["modal", "billing", "summary", "--json"], capture_output=True, text=True, check=True).stdout
data = json.loads(out)


def find(d, key):
    if isinstance(d, dict):
        for k, v in d.items():
            if key in k.lower().replace("_", " ") and isinstance(v, (int, float, str)):
                try:
                    return float(v)
                except ValueError:
                    pass
            r = find(v, key)
            if r is not None:
                return r
    if isinstance(d, list):
        for v in d:
            r = find(v, key)
            if r is not None:
                return r
    return None


metered = find(data, "metered")
if metered is None:
    print(out); sys.exit(2)
spent = metered - a.baseline
print(f"metered this month ${metered:.2f}; this round ${spent:.2f} of ${a.cap:.2f}")
sys.exit(1 if spent >= a.cap else 0)

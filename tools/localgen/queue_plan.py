"""Reads queue.txt (with priorities), counts what is still to make and estimates the nights it needs.
No GPU, no heavy imports: safe to run any time.

  uv run python queue_plan.py            print the plan
  uv run python queue_plan.py --json     one JSON object for overnight.ps1 (ordered jobs with remaining counts)

queue.txt lines:  `<priority> <job file>`  (lower number runs first; equal priorities keep file order)
                  `<job file>`             (no number = priority 50)
                  `# comment`
"""
import argparse, json, re
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
SEC_PER_IMAGE = 90        # measured 2026-12-11: ~80 s per single-image edit (2-image view edits ~155 s), plus margin
SEC_PER_JOB = 150         # model loads + prompt encoding per job file
NIGHT_S = 8 * 3600        # 02:00 - 10:00


def read_queue(path=HERE / "queue.txt"):
    entries = []
    for n, raw in enumerate(path.read_text(encoding="utf-8").splitlines()):
        line = raw.split("#", 1)[0].strip()
        if not line:
            continue
        m = re.match(r"^(-?\d+)\s+(\S.*)$", line)
        prio, job = (int(m.group(1)), m.group(2).strip()) if m else (50, line)
        entries.append((prio, n, job))
    return [(p, j) for p, _, j in sorted(entries)]


def remaining(job_path: Path):
    spec = json.loads(job_path.read_text(encoding="utf-8"))
    out = REPO / "art-src/gen" / spec["name"]
    todo = waiting = 0
    for job in spec["jobs"]:
        seeds = [s for s in job.get("seeds", [1, 2, 3, 4]) if not (out / f"{job['id']}_s{s}.png").exists()]
        if any(not (REPO / p).exists() for p in job["inputs"]):
            waiting += len(seeds)
        else:
            todo += len(seeds)
    return spec["name"], todo, waiting


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--json", action="store_true")
    a = ap.parse_args()
    rows = []
    for prio, j in read_queue():
        p = REPO / j
        if not p.exists():
            rows.append({"priority": prio, "file": j, "name": None, "remaining": 0, "waiting": 0, "error": "missing"})
            continue
        name, todo, waiting = remaining(p)
        rows.append({"priority": prio, "file": j, "name": name, "remaining": todo, "waiting": waiting})
    if a.json:
        print(json.dumps({"jobs": rows, "remaining": sum(r["remaining"] for r in rows),
                          "sec_per_image": SEC_PER_IMAGE}))
        return
    # simulate nights in priority order
    night, used, plan = 1, 0, []
    for r in rows:
        left = r["remaining"]
        while left:
            if used + SEC_PER_JOB + SEC_PER_IMAGE > NIGHT_S:
                night, used = night + 1, 0
            used += SEC_PER_JOB
            n = min(left, (NIGHT_S - used) // SEC_PER_IMAGE)
            used += n * SEC_PER_IMAGE
            plan.append((night, r["name"], n))
            left -= n
    per_night = NIGHT_S // SEC_PER_IMAGE
    print(f"{'prio':>4}  {'job':<22} {'to make':>7} {'waiting':>8}")
    for r in rows:
        print(f"{r['priority']:>4}  {(r['name'] or r['file']):<22} {r['remaining']:>7} {r['waiting']:>8}"
              + ("  MISSING FILE" if r.get("error") else ""))
    total = sum(r["remaining"] for r in rows)
    print(f"\n{total} images to make now (+{sum(r['waiting'] for r in rows)} waiting for picks); "
          f"~{per_night} per night at {SEC_PER_IMAGE}s each (02:00-10:00), minus model loads")
    for n in sorted({p[0] for p in plan}):
        parts = [f"{name} {k}" for nn, name, k in plan if nn == n]
        print(f"  night {n}: {sum(k for nn, _, k in plan if nn == n):>3} images  ({', '.join(parts)})")


if __name__ == "__main__":
    main()

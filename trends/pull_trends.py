#!/usr/bin/env python3
"""Distro Trends Signal Watch - pull.
Client: trendspy (pytrends fails against Google with HTTP 411; verified
2026-11-30). Method: 5y baseline, US geo. Signal: 90d mean >= 2x 5y mean,
or any single week >= 3x 5y weekly mean. Demand evidence only.
"""
import json, time, datetime, sys, os
from trendspy import Trends

TERMS = [
    "spotify high sierra", "spotify mac 10.13",
    "macos high sierra download", "macos catalina upgrade old macbook air",
    "sequel pro mac", "spectacle mac app", "macdown", "kismac",
    "chrome high sierra last version", "firefox high sierra",
    "slack mac 10.13", "zoom mac old version",
]

def batches(xs, n=5):
    for i in range(0, len(xs), n):
        yield xs[i:i+n]

def main():
    tr = Trends(hl="en-US", tz=300)
    results, errors = {}, {}
    for batch in batches(TERMS):
        try:
            df = tr.interest_over_time(batch, timeframe="today 5-y", geo="US")
            for t in batch:
                if df is None or df.empty or t not in df:
                    results[t] = None
                    continue
                s = df[t].astype(float)
                mean5 = float(s.mean()); mean90 = float(s.tail(13).mean())
                results[t] = {
                    "mean_5y": round(mean5, 2), "mean_90d": round(mean90, 2),
                    "ratio_90d": round(mean90 / mean5, 2) if mean5 > 0 else None,
                    "max_week": int(s.max()), "latest": int(s.iloc[-1]),
                    "signal": bool(mean5 >= 5 and (mean90 >= 2 * mean5 or s.max() >= 3 * mean5)),
                }
        except Exception as e:
            for t in batch:
                errors[t] = f"{type(e).__name__}: {str(e)[:200]}"
        time.sleep(5)
    out = {
        "generated_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "geo": "US", "timeframe": "today 5-y", "terms": results, "errors": errors,
        "signals": [t for t, r in results.items() if r and r.get("signal")],
    }
    outpath = os.path.join(os.path.dirname(os.path.abspath(__file__)), "results.json")
    with open(outpath, "w") as f:
        json.dump(out, f, indent=1)
    print(json.dumps(out, indent=1))
    return 0 if results else 1

if __name__ == "__main__":
    sys.exit(main())

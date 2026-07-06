#!/usr/bin/env python3
"""
smoke_test.py -- prove that an installed `isotree` wheel actually works.

Run it AFTER installing a wheel, e.g.:

    python -m pip install numpy scipy pandas
    python -m pip install path/to/isotree-....whl
    python isotree-wheels/scripts/smoke_test.py

It fits an Isolation Forest on data with one obvious outlier, checks that the
outlier is flagged, and warns you if the wheel was built WITHOUT multi-threading.
Exit code 0 = all good, non-zero = something is wrong.
"""
import sys
import warnings


def main() -> int:
    try:
        import numpy as np
    except ImportError:
        print("ERROR: numpy is not installed. Run: pip install numpy scipy pandas")
        return 2

    with warnings.catch_warnings(record=True) as caught:
        warnings.simplefilter("always")
        from isotree import IsolationForest

        rng = np.random.default_rng(0)
        # 2000 normal points + 1 blatant outlier as the last row (index 2000).
        X = np.vstack([rng.normal(size=(2000, 10)), np.full((1, 10), 12.0)])
        model = IsolationForest(ndim=1, ntrees=200, nthreads=4)
        model.fit(X)
        scores = model.predict(X)

        omp_warnings = [
            str(w.message) for w in caught
            if "multi-thread" in str(w.message).lower()
        ]

    top = int(np.argmax(scores))
    print(f"isotree imported and fitted OK (requested threads: {model.nthreads})")
    print(f"most anomalous row index: {top} (expected 2000)")

    if top != 2000:
        print("FAIL: the known outlier was not the top-scored row.")
        return 1

    if omp_warnings:
        print("WARNING: this wheel was built WITHOUT multi-threading (OpenMP):")
        for msg in omp_warnings:
            print("   -", msg)
        print("It still works, just slower on large data.")
    else:
        print("multi-threading: enabled (no OpenMP warning)  OK")

    print("\nSMOKE TEST PASSED")
    return 0


if __name__ == "__main__":
    sys.exit(main())

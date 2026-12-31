"""Slow independent oracle for small batches. No MoonBit arithmetic is called here."""
from fractions import Fraction as Q
from itertools import combinations
from decimal import Decimal, localcontext
from collections import defaultdict
from math import isfinite
import csv
import io


def mean(xs):
    return sum(xs, Q(0)) / len(xs)


def sqrt_q(r):
    with localcontext() as ctx:
        ctx.prec = 100
        return (Decimal(r.numerator) / Decimal(r.denominator)).sqrt()


def solve(points):
    """Pairwise secant slopes weighted by horizontal separation squared."""
    slopes = [(v - u, (w - y) / (v - u)) for (u, y), (v, w)
              in combinations(points, 2) if v != u]
    a = sum(dx * dx * s for dx, s in slopes) / sum(dx * dx for dx, _ in slopes)
    b = mean([y - a * x for x, y in points])
    residuals = [y - (a*x + b) for x, y in points]
    sse = sum(r*r for r in residuals)
    my = mean([y for _, y in points])
    r2 = 1 - sse / sum((y-my)**2 for _, y in points)
    levels = defaultdict(list)
    for x, y in points:
        levels[x].append(y)
    pe = sum(sum((y-mean(ys))**2 for y in ys) for ys in levels.values())
    dpe = len(points) - len(levels)
    dlo = len(levels) - 2
    f = (sse-pe)*dpe/(pe*dlo) if pe and dlo and dpe else None
    return dict(slope=a, intercept=b, r2=r2, residuals=residuals, sse=sse,
                residual_sd=sqrt_q(sse/(len(points)-2)), pure_error_ss=pe,
                lack_of_fit_ss=sse-pe, lack_of_fit_f=f, df_pure_error=dpe,
                df_lack_of_fit=dlo, levels=len(levels))


def solve_wls(points, raw):
    """Rational projection after centering, independent of the integer normal equations."""
    w = [Q(x) for x in raw]
    assert all(v > 0 for v in w) and len(w) == len(points)
    n = len(points)
    denom = sum(w)
    rows = [(x, y, weight * n / denom) for (x, y), weight in zip(points, w, strict=True)]
    mx = sum(x * z for x, _, z in rows) / n
    my = sum(y * z for _, y, z in rows) / n
    a = sum(z * (x - mx) * (y - my) for x, y, z in rows) / sum(z * (x - mx)**2 for x, _, z in rows)
    b = my - a * mx
    residuals = [y - (a*x + b) for x, y, _ in rows]
    sse = sum(z * r*r for r, (_, _, z) in zip(residuals, rows, strict=True))
    r2 = 1 - sse / sum(z * (y-my)**2 for _, y, z in rows)
    assert sum(z * r for r, (_, _, z) in zip(residuals, rows)) == 0
    assert sum(x * z * r for r, (x, _, z) in zip(residuals, rows)) == 0
    levels = defaultdict(list)
    for x, y, weight in rows:
        levels[x].append((y, weight))
    # Compare to a second decomposition, directly around the per-level means.
    pe = lack = Q(0)
    for x, values in levels.items():
        s = sum(z for y, z in values)
        m = sum(y*z for y, z in values) / s
        pe += sum(z * (y - m)**2 for y, z in values)
        lack += s * (m - (a*x+b))**2
    assert pe + lack == sse
    dpe, dlo = n - len(levels), len(levels)-2
    f = lack * dpe / (pe * dlo) if pe and dpe and dlo else None
    return dict(slope=a, intercept=b, r2=r2, residuals=residuals, sse=sse,
                residual_sd=sqrt_q(sse/(n-2)), pure_error_ss=pe, lack_of_fit_ss=lack,
                lack_of_fit_f=f, df_pure_error=dpe, df_lack_of_fit=dlo, levels=len(levels))


def parse(text, weights=None):
    reader = csv.reader(io.StringIO(text.lstrip("\ufeff"), newline=""), skipinitialspace=True)
    expected = ["kind", "id", "concentration", "response"] + ([] if weights is None else ["weight"])
    assert [v.strip() for v in next(reader)] == expected
    standards, samples = [], []
    for row in reader:
        if not row or not any(field.strip() for field in row):
            continue
        assert len(row) == len(expected)
        kind, name, x, y = (v.strip() for v in row[:4])
        if weights is not None:
            if kind == "standard":
                weights.append(row[4].strip())
            else:
                assert not row[4].strip()
        if kind == "standard":
            standards.append((reader.line_num, name, Q(x), Q(y)))
        else:
            assert kind == "sample" and not x
            samples.append((reader.line_num, name, Q(y)))
    return standards, samples


def group_stats(values):
    n = len(values)
    if n == 0:
        return None, None, None
    m = mean(values)
    if n == 1:
        return m, None, None
    # Pairwise squared distances are independent of the production variance formula.
    variance = sum((u-v)**2 for u, v in combinations(values, 2))/(n*(n-1))
    return m, sqrt_q(variance), sqrt_q(variance*10000/(m*m)) if m else None


class Check:
    def __init__(self):
        self.n = 0
        self.max_ulp = 0.0
        self.max_abs = 0.0
        self.worst = ""

    def value(self, label, actual, expected):
        self.n += 1
        if expected is None:
            assert actual is None, (label, actual, expected)
            return
        try:
            ref = float(expected)
        except OverflowError:
            ref = float("inf")
        if not isfinite(ref) or (not ref and expected):
            assert actual is None, (label, actual, "expected absence")
            return
        assert actual is not None and isfinite(actual), (label, actual, ref)
        error = abs(float(actual)-ref)
        # Adjacent spacings differ at powers of two. Compare representable
        # steps directly, merging the two signed encodings of zero.
        import struct
        def ordered(x):
            bits = struct.unpack(">Q", struct.pack(">d", abs(x)))[0]
            return -bits if x < 0 else bits
        distance = abs(ordered(float(actual)) - ordered(ref))
        if distance > self.max_ulp:
            self.max_ulp, self.worst = distance, label
        self.max_abs = max(self.max_abs, error)
        assert distance <= 1, (label, actual, ref, distance)

    def verify(self, text, batch, limit, count, label):
        weighted = "weighting" in batch["trace"]
        weights = [] if weighted else None
        standards, samples = parse(text, weights)
        pts = [(x, y) for _, _, x, y in standards]
        if weighted:
            assert batch["schema_version"] == "0.3.0"
            assert batch["trace"]["weighting"] == dict(model="wls", weights=weights, normalization="mean_one")
            model = solve_wls(pts, weights)
        else:
            assert batch["schema_version"] == "0.2.0"
            model = solve(pts)
        a, b = model["slope"], model["intercept"]
        lo, hi = min(p[2] for p in standards), max(p[2] for p in standards)

        def test(key, actual, expected):
            self.value(f"{label}/{key}", actual, expected)

        assert batch["min_replicates"] == count
        test("limit", batch["rsd_limit_percent"], limit)
        fit = batch["fit"]
        assert fit["n"] == len(standards)
        for key in ("slope", "intercept", "r2"):
            test(key, fit[key], model[key])
        test("min_x", fit["min_x"], lo)
        test("max_x", fit["max_x"], hi)
        diagnostics = batch["trace"]["diagnostics"]
        for key in ("sse", "residual_sd", "pure_error_ss", "lack_of_fit_ss",
                    "lack_of_fit_f", "df_pure_error", "df_lack_of_fit", "levels"):
            test(key, diagnostics.get(key), model[key])
        for i, ((row, name, x, y), point) in enumerate(zip(standards, batch["standards"], strict=True)):
            assert (row, name) == (point["row"], point["id"])
            for key, expected in (("concentration", x), ("observed", y),
                                  ("predicted", a*x+b), ("residual", model["residuals"][i])):
                test(f"{row}/{key}", point[key], expected)

        totals, groups = defaultdict(int), defaultdict(list)
        for (row, name, y), result, trace in zip(samples, batch["samples"], batch["trace"]["decisions"], strict=True):
            estimate = (y-b)/a
            raw = (float(y) - float(fit["intercept"])) / float(fit["slope"])
            inside = lo <= estimate <= hi
            position = ("below_range" if estimate < lo else "above_range" if estimate > hi
                        else "lower_endpoint" if estimate == lo else "upper_endpoint" if estimate == hi
                        else "interior")
            assert trace["position"] == position, (label, row, trace, position)
            changed = (float(lo) <= raw <= float(hi)) != inside
            assert trace["classification_changed"] == changed
            flag = ("non_finite" if not isfinite(raw) else "out_of_range" if not inside
                    else "numeric_underflow" if estimate and float(estimate) == 0 else "ok")
            ok = flag == "ok"
            reason = (flag if flag in {"non_finite","numeric_underflow"} else "exact_extrapolation" if not inside
                      else "roundoff_recovered" if changed else "rounded_inverse" if float(estimate) != raw else "in_range")
            assert trace["reason"] == reason, (label, row, trace, reason)
            assert result["row"] == trace["row"] == row and result["sample_id"] == name
            test(f"{row}/response", result["response"], y)
            test(f"{row}/raw", result.get("concentration"),
                 (float(y) - float(fit["intercept"])) / float(fit["slope"]))
            test(f"{row}/estimate", trace.get("estimate"), estimate)
            test(f"{row}/used", trace.get("used"), estimate if ok else None)
            assert result["valid"] == ok, (row, y, estimate, result)
            assert result["flag"] == flag
            totals[name] += 1
            if ok:
                groups[name].append(estimate)
        for name, result in zip(totals, batch["quality"], strict=True):
            xs = groups[name]
            assert result["sample_id"] == name
            assert result["n_valid"] == len(xs) and result["n_total"] == totals[name]
            m, sd, rsd = group_stats(xs)
            for field, value in (("mean", m), ("sd", sd), ("rsd_percent", rsd)):
                test(f"{name}/{field}", result.get(field), value)
            flags = []
            if len(xs) < totals[name]:
                flags.append("invalid_replicates")
            if len(xs) < count:
                flags.append("insufficient_replicates")
            if len(xs) >= 2 and m == 0:
                flags.append("undefined_rsd")
            if rsd is not None and rsd > Decimal(str(limit)):
                flags.append("rsd_above_limit")
            assert result["flags"] == flags, (label, name, flags, result)
        return model

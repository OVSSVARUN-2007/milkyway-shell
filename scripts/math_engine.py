#!/usr/bin/env python3
"""Comprehensive Pure-Python Symbolic Calculus, Linear Algebra, Algebra & Geometry Engine.

Zero external dependencies required (fast <2ms startup for live keystroke evaluation in
Quickshell Launcher & Rofi), with optional seamless fallback to SymPy if installed.

Covers:
- Calculus: differentiation (1st/n-th, chain/product/quotient, partial, gradient, divergence, curl),
  indefinite & definite integrals (power, trig, exp/log, u-substitution, integration by parts,
  partial fractions, adaptive Gauss-Kronrod numeric fallback), limits (L'Hopital, 1^inf, +/-inf),
  Taylor/Maclaurin series, summations/products, and 1st/2nd-order constant-coeff ODEs.
- Linear Algebra: exact Fraction + complex matrices & vectors (det, inv, rref, rank, trace,
  transpose, adjugate, nullspace, LU, QR, charpoly, eigenvalues, eigenvectors, dot, cross,
  norm, proj, angle, linear systems Ax = b).
- Classical & Coordinate Geometry (2D/3D): distances, midpoints, section formula, lines,
  intersections, point-to-line/plane distance, triangle centers (centroid, circumcenter,
  incenter, orthocenter), Heron/SAS triangles, circles (center-radius, 3-point, general form,
  tangents), conics (parabola, ellipse, hyperbola), polar/spherical/cylindrical transforms,
  regular polygons, sectors, and 3D solids (sphere, cylinder, cone, frustum, cuboid, torus, etc.).
- Algebra & Arithmetic: exact rationals, complex numbers, expand, simplify, polynomial factoring,
  linear/quadratic/cubic equations, simultaneous linear systems, gcd/lcm/primes/combinatorics.
"""

from __future__ import annotations

import ast
import cmath
from dataclasses import dataclass
from fractions import Fraction
import math
import re
from typing import Any


MAX_NODES = 1200


# =============================================================================
# Scalar & Complex Formatting Helpers
# =============================================================================

def _snap_float(x: float, tol: float = 1e-10) -> float:
    if math.isnan(x) or math.isinf(x):
        return x
    r = round(x)
    if abs(x - r) < tol:
        return float(int(r))
    return 0.0 if abs(x) < tol else x


def fmt_real(v: Any, digits: int = 10) -> str:
    if isinstance(v, bool):
        return str(v)
    if isinstance(v, int):
        return str(v)
    if isinstance(v, Fraction):
        return str(v.numerator) if v.denominator == 1 else f"{v.numerator}/{v.denominator}"
    if isinstance(v, complex):
        return fmt_complex(v, digits)
    x = float(v)
    if math.isnan(x):
        return "NaN"
    if math.isinf(x):
        return "∞" if x > 0 else "-∞"
    x = _snap_float(x)
    if x == int(x) and abs(x) < 1e15:
        return str(int(x))
    return f"{x:.{digits}g}"


def fmt_complex(z: complex, digits: int = 8) -> str:
    re_p = _snap_float(z.real)
    im_p = _snap_float(z.imag)
    if abs(im_p) < 1e-10:
        return fmt_real(re_p, digits)
    if abs(re_p) < 1e-10:
        if abs(im_p - 1.0) < 1e-10:
            return "i"
        if abs(im_p + 1.0) < 1e-10:
            return "-i"
        return f"{fmt_real(im_p, digits)}i"
    sign = " + " if im_p >= 0 else " - "
    im_abs = abs(im_p)
    im_str = "i" if abs(im_abs - 1.0) < 1e-10 else f"{fmt_real(im_abs, digits)}i"
    return f"{fmt_real(re_p, digits)}{sign}{im_str}"


def _as_fraction(v: Any) -> Fraction | None:
    if isinstance(v, Fraction):
        return v
    if isinstance(v, int):
        return Fraction(v)
    return None


def _num_val(v: Any) -> float:
    return float(v)


def _is_zero_val(v: Any) -> bool:
    if isinstance(v, Fraction):
        return v == 0
    if isinstance(v, complex):
        return abs(v) < 1e-10
    return abs(float(v)) < 1e-11


def _is_one_val(v: Any) -> bool:
    if isinstance(v, Fraction):
        return v == 1
    if isinstance(v, complex):
        return abs(v - 1) < 1e-10
    return abs(float(v) - 1.0) < 1e-11


def _is_neg_one_val(v: Any) -> bool:
    if isinstance(v, Fraction):
        return v == -1
    return abs(float(v) + 1.0) < 1e-11


def _rationalize(x: float, max_den: int = 10000, tol: float = 1e-9) -> Fraction | None:
    if math.isnan(x) or math.isinf(x):
        return None
    f = Fraction(x).limit_denominator(max_den)
    if abs(float(f) - x) < tol:
        return f
    return None


# =============================================================================
# Symbolic AST Representation
# =============================================================================

class Expr:
    def evalf(self, env: dict[str, Any]) -> Any:
        raise NotImplementedError

    def vars(self) -> set[str]:
        raise NotImplementedError

    def node_count(self) -> int:
        return 1

    def __add__(self, other: Any) -> "Expr":
        return simplify(Add((self, _to_expr(other))))

    def __radd__(self, other: Any) -> "Expr":
        return simplify(Add((_to_expr(other), self)))

    def __sub__(self, other: Any) -> "Expr":
        return simplify(Add((self, Mul((Num(Fraction(-1)), _to_expr(other))))))

    def __rsub__(self, other: Any) -> "Expr":
        return simplify(Add((_to_expr(other), Mul((Num(Fraction(-1)), self)))))

    def __neg__(self) -> "Expr":
        return simplify(Mul((Num(Fraction(-1)), self)))

    def __mul__(self, other: Any) -> "Expr":
        return simplify(Mul((self, _to_expr(other))))

    def __rmul__(self, other: Any) -> "Expr":
        return simplify(Mul((_to_expr(other), self)))

    def __truediv__(self, other: Any) -> "Expr":
        return simplify(Mul((self, Pow(_to_expr(other), Num(Fraction(-1))))))

    def __rtruediv__(self, other: Any) -> "Expr":
        return simplify(Mul((_to_expr(other), Pow(self, Num(Fraction(-1))))))

    def __pow__(self, other: Any) -> "Expr":
        return simplify(Pow(self, _to_expr(other)))

    def __rpow__(self, other: Any) -> "Expr":
        return simplify(Pow(_to_expr(other), self))


@dataclass(frozen=True)
class Num(Expr):
    val: Fraction | float | complex

    def evalf(self, env: dict[str, Any]) -> Any:
        if isinstance(self.val, Fraction):
            return float(self.val)
        return self.val

    def vars(self) -> set[str]:
        return set()


@dataclass(frozen=True)
class Sym(Expr):
    name: str

    def evalf(self, env: dict[str, Any]) -> Any:
        if self.name in env:
            return env[self.name]
        if self.name == "pi":
            return math.pi
        if self.name == "e":
            return math.e
        if self.name == "tau":
            return math.tau
        if self.name == "i":
            return 1j
        if self.name == "inf":
            return math.inf
        raise ValueError(f"Unbound symbol: {self.name}")

    def vars(self) -> set[str]:
        if self.name in ("pi", "e", "tau", "i", "inf"):
            return set()
        return {self.name}


@dataclass(frozen=True)
class Add(Expr):
    terms: tuple[Expr, ...]

    def evalf(self, env: dict[str, Any]) -> Any:
        total = 0.0
        for t in self.terms:
            total = total + t.evalf(env)
        return total

    def vars(self) -> set[str]:
        out: set[str] = set()
        for t in self.terms:
            out |= t.vars()
        return out

    def node_count(self) -> int:
        return 1 + sum(t.node_count() for t in self.terms)


@dataclass(frozen=True)
class Mul(Expr):
    factors: tuple[Expr, ...]

    def evalf(self, env: dict[str, Any]) -> Any:
        prod = 1.0
        for f in self.factors:
            prod = prod * f.evalf(env)
        return prod

    def vars(self) -> set[str]:
        out: set[str] = set()
        for f in self.factors:
            out |= f.vars()
        return out

    def node_count(self) -> int:
        return 1 + sum(f.node_count() for f in self.factors)


@dataclass(frozen=True)
class Pow(Expr):
    base: Expr
    exp: Expr

    def evalf(self, env: dict[str, Any]) -> Any:
        b = self.base.evalf(env)
        e = self.exp.evalf(env)
        if isinstance(b, complex) or isinstance(e, complex):
            return b ** e
        if b < 0 and abs(e - round(e)) > 1e-10:
            # Handle odd roots cleanly for negative real bases when denominator is odd
            frac = _rationalize(e, 64, 1e-10)
            if frac and frac.denominator % 2 == 1:
                mag = (-b) ** float(frac)
                return -mag if frac.numerator % 2 == 1 else mag
            return complex(b) ** e
        return b ** e

    def vars(self) -> set[str]:
        return self.base.vars() | self.exp.vars()

    def node_count(self) -> int:
        return 1 + self.base.node_count() + self.exp.node_count()


@dataclass(frozen=True)
class Func(Expr):
    name: str
    args: tuple[Expr, ...]

    def evalf(self, env: dict[str, Any]) -> Any:
        vals = [a.evalf(env) for a in self.args]
        v = vals[0]
        fn = self.name
        use_c = isinstance(v, complex)
        if not use_c:
            try:
                if fn == "sin":
                    return math.sin(v)
                if fn == "cos":
                    return math.cos(v)
                if fn == "tan":
                    return math.tan(v)
                if fn == "csc":
                    return 1.0 / math.sin(v)
                if fn == "sec":
                    return 1.0 / math.cos(v)
                if fn == "cot":
                    return 1.0 / math.tan(v)
                if fn == "asin":
                    return math.asin(v)
                if fn == "acos":
                    return math.acos(v)
                if fn == "atan":
                    return math.atan(v)
                if fn == "atan2" and len(vals) == 2:
                    return math.atan2(vals[0], vals[1])
                if fn == "sinh":
                    return math.sinh(v)
                if fn == "cosh":
                    return math.cosh(v)
                if fn == "tanh":
                    return math.tanh(v)
                if fn == "asinh":
                    return math.asinh(v)
                if fn == "acosh":
                    return math.acosh(v)
                if fn == "atanh":
                    return math.atanh(v)
                if fn == "exp":
                    return math.exp(v)
                if fn == "ln":
                    return math.log(v)
                if fn == "log":
                    return math.log(vals[0], vals[1]) if len(vals) == 2 else math.log10(v)
                if fn == "log10":
                    return math.log10(v)
                if fn == "log2":
                    return math.log2(v)
                if fn == "sqrt":
                    if v < 0:
                        return cmath.sqrt(v)
                    return math.sqrt(v)
                if fn == "cbrt":
                    return math.copysign(abs(v) ** (1.0 / 3.0), v)
                if fn == "abs":
                    return abs(v)
                if fn == "floor":
                    return math.floor(v)
                if fn == "ceil":
                    return math.ceil(v)
                if fn == "round":
                    return round(v)
                if fn in ("fact", "factorial"):
                    if v >= 0 and abs(v - round(v)) < 1e-10 and v <= 170:
                        return float(math.factorial(int(round(v))))
                    return math.gamma(v + 1.0)
                if fn == "gamma":
                    return math.gamma(v)
                if fn == "erf":
                    return math.erf(v)
                if fn == "deg":
                    return math.degrees(v)
                if fn == "rad":
                    return math.radians(v)
                if fn == "sign":
                    return 0.0 if v == 0 else (1.0 if v > 0 else -1.0)
                if fn == "ncr" and len(vals) == 2:
                    return float(math.comb(int(round(vals[0])), int(round(vals[1]))))
                if fn == "npr" and len(vals) == 2:
                    return float(math.perm(int(round(vals[0])), int(round(vals[1]))))
                if fn == "gcd" and len(vals) >= 2:
                    return float(math.gcd(*(int(round(x)) for x in vals)))
                if fn == "lcm" and len(vals) >= 2:
                    return float(math.lcm(*(int(round(x)) for x in vals)))
            except ValueError:
                use_c = True
        if use_c:
            z = complex(v)
            cmap = {
                "sin": cmath.sin, "cos": cmath.cos, "tan": cmath.tan,
                "asin": cmath.asin, "acos": cmath.acos, "atan": cmath.atan,
                "sinh": cmath.sinh, "cosh": cmath.cosh, "tanh": cmath.tanh,
                "asinh": cmath.asinh, "acosh": cmath.acosh, "atanh": cmath.atanh,
                "exp": cmath.exp, "ln": cmath.log, "log10": cmath.log10, "sqrt": cmath.sqrt,
            }
            if fn in cmap:
                return cmap[fn](z)
            if fn == "log":
                return cmath.log(complex(vals[0]), complex(vals[1])) if len(vals) == 2 else cmath.log10(z)
            if fn == "abs":
                return abs(z)
            if fn == "arg":
                return cmath.phase(z)
            if fn in ("re", "real"):
                return z.real
            if fn in ("im", "imag"):
                return z.imag
            if fn == "conj":
                return z.conjugate()
        raise ValueError(f"Unsupported function: {fn}")

    def vars(self) -> set[str]:
        out: set[str] = set()
        for a in self.args:
            out |= a.vars()
        return out

    def node_count(self) -> int:
        return 1 + sum(a.node_count() for a in self.args)


ZERO = Num(Fraction(0))
ONE = Num(Fraction(1))
NEG_ONE = Num(Fraction(-1))


def _to_expr(v: Any) -> Expr:
    if isinstance(v, Expr):
        return v
    if isinstance(v, int):
        return Num(Fraction(v))
    if isinstance(v, Fraction):
        return Num(v)
    if isinstance(v, (float, complex)):
        return Num(v)
    raise TypeError(f"Cannot convert {type(v)} to Expr")


def _combine_scalar(a: Any, b: Any, op: str) -> Fraction | float | complex:
    fa, fb = _as_fraction(a), _as_fraction(b)
    if op == "+":
        if fa is not None and fb is not None:
            return fa + fb
        return a + b
    if op == "*":
        if fa is not None and fb is not None:
            return fa * fb
        return a * b
    if op == "**":
        if fa is not None and fb is not None and fb.denominator == 1:
            if fb >= 0 and fb.numerator <= 200:
                return fa ** fb.numerator
            if fb < 0 and fa != 0 and (-fb.numerator) <= 200:
                return fa ** fb.numerator
        if isinstance(a, (Fraction, int, float)) and a < 0 and isinstance(b, (Fraction, float)) and not _is_int_val(b):
            return complex(a) ** float(b)
        return float(a) ** float(b) if not (isinstance(a, complex) or isinstance(b, complex)) else a ** b
    raise ValueError(op)


def _is_int_val(v: Any) -> bool:
    if isinstance(v, int):
        return True
    if isinstance(v, Fraction):
        return v.denominator == 1
    if isinstance(v, float):
        return not math.isnan(v) and not math.isinf(v) and abs(v - round(v)) < 1e-11
    return False


# =============================================================================
# Simplifier & Expander
# =============================================================================

def _split_coeff_core(term: Expr) -> tuple[Fraction | float | complex, Expr]:
    if isinstance(term, Num):
        return term.val, ONE
    if isinstance(term, Mul):
        if term.factors and isinstance(term.factors[0], Num):
            rest = term.factors[1:]
            if not rest:
                return term.factors[0].val, ONE
            core = rest[0] if len(rest) == 1 else Mul(rest)
            return term.factors[0].val, core
    return Fraction(1), term


def _factor_sort_key(e: Expr) -> tuple[int, str]:
    if isinstance(e, Num):
        return (0, "")
    if isinstance(e, Sym):
        return (1 if e.name in ("pi", "e", "tau", "i") else 2, e.name)
    if isinstance(e, Pow) and isinstance(e.base, Sym):
        return (2, e.base.name)
    return (3, repr(e))


def _term_sort_key(e: Expr) -> tuple[int, int, str]:
    _, core = _split_coeff_core(e)
    if core == ONE:
        return (3, 0, "")
    if isinstance(core, Sym):
        return (1, -1, core.name)
    if isinstance(core, Pow) and isinstance(core.base, Sym) and isinstance(core.exp, Num) and isinstance(core.exp.val, Fraction):
        return (0, -int(core.exp.val.numerator), core.base.name)
    return (2, 0, repr(core))


def _simplify_pow(b: Expr, e: Expr) -> Expr:
    if isinstance(e, Num):
        if _is_zero_val(e.val):
            return ONE
        if _is_one_val(e.val):
            return b
    if isinstance(b, Num):
        if _is_one_val(b.val):
            return ONE
        if _is_zero_val(b.val):
            if isinstance(e, Num) and not isinstance(e.val, complex) and float(e.val) > 0:
                return ZERO
    if isinstance(b, Num) and isinstance(e, Num):
        # Keep non-integer rational roots symbolic unless clean (e.g. 8^(1/2) -> 2*sqrt(2))
        if isinstance(b.val, Fraction) and isinstance(e.val, Fraction) and e.val.denominator != 1:
            if e.val == Fraction(1, 2) and b.val > 0:
                num_out, num_in = _extract_sqrt_int(b.val.numerator)
                den_out, den_in = _extract_sqrt_int(b.val.denominator)
                if num_in == 1 and den_in == 1:
                    return Num(Fraction(num_out, den_out))
            if e.val == Fraction(-1, 2) and b.val > 0:
                num_out, num_in = _extract_sqrt_int(b.val.numerator)
                den_out, den_in = _extract_sqrt_int(b.val.denominator)
                if num_in == 1 and den_in == 1:
                    return Num(Fraction(den_out, num_out))
        else:
            try:
                return Num(_combine_scalar(b.val, e.val, "**"))
            except Exception:
                pass
    if isinstance(b, Pow):
        if (isinstance(b.exp, Num) and _is_int_val(b.exp.val)) or (isinstance(e, Num) and _is_int_val(e.val)):
            return simplify(Pow(b.base, simplify(Mul((b.exp, e)))))
    if isinstance(b, Mul) and isinstance(e, Num) and _is_int_val(e.val):
        return simplify(Mul(tuple(simplify(Pow(f, e)) for f in b.factors)))
    return Pow(b, e)


def _extract_sqrt_int(n: int) -> tuple[int, int]:
    if n <= 1:
        return (n, 1)
    out = 1
    rem = n
    d = 2
    while d * d <= rem:
        while rem % (d * d) == 0:
            out *= d
            rem //= d * d
        d += 1 if d == 2 else 2
    return (out, rem)


def _simplify_func(name: str, args: tuple[Expr, ...]) -> Expr:
    a = args[0] if args else ZERO
    if len(args) == 1 and isinstance(a, Num):
        v = a.val
        if name == "exp" and _is_zero_val(v):
            return ONE
        if name == "ln" and _is_one_val(v):
            return ZERO
        if name == "sin" and _is_zero_val(v):
            return ZERO
        if name == "cos" and _is_zero_val(v):
            return ONE
        if name == "tan" and _is_zero_val(v):
            return ZERO
        if name == "asin" and _is_zero_val(v):
            return ZERO
        if name == "acos" and _is_one_val(v):
            return ZERO
        if name == "atan" and _is_zero_val(v):
            return ZERO
        if name == "sinh" and _is_zero_val(v):
            return ZERO
        if name == "cosh" and _is_zero_val(v):
            return ONE
        if name == "tanh" and _is_zero_val(v):
            return ZERO
        if name == "sqrt" and isinstance(v, Fraction) and v >= 0:
            no, ni = _extract_sqrt_int(v.numerator)
            do, di = _extract_sqrt_int(v.denominator)
            if ni == 1 and di == 1:
                return Num(Fraction(no, do))
            if ni == 1:
                return simplify(Mul((Num(Fraction(no, do * di)), Func("sqrt", (Num(Fraction(di)),)))))
            if di == 1:
                base_sqrt = Func("sqrt", (Num(Fraction(ni)),))
                return simplify(Mul((Num(Fraction(no, do)), base_sqrt)))
        if name == "abs" and not isinstance(v, complex):
            return Num(abs(v))
    if name == "ln" and isinstance(a, Sym) and a.name == "e":
        return ONE
    if name == "ln" and isinstance(a, Func) and a.name == "exp":
        return a.args[0]
    if name == "exp" and isinstance(a, Func) and a.name == "ln":
        return a.args[0]
    if name == "sqrt":
        if isinstance(a, Pow) and isinstance(a.exp, Num) and a.exp.val == Fraction(2):
            return Func("abs", (a.base,))
        return Pow(a, Num(Fraction(1, 2)))
    if name == "cbrt":
        return Pow(a, Num(Fraction(1, 3)))
    if name == "log" and len(args) == 1:
        return simplify(Mul((Func("ln", (a,)), Pow(Func("ln", (Num(Fraction(10)),)), NEG_ONE))))
    if name == "log10" and len(args) == 1:
        if isinstance(a, Num) and isinstance(a.val, Fraction) and a.val > 0:
            # Check exact integer power of 10
            num, den = a.val.numerator, a.val.denominator
            if den == 1 and num >= 1:
                p, k = 1, 0
                while p < num:
                    p *= 10
                    k += 1
                if p == num:
                    return Num(Fraction(k))
    if name == "sin" and isinstance(a, Mul) and any(isinstance(f, Sym) and f.name == "pi" for f in a.factors):
        # Exact multiples of pi/n
        rest = [f for f in a.factors if not (isinstance(f, Sym) and f.name == "pi")]
        if len(rest) == 1 and isinstance(rest[0], Num) and isinstance(rest[0].val, Fraction):
            r = rest[0].val % 2
            if r in (0, 1):
                return ZERO
            if r == Fraction(1, 2):
                return ONE
            if r == Fraction(3, 2):
                return NEG_ONE
            if r in (Fraction(1, 6), Fraction(5, 6)):
                return Num(Fraction(1, 2))
            if r in (Fraction(7, 6), Fraction(11, 6)):
                return Num(Fraction(-1, 2))
    if name == "cos" and isinstance(a, Mul) and any(isinstance(f, Sym) and f.name == "pi" for f in a.factors):
        rest = [f for f in a.factors if not (isinstance(f, Sym) and f.name == "pi")]
        if len(rest) == 1 and isinstance(rest[0], Num) and isinstance(rest[0].val, Fraction):
            r = rest[0].val % 2
            if r == 0:
                return ONE
            if r == 1:
                return NEG_ONE
            if r in (Fraction(1, 2), Fraction(3, 2)):
                return ZERO
            if r in (Fraction(1, 3), Fraction(5, 3)):
                return Num(Fraction(1, 2))
            if r in (Fraction(2, 3), Fraction(4, 3)):
                return Num(Fraction(-1, 2))
    return Func(name, args)


def simplify(expr: Expr, _depth: int = 0) -> Expr:
    if _depth > 80 or expr.node_count() > MAX_NODES:
        return expr
    if isinstance(expr, (Num, Sym)):
        return expr
    if isinstance(expr, Pow):
        b = simplify(expr.base, _depth + 1)
        e = simplify(expr.exp, _depth + 1)
        return _simplify_pow(b, e)
    if isinstance(expr, Func):
        sargs = tuple(simplify(a, _depth + 1) for a in expr.args)
        return _simplify_func(expr.name, sargs)
    if isinstance(expr, Mul):
        flat: list[Expr] = []
        for f in expr.factors:
            sf = simplify(f, _depth + 1)
            if isinstance(sf, Mul):
                flat.extend(sf.factors)
            else:
                flat.append(sf)
        num_acc: Fraction | float | complex = Fraction(1)
        pows: dict[Expr, Expr] = {}
        for f in flat:
            if isinstance(f, Num):
                if _is_zero_val(f.val):
                    return ZERO
                num_acc = _combine_scalar(num_acc, f.val, "*")
            elif isinstance(f, Pow):
                pows[f.base] = simplify(Add((pows[f.base], f.exp)), _depth + 1) if f.base in pows else f.exp
            else:
                pows[f] = simplify(Add((pows[f], ONE)), _depth + 1) if f in pows else ONE
        if _is_zero_val(num_acc):
            return ZERO
        factors_out: list[Expr] = []
        if not _is_one_val(num_acc):
            factors_out.append(Num(num_acc))
        for base, exp in pows.items():
            sp = _simplify_pow(base, exp)
            if isinstance(sp, Num):
                factors_out_num = sp.val
                if factors_out and isinstance(factors_out[0], Num):
                    factors_out[0] = Num(_combine_scalar(factors_out[0].val, factors_out_num, "*"))
                    if _is_one_val(factors_out[0].val):
                        factors_out.pop(0)
                elif not _is_one_val(factors_out_num):
                    factors_out.insert(0, Num(factors_out_num))
                continue
            if _is_zero_val(sp.val) if isinstance(sp, Num) else False:
                return ZERO
            factors_out.append(sp)
        if not factors_out:
            return ONE
        if len(factors_out) == 1:
            return factors_out[0]
        # Distribute single scalar over single sum only? No, keep canonical Mul unless single numeric * Add?
        num_head = factors_out[0] if isinstance(factors_out[0], Num) else None
        tail = sorted(factors_out[1:] if num_head else factors_out, key=_factor_sort_key)
        res_factors = ([num_head] if num_head else []) + tail
        if len(res_factors) == 1:
            return res_factors[0]
        return Mul(tuple(res_factors))
    if isinstance(expr, Add):
        flat_t: list[Expr] = []
        for t in expr.terms:
            st = simplify(t, _depth + 1)
            if isinstance(st, Add):
                flat_t.extend(st.terms)
            else:
                flat_t.append(st)
        num_sum: Fraction | float | complex = Fraction(0)
        groups: dict[Expr, Fraction | float | complex] = {}
        for t in flat_t:
            c, core = _split_coeff_core(t)
            if core == ONE:
                num_sum = _combine_scalar(num_sum, c, "+")
            else:
                groups[core] = _combine_scalar(groups.get(core, Fraction(0)), c, "+")
        terms_out: list[Expr] = []
        for core, c in groups.items():
            if _is_zero_val(c):
                continue
            if _is_one_val(c):
                terms_out.append(core)
            else:
                terms_out.append(simplify(Mul((Num(c), core)), _depth + 1))
        if not _is_zero_val(num_sum):
            terms_out.append(Num(num_sum))
        if not terms_out:
            return ZERO
        if len(terms_out) == 1:
            return terms_out[0]
        terms_out.sort(key=_term_sort_key)
        return Add(tuple(terms_out))
    return expr


def _mul_pair_expand(a_expr: Expr, b_expr: Expr) -> Expr:
    a_terms = a_expr.terms if isinstance(a_expr, Add) else (a_expr,)
    b_terms = b_expr.terms if isinstance(b_expr, Add) else (b_expr,)
    if len(a_terms) * len(b_terms) > 250:
        return simplify(Mul((a_expr, b_expr)))
    prod_terms = [simplify(Mul((a, b))) for a in a_terms for b in b_terms]
    return simplify(Add(tuple(prod_terms)))


def expand(expr: Expr, _depth: int = 0) -> Expr:
    if _depth > 25 or expr.node_count() > MAX_NODES:
        return simplify(expr)
    e = simplify(expr)
    if isinstance(e, Add):
        return simplify(Add(tuple(expand(t, _depth + 1) for t in e.terms)))
    if isinstance(e, Pow) and isinstance(e.exp, Num) and _is_int_val(e.exp.val):
        n = int(round(float(e.exp.val)))
        if 1 < n <= 12:
            base_ex = expand(e.base, _depth + 1)
            acc: Expr = ONE
            for _ in range(n):
                acc = _mul_pair_expand(acc, base_ex)
            return simplify(acc)
    if isinstance(e, Mul):
        acc: Expr = ONE
        for f in e.factors:
            ef = expand(f, _depth + 1)
            acc = _mul_pair_expand(acc, ef)
        return simplify(acc)
    return e


def subst(expr: Expr, mapping: dict[str, Expr]) -> Expr:
    if isinstance(expr, Num):
        return expr
    if isinstance(expr, Sym):
        return mapping.get(expr.name, expr)
    if isinstance(expr, Add):
        return simplify(Add(tuple(subst(t, mapping) for t in expr.terms)))
    if isinstance(expr, Mul):
        return simplify(Mul(tuple(subst(f, mapping) for f in expr.factors)))
    if isinstance(expr, Pow):
        return simplify(Pow(subst(expr.base, mapping), subst(expr.exp, mapping)))
    if isinstance(expr, Func):
        return simplify(Func(expr.name, tuple(subst(a, mapping) for a in expr.args)))
    return expr


# =============================================================================
# Pretty Expression Formatter
# =============================================================================

def _split_num_den(m: Mul) -> tuple[Fraction | float | complex, list[Expr], list[Expr]]:
    coeff: Fraction | float | complex = Fraction(1)
    num: list[Expr] = []
    den: list[Expr] = []
    for f in m.factors:
        if isinstance(f, Num):
            if isinstance(f.val, Fraction):
                coeff = _combine_scalar(coeff, f.val, "*")
            else:
                coeff = _combine_scalar(coeff, f.val, "*")
        elif isinstance(f, Pow) and isinstance(f.exp, Num) and not isinstance(f.exp.val, complex) and float(f.exp.val) < 0:
            pos_exp = Num(_combine_scalar(Fraction(-1), f.exp.val, "*"))
            den.append(f.base if _is_one_val(pos_exp.val) else Pow(f.base, pos_exp))
        else:
            num.append(f)
    return coeff, num, den


def _fmt_mul_list(parts: list[str]) -> str:
    if not parts:
        return "1"
    return "*".join(parts)


def to_str(expr: Expr, parent_prec: int = 0) -> str:
    # Precedence: Add=1, Mul=2, Pow=3, Atom=4
    if isinstance(expr, Num):
        s = fmt_real(expr.val)
        if parent_prec >= 2 and (s.startswith("-") or "/" in s):
            return f"({s})"
        return s
    if isinstance(expr, Sym):
        return "π" if expr.name == "pi" else ("∞" if expr.name == "inf" else expr.name)
    if isinstance(expr, Func):
        if expr.name == "exp" and len(expr.args) == 1:
            return f"e^({to_str(expr.args[0], 0)})" if not isinstance(expr.args[0], (Num, Sym)) or (isinstance(expr.args[0], Num) and isinstance(expr.args[0].val, Fraction) and expr.args[0].val.denominator != 1) else f"e^{to_str(expr.args[0], 4)}"
        if expr.name == "abs" and len(expr.args) == 1:
            return f"|{to_str(expr.args[0], 0)}|"
        return f"{expr.name}({', '.join(to_str(a, 0) for a in expr.args)})"
    if isinstance(expr, Pow):
        if isinstance(expr.exp, Num) and expr.exp.val == Fraction(1, 2):
            return f"sqrt({to_str(expr.base, 0)})"
        b_s = to_str(expr.base, 4 if isinstance(expr.base, (Num, Sym, Func)) else 3)
        if isinstance(expr.base, (Add, Mul, Pow)) or (isinstance(expr.base, Num) and (float(expr.base.val) < 0 or (isinstance(expr.base.val, Fraction) and expr.base.val.denominator != 1))):
            b_s = f"({to_str(expr.base, 0)})"
        e_s = to_str(expr.exp, 0)
        if not (isinstance(expr.exp, Sym) or (isinstance(expr.exp, Num) and not (isinstance(expr.exp.val, Fraction) and expr.exp.val.denominator != 1) and float(expr.exp.val) >= 0)):
            e_s = f"({e_s})"
        s = f"{b_s}^{e_s}"
        return f"({s})" if parent_prec > 3 else s
    if isinstance(expr, Mul):
        coeff, num, den = _split_num_den(expr)
        sign = ""
        if not isinstance(coeff, complex) and float(coeff) < 0:
            sign = "-"
            coeff = _combine_scalar(Fraction(-1), coeff, "*")
        c_num_str = ""
        c_den_str = ""
        if isinstance(coeff, Fraction):
            if coeff.numerator != 1 or (not num and coeff.denominator != 1):
                c_num_str = str(coeff.numerator)
            if coeff.denominator != 1:
                c_den_str = str(coeff.denominator)
        elif not _is_one_val(coeff):
            c_num_str = fmt_real(coeff)

        num_parts = ([c_num_str] if c_num_str else []) + [to_str(x, 2) for x in num]
        num_str = _fmt_mul_list(num_parts) if num_parts else "1"

        den_parts = [to_str(x, 2) for x in den] + ([c_den_str] if c_den_str else [])
        if den_parts:
            den_str = _fmt_mul_list(den_parts)
            if len(den_parts) > 1 or (den and isinstance(den[0], Add)):
                den_str = f"({den_str})"
            if len(num_parts) > 1 and parent_prec > 2:
                res = f"{sign}({num_str})/{den_str}"
            else:
                res = f"{sign}{num_str}/{den_str}"
        else:
            res = f"{sign}{num_str}"
        return f"({res})" if parent_prec > 2 and (den_parts or sign) else res
    if isinstance(expr, Add):
        parts: list[str] = []
        for idx, t in enumerate(expr.terms):
            ts = to_str(t, 1)
            if idx == 0:
                parts.append(ts)
            else:
                if ts.startswith("-"):
                    parts.append(f"- {ts[1:]}")
                else:
                    parts.append(f"+ {ts}")
        s = " ".join(parts)
        return f"({s})" if parent_prec >= 2 else s
    return repr(expr)


# =============================================================================
# Parser with Implicit Multiplication & Natural Language Support
# =============================================================================

FUNC_NAMES = {
    "sin", "cos", "tan", "csc", "sec", "cot",
    "asin", "arcsin", "acos", "arccos", "atan", "arctan", "atan2",
    "sinh", "cosh", "tanh", "asinh", "acosh", "atanh",
    "exp", "ln", "log", "log10", "log2", "sqrt", "cbrt", "abs",
    "floor", "ceil", "round", "fact", "factorial", "gamma", "erf",
    "deg", "rad", "sign", "ncr", "npr", "gcd", "lcm",
    "re", "real", "im", "imag", "conj", "arg",
}
FUNC_ALIASES = {"arcsin": "asin", "arccos": "acos", "arctan": "atan"}
CONST_NAMES = {"pi", "e", "tau", "i", "inf", "infinity"}


@dataclass
class Tok:
    kind: str  # NUM, ID, OP, LP, RP, COMMA, END
    val: str
    space_before: bool = False


def _preprocess_math_str(s: str) -> str:
    s = s.strip()
    s = (s.replace("×", "*").replace("÷", "/").replace("−", "-").replace("·", "*")
          .replace("²", "^2").replace("³", "^3").replace("⁴", "^4")
          .replace("π", "pi").replace("∞", "inf").replace("√", "sqrt")
          .replace("**", "^"))
    # Handle 10^3 shorthand & trig^n syntax like sin^2(x) -> (sin(x))^2
    s = re.sub(r"\b(sin|cos|tan|csc|sec|cot|sinh|cosh|tanh)\s*\^\s*(\d+)\s*\(([^()]+)\)", r"(\1(\3))^\2", s)
    # Word operators
    s = re.sub(r"\bsquared\b", "^2", s, flags=re.I)
    s = re.sub(r"\bcubed\b", "^3", s, flags=re.I)
    s = re.sub(r"\be\^", "e^", s)
    return s


def tokenize_expr(s: str) -> list[Tok]:
    s = _preprocess_math_str(s)
    raw: list[Tok] = []
    i = 0
    n = len(s)
    saw_space = False
    while i < n:
        ch = s[i]
        if ch.isspace():
            saw_space = True
            i += 1
            continue
        if ch.isdigit() or (ch == "." and i + 1 < n and s[i + 1].isdigit()):
            j = i
            while j < n and (s[j].isdigit() or s[j] == "."):
                j += 1
            if j < n and s[j] in ("e", "E") and (j + 1 < n and (s[j + 1].isdigit() or (s[j + 1] in "+-" and j + 2 < n and s[j + 2].isdigit()))):
                j += 1
                if s[j] in "+-":
                    j += 1
                while j < n and s[j].isdigit():
                    j += 1
            raw.append(Tok("NUM", s[i:j], saw_space))
            saw_space = False
            i = j
            continue
        if ch.isalpha() or ch == "_":
            j = i
            while j < n and (s[j].isalnum() or s[j] == "_"):
                j += 1
            ident = s[i:j]
            low = ident.lower()
            ident_norm = FUNC_ALIASES.get(low, low if low in FUNC_NAMES or low in CONST_NAMES else ident)
            if ident_norm == "infinity":
                ident_norm = "inf"
            raw.append(Tok("ID", ident_norm, saw_space))
            saw_space = False
            i = j
            continue
        if ch in "+-*/^%!":
            if ch == "/" and i + 1 < n and s[i + 1] == "/":
                raw.append(Tok("OP", "//", saw_space))
                i += 2
            else:
                raw.append(Tok("OP", ch, saw_space))
                i += 1
            saw_space = False
            continue
        if ch == "(":
            raw.append(Tok("LP", "(", saw_space))
            saw_space = False
            i += 1
            continue
        if ch == ")":
            raw.append(Tok("RP", ")", saw_space))
            saw_space = False
            i += 1
            continue
        if ch == "|":
            raw.append(Tok("BAR", "|", saw_space))
            saw_space = False
            i += 1
            continue
        if ch == ",":
            raw.append(Tok("COMMA", ",", saw_space))
            saw_space = False
            i += 1
            continue
        raise ValueError(f"Unexpected character '{ch}' in expression")

    # Insert implicit '*' where unambiguous
    toks: list[Tok] = []
    for k, tok in enumerate(raw):
        if toks:
            prev = toks[-1]
            prev_is_val = prev.kind in ("NUM", "RP") or (prev.kind == "ID" and prev.val not in FUNC_NAMES) or (prev.kind == "OP" and prev.val == "!")
            curr_is_start = tok.kind in ("NUM", "LP") or tok.kind == "ID"
            if prev_is_val and curr_is_start:
                # Avoid splitting if prev was a function name before '(' (handled above)
                if prev.kind == "ID" and tok.kind == "LP" and prev.val in FUNC_NAMES:
                    pass
                elif prev.kind == "NUM" and tok.kind == "NUM":
                    raise ValueError("Missing operator between numbers")
                else:
                    toks.append(Tok("OP", "*", False))
        toks.append(tok)
    toks.append(Tok("END", "", False))
    return toks


class _Parser:
    def __init__(self, toks: list[Tok]):
        self.toks = toks
        self.pos = 0

    def cur(self) -> Tok:
        return self.toks[self.pos]

    def eat(self, kind: str | None = None, val: str | None = None) -> Tok:
        t = self.cur()
        if kind and t.kind != kind:
            raise ValueError(f"Expected {kind}, got {t.kind} ({t.val})")
        if val and t.val != val:
            raise ValueError(f"Expected '{val}', got '{t.val}'")
        self.pos += 1
        return t

    def parse(self) -> Expr:
        e = self.parse_add()
        if self.cur().kind != "END":
            raise ValueError(f"Unexpected token: {self.cur().val}")
        return simplify(e)

    def parse_add(self) -> Expr:
        lhs = self.parse_mul()
        while self.cur().kind == "OP" and self.cur().val in ("+", "-"):
            op = self.eat().val
            rhs = self.parse_mul()
            lhs = Add((lhs, rhs if op == "+" else Mul((NEG_ONE, rhs))))
        return lhs

    def parse_mul(self) -> Expr:
        lhs = self.parse_unary()
        while self.cur().kind == "OP" and self.cur().val in ("*", "/", "%", "//"):
            op = self.eat().val
            rhs = self.parse_unary()
            if op == "*":
                lhs = Mul((lhs, rhs))
            elif op == "/":
                lhs = Mul((lhs, Pow(rhs, NEG_ONE)))
            elif op == "//":
                lhs = Func("floor", (Mul((lhs, Pow(rhs, NEG_ONE))),))
            else:
                # Modulo for constants
                if isinstance(lhs, Num) and isinstance(rhs, Num):
                    lhs = Num(_combine_scalar_mod(lhs.val, rhs.val))
                else:
                    raise ValueError("Symbolic modulo unsupported")
        return lhs

    def parse_unary(self) -> Expr:
        if self.cur().kind == "OP" and self.cur().val in ("+", "-"):
            op = self.eat().val
            sub = self.parse_unary()
            return sub if op == "+" else Mul((NEG_ONE, sub))
        return self.parse_pow()

    def parse_pow(self) -> Expr:
        lhs = self.parse_postfix()
        if self.cur().kind == "OP" and self.cur().val == "^":
            self.eat()
            rhs = self.parse_unary()
            return Pow(lhs, rhs)
        return lhs

    def parse_postfix(self) -> Expr:
        lhs = self.parse_atom()
        while self.cur().kind == "OP" and self.cur().val == "!":
            self.eat()
            lhs = Func("factorial", (lhs,))
        return lhs

    def parse_atom(self) -> Expr:
        t = self.cur()
        if t.kind == "NUM":
            self.eat()
            if "." in t.val or "e" in t.val or "E" in t.val:
                # Keep decimal as Fraction if cleanly decimal
                return Num(Fraction(t.val) if ("e" not in t.val.lower() and len(t.val) <= 12) else float(t.val))
            return Num(Fraction(int(t.val)))
        if t.kind == "ID":
            self.eat()
            if self.cur().kind == "LP" and t.val in FUNC_NAMES:
                self.eat("LP")
                args: list[Expr] = []
                if self.cur().kind != "RP":
                    args.append(self.parse_add())
                    while self.cur().kind == "COMMA":
                        self.eat("COMMA")
                        args.append(self.parse_add())
                self.eat("RP")
                if t.val == "log" and len(args) == 1:
                    return Func("log10", (args[0],))
                return Func(t.val, tuple(args))
            return Sym(t.val)
        if t.kind == "LP":
            self.eat("LP")
            e = self.parse_add()
            self.eat("RP")
            return e
        if t.kind == "BAR":
            self.eat("BAR")
            e = self.parse_add()
            self.eat("BAR")
            return Func("abs", (e,))
        raise ValueError(f"Expected expression, got '{t.val}'")


def _combine_scalar_mod(a: Any, b: Any) -> Fraction | float:
    fa, fb = _as_fraction(a), _as_fraction(b)
    if fa is not None and fb is not None:
        return fa % fb
    return float(a) % float(b)


def parse_expr(s: str) -> Expr:
    return _Parser(tokenize_expr(s)).parse()


# =============================================================================
# Polynomial Utilities (Single Variable)
# =============================================================================

def as_poly(expr: Expr, var: str) -> dict[int, Fraction] | None:
    """Extract {degree: Fraction} if expr is a rational-coefficient polynomial in var."""
    e = expand(expr)
    terms = e.terms if isinstance(e, Add) else (e,)
    poly: dict[int, Fraction] = {}
    for t in terms:
        c, deg = _term_as_monomial(t, var)
        if c is None:
            return None
        if c != 0:
            poly[deg] = poly.get(deg, Fraction(0)) + c
            if poly[deg] == 0:
                del poly[deg]
    return poly


def _term_as_monomial(t: Expr, var: str) -> tuple[Fraction | None, int]:
    if isinstance(t, Num):
        fr = _as_fraction(t.val)
        return (fr, 0) if fr is not None else (_rationalize(float(t.val)), 0) if not isinstance(t.val, complex) else (None, 0)
    if isinstance(t, Sym):
        if t.name == var:
            return (Fraction(1), 1)
        return (None, 0)
    if isinstance(t, Pow):
        if isinstance(t.base, Sym) and t.base.name == var and isinstance(t.exp, Num):
            fr = _as_fraction(t.exp.val)
            if fr is not None and fr.denominator == 1 and fr.numerator >= 0:
                return (Fraction(1), int(fr.numerator))
        return (None, 0)
    if isinstance(t, Mul):
        c_tot = Fraction(1)
        d_tot = 0
        for f in t.factors:
            fc, fd = _term_as_monomial(f, var)
            if fc is None:
                return (None, 0)
            c_tot *= fc
            d_tot += fd
        return (c_tot, d_tot)
    return (None, 0)


def poly_to_expr(poly: dict[int, Fraction], var: str) -> Expr:
    if not poly:
        return ZERO
    terms = []
    for deg in sorted(poly.keys(), reverse=True):
        c = poly[deg]
        if c == 0:
            continue
        if deg == 0:
            terms.append(Num(c))
        elif deg == 1:
            terms.append(Sym(var) if c == 1 else Mul((Num(c), Sym(var))))
        else:
            p = Pow(Sym(var), Num(Fraction(deg)))
            terms.append(p if c == 1 else Mul((Num(c), p)))
    return simplify(Add(tuple(terms))) if terms else ZERO


def poly_divmod(num: dict[int, Fraction], den: dict[int, Fraction]) -> tuple[dict[int, Fraction], dict[int, Fraction]]:
    if not den:
        raise ZeroDivisionError("Polynomial division by zero")
    rem = dict(num)
    quo: dict[int, Fraction] = {}
    d_deg = max(den.keys())
    d_lead = den[d_deg]
    while rem and max(rem.keys()) >= d_deg:
        r_deg = max(rem.keys())
        r_lead = rem[r_deg]
        k_deg = r_deg - d_deg
        k_c = r_lead / d_lead
        quo[k_deg] = quo.get(k_deg, Fraction(0)) + k_c
        for dk, dv in den.items():
            target = dk + k_deg
            rem[target] = rem.get(target, Fraction(0)) - k_c * dv
            if rem[target] == 0:
                del rem[target]
    quo = {k: v for k, v in quo.items() if v != 0}
    return quo, rem


def _extract_rational_frac(expr: Expr, var: str) -> tuple[dict[int, Fraction], dict[int, Fraction]] | None:
    """If expr simplifies to P(var)/Q(var) polynomials, return (P, Q)."""
    p = as_poly(expr, var)
    if p is not None:
        return p, {0: Fraction(1)}
    e = simplify(expr)
    if isinstance(e, Mul):
        num_terms = []
        den_terms = []
        for f in e.factors:
            if isinstance(f, Pow) and isinstance(f.exp, Num) and isinstance(f.exp.val, Fraction) and f.exp.val < 0:
                pos = Num(-f.exp.val)
                den_terms.append(f.base if pos.val == 1 else Pow(f.base, pos))
            else:
                num_terms.append(f)
        num_e = simplify(Mul(tuple(num_terms))) if num_terms else ONE
        den_e = simplify(Mul(tuple(den_terms))) if den_terms else ONE
        np = as_poly(num_e, var)
        dp = as_poly(den_e, var)
        if np is not None and dp is not None and dp:
            return np, dp
    if isinstance(e, Pow) and isinstance(e.exp, Num) and isinstance(e.exp.val, Fraction) and e.exp.val < 0:
        pos = Num(-e.exp.val)
        dp = as_poly(e.base if pos.val == 1 else Pow(e.base, pos), var)
        if dp is not None and dp:
            return {0: Fraction(1)}, dp
    if isinstance(e, Add):
        # Put sum of rational fractions over a common denominator
        acc_p: dict[int, Fraction] = {}
        acc_q: dict[int, Fraction] = {0: Fraction(1)}
        for t in e.terms:
            fr = _extract_rational_frac(t, var)
            if fr is None:
                return None
            tp, tq = fr
            # acc_p/acc_q + tp/tq = (acc_p*tq + tp*acc_q)/(acc_q*tq)
            acc_p = _poly_add(_poly_mul(acc_p, tq), _poly_mul(tp, acc_q))
            acc_q = _poly_mul(acc_q, tq)
        return acc_p, acc_q
    return None


def _poly_add(a: dict[int, Fraction], b: dict[int, Fraction]) -> dict[int, Fraction]:
    out = dict(a)
    for k, v in b.items():
        nv = out.get(k, Fraction(0)) + v
        if nv == 0:
            out.pop(k, None)
        else:
            out[k] = nv
    return out


def _poly_mul(a: dict[int, Fraction], b: dict[int, Fraction]) -> dict[int, Fraction]:
    out: dict[int, Fraction] = {}
    for k1, v1 in a.items():
        for k2, v2 in b.items():
            nv = out.get(k1 + k2, Fraction(0)) + v1 * v2
            if nv == 0:
                out.pop(k1 + k2, None)
            else:
                out[k1 + k2] = nv
    return out


# =============================================================================
# Symbolic Differentiation & Vector Calculus
# =============================================================================

def diff(expr: Expr, var: str, order: int = 1) -> Expr:
    if order <= 0:
        return simplify(expr)
    if order > 12:
        raise ValueError("Derivative order capped at 12")
    cur = simplify(expr)
    for _ in range(order):
        cur = simplify(_diff_once(cur, var))
    return cur


def _diff_once(e: Expr, var: str) -> Expr:
    if isinstance(e, Num):
        return ZERO
    if isinstance(e, Sym):
        return ONE if e.name == var else ZERO
    if isinstance(e, Add):
        return Add(tuple(_diff_once(t, var) for t in e.terms))
    if isinstance(e, Mul):
        terms = []
        for idx, f in enumerate(e.factors):
            df = _diff_once(f, var)
            if df != ZERO:
                others = [g for j, g in enumerate(e.factors) if j != idx]
                terms.append(Mul((df, *others)))
        return Add(tuple(terms)) if terms else ZERO
    if isinstance(e, Pow):
        u, v = e.base, e.exp
        u_has = var in u.vars()
        v_has = var in v.vars()
        if not u_has and not v_has:
            return ZERO
        if u_has and not v_has:
            du = _diff_once(u, var)
            return Mul((v, Pow(u, Add((v, NEG_ONE))), du))
        if not u_has and v_has:
            dv = _diff_once(v, var)
            ln_u = ONE if (isinstance(u, Sym) and u.name == "e") else Func("ln", (u,))
            return Mul((e, ln_u, dv))
        # Generalized power rule u(x)^v(x)
        du = _diff_once(u, var)
        dv = _diff_once(v, var)
        term1 = Mul((dv, Func("ln", (u,))))
        term2 = Mul((v, du, Pow(u, NEG_ONE)))
        return Mul((e, Add((term1, term2))))
    if isinstance(e, Func):
        u = e.args[0]
        if var not in u.vars():
            return ZERO
        du = _diff_once(u, var)
        fn = e.name
        outer: Expr | None = None
        if fn == "sin":
            outer = Func("cos", (u,))
        elif fn == "cos":
            outer = Mul((NEG_ONE, Func("sin", (u,))))
        elif fn == "tan":
            outer = Pow(Func("sec", (u,)), Num(Fraction(2)))
        elif fn == "cot":
            outer = Mul((NEG_ONE, Pow(Func("csc", (u,)), Num(Fraction(2)))))
        elif fn == "sec":
            outer = Mul((Func("sec", (u,)), Func("tan", (u,))))
        elif fn == "csc":
            outer = Mul((NEG_ONE, Func("csc", (u,)), Func("cot", (u,))))
        elif fn == "asin":
            outer = Pow(Pow(Add((ONE, Mul((NEG_ONE, Pow(u, Num(Fraction(2))))))), Num(Fraction(1, 2))), NEG_ONE)
        elif fn == "acos":
            outer = Mul((NEG_ONE, Pow(Pow(Add((ONE, Mul((NEG_ONE, Pow(u, Num(Fraction(2))))))), Num(Fraction(1, 2))), NEG_ONE)))
        elif fn == "atan":
            outer = Pow(Add((ONE, Pow(u, Num(Fraction(2))))), NEG_ONE)
        elif fn == "sinh":
            outer = Func("cosh", (u,))
        elif fn == "cosh":
            outer = Func("sinh", (u,))
        elif fn == "tanh":
            outer = Pow(Func("cosh", (u,)), Num(Fraction(-2)))
        elif fn == "asinh":
            outer = Pow(Add((Pow(u, Num(Fraction(2))), ONE)), Num(Fraction(-1, 2)))
        elif fn == "acosh":
            outer = Pow(Add((Pow(u, Num(Fraction(2))), NEG_ONE)), Num(Fraction(-1, 2)))
        elif fn == "atanh":
            outer = Pow(Add((ONE, Mul((NEG_ONE, Pow(u, Num(Fraction(2))))))), NEG_ONE)
        elif fn == "exp":
            outer = Func("exp", (u,))
        elif fn == "ln":
            outer = Pow(u, NEG_ONE)
        elif fn == "log10":
            outer = Pow(Mul((u, Func("ln", (Num(Fraction(10)),)))), NEG_ONE)
        elif fn == "log2":
            outer = Pow(Mul((u, Func("ln", (Num(Fraction(2)),)))), NEG_ONE)
        elif fn == "abs":
            outer = Mul((u, Pow(Func("abs", (u,)), NEG_ONE)))
        elif fn == "erf":
            outer = Mul((Num(Fraction(2)), Pow(Func("sqrt", (Sym("pi"),)), NEG_ONE), Func("exp", (Mul((NEG_ONE, Pow(u, Num(Fraction(2))))),))))
        if outer is not None:
            return Mul((outer, du))
        raise ValueError(f"Derivative rule unavailable for {fn}")
    raise ValueError("Unsupported node in derivative")


# =============================================================================
# Symbolic Integration (Indefinite + Definite + Adaptive Gauss-Kronrod)
# =============================================================================

def _linear_arg(u: Expr, var: str) -> tuple[Expr, Expr] | None:
    """If u = a*var + b where a,b independent of var, return (a, b)."""
    p = as_poly(u, var)
    if p is not None and set(p.keys()).issubset({0, 1}):
        a = Num(p.get(1, Fraction(0)))
        b = Num(p.get(0, Fraction(0)))
        return (a, b) if not _is_zero_val(p.get(1, Fraction(0))) else None
    # Check general symbolic expressions linear in var: d^2 u / d var^2 == 0 and du/dvar independent of var
    du = diff(u, var, 1)
    if var not in du.vars() and du != ZERO:
        b = simplify(subst(u, {var: ZERO}))
        if var not in b.vars():
            return (du, b)
    return None


def _const_split(expr: Expr, var: str) -> tuple[Expr, Expr]:
    """Split expr into (const_wrt_var, var_dependent)."""
    e = simplify(expr)
    if var not in e.vars():
        return e, ONE
    if isinstance(e, Mul):
        cs = [f for f in e.factors if var not in f.vars()]
        vs = [f for f in e.factors if var in f.vars()]
        c_part = simplify(Mul(tuple(cs))) if cs else ONE
        v_part = simplify(Mul(tuple(vs))) if vs else ONE
        return c_part, v_part
    return ONE, e


def _subexpressions(expr: Expr, var: str) -> list[Expr]:
    out: list[Expr] = []
    seen: set[Expr] = set()

    def walk(e: Expr) -> None:
        if isinstance(e, (Num,)) or (isinstance(e, Sym) and e.name != var):
            return
        if e not in seen and var in e.vars():
            seen.add(e)
            out.append(e)
        if isinstance(e, Add):
            for t in e.terms:
                walk(t)
        elif isinstance(e, Mul):
            for f in e.factors:
                walk(f)
        elif isinstance(e, Pow):
            walk(e.base)
            walk(e.exp)
        elif isinstance(e, Func):
            for a in e.args:
                walk(a)

    walk(expr)
    return out


def _looks_equivalent(a: Expr, b: Expr, var: str) -> bool:
    """Check numeric identity across sample points."""
    sa, sb = simplify(a), simplify(b)
    if sa == sb:
        return True
    pts = (0.37, 0.71, 1.13, 1.67, 2.31)
    hits = 0
    for pt in pts:
        try:
            va = sa.evalf({var: pt})
            vb = sb.evalf({var: pt})
            if isinstance(va, complex) or isinstance(vb, complex):
                if abs(complex(va) - complex(vb)) > 1e-7 * max(1.0, abs(vb)):
                    return False
                hits += 1
            elif math.isfinite(va) and math.isfinite(vb):
                if abs(va - vb) > 1e-7 * max(1.0, abs(vb)):
                    return False
                hits += 1
        except Exception:
            continue
    return hits >= 3


def _integrate_basic(expr: Expr, var: str) -> Expr | None:
    """Integrate basic single-term forms without splitting Add/substitution."""
    c_part, v = _const_split(expr, var)
    if v == ONE:
        return simplify(Mul((c_part, Sym(var))))

    def scale(res: Expr) -> Expr:
        return simplify(Mul((c_part, res)))

    # 1. Power / linear inner power: (a*x+b)^n
    if isinstance(v, Sym) and v.name == var:
        return scale(Mul((Num(Fraction(1, 2)), Pow(v, Num(Fraction(2))))))
    if isinstance(v, Pow):
        lin = _linear_arg(v.base, var)
        if lin and var not in v.exp.vars():
            a, _ = lin
            if isinstance(v.exp, Num) and _is_neg_one_val(v.exp.val):
                return scale(Mul((Pow(a, NEG_ONE), Func("ln", (Func("abs", (v.base,)),)))))
            np1 = simplify(Add((v.exp, ONE)))
            return scale(Mul((Pow(Mul((a, np1)), NEG_ONE), Pow(v.base, np1))))
        # a^(m*x + b)
        lin_e = _linear_arg(v.exp, var)
        if lin_e and var not in v.base.vars():
            m, _ = lin_e
            if isinstance(v.base, Sym) and v.base.name == "e":
                return scale(Mul((Pow(m, NEG_ONE), v)))
            return scale(Mul((Pow(Mul((m, Func("ln", (v.base,)))), NEG_ONE), v)))
        # (sec(u))^2, (csc(u))^2, (sin(u))^2, (cos(u))^2, (tan(u))^2, (cot(u))^2
        if isinstance(v.base, Func) and isinstance(v.exp, Num) and isinstance(v.exp.val, Fraction):
            fn = v.base.name
            arg = v.base.args[0]
            lin_arg = _linear_arg(arg, var)
            if lin_arg:
                a, _ = lin_arg
                k = Pow(a, NEG_ONE)
                if v.exp.val == Fraction(2):
                    if fn == "sec":
                        return scale(Mul((k, Func("tan", (arg,)))))
                    if fn == "csc":
                        return scale(Mul((NEG_ONE, k, Func("cot", (arg,)))))
                    if fn == "sin":
                        return scale(Mul((Num(Fraction(1, 2)), Add((Sym(var), Mul((NEG_ONE, k, Num(Fraction(1, 2)), Func("sin", (Mul((Num(Fraction(2)), arg)),)))))))))
                    if fn == "cos":
                        return scale(Mul((Num(Fraction(1, 2)), Add((Sym(var), Mul((k, Num(Fraction(1, 2)), Func("sin", (Mul((Num(Fraction(2)), arg)),)))))))))
                    if fn == "tan":
                        return scale(Add((Mul((k, Func("tan", (arg,)))), Mul((NEG_ONE, Sym(var))))))
                    if fn == "cot":
                        return scale(Add((Mul((NEG_ONE, k, Func("cot", (arg,)))), Mul((NEG_ONE, Sym(var))))))
                if v.exp.val == Fraction(-2):
                    if fn == "cos":  # sec^2
                        return scale(Mul((k, Func("tan", (arg,)))))
                    if fn == "sin":  # csc^2
                        return scale(Mul((NEG_ONE, k, Func("cot", (arg,)))))
                if v.exp.val == Fraction(-1):
                    if fn == "cos":
                        return _integrate_basic(Mul((c_part, Func("sec", (arg,)))), var)
                    if fn == "sin":
                        return _integrate_basic(Mul((c_part, Func("csc", (arg,)))), var)

    # 2. sec(ax+b)*tan(ax+b) or csc(ax+b)*cot(ax+b)
    if isinstance(v, Mul) and len(v.factors) == 2 and all(isinstance(f, Func) for f in v.factors):
        f1, f2 = v.factors
        names = {f1.name, f2.name}
        if f1.args == f2.args:
            lin_arg = _linear_arg(f1.args[0], var)
            if lin_arg:
                a, _ = lin_arg
                if names == {"sec", "tan"}:
                    return scale(Mul((Pow(a, NEG_ONE), Func("sec", f1.args))))
                if names == {"csc", "cot"}:
                    return scale(Mul((NEG_ONE, Pow(a, NEG_ONE), Func("csc", f1.args))))

    # 3. Elementary functions of (a*x + b)
    if isinstance(v, Func) and len(v.args) == 1:
        fn = v.name
        arg = v.args[0]
        lin = _linear_arg(arg, var)
        if lin:
            a, _ = lin
            ia = Pow(a, NEG_ONE)
            if fn == "sin":
                return scale(Mul((NEG_ONE, ia, Func("cos", (arg,)))))
            if fn == "cos":
                return scale(Mul((ia, Func("sin", (arg,)))))
            if fn == "tan":
                return scale(Mul((NEG_ONE, ia, Func("ln", (Func("abs", (Func("cos", (arg,)),)),)))))
            if fn == "cot":
                return scale(Mul((ia, Func("ln", (Func("abs", (Func("sin", (arg,)),)),)))))
            if fn == "sec":
                return scale(Mul((ia, Func("ln", (Func("abs", (Add((Func("sec", (arg,)), Func("tan", (arg,)))),)),)))))
            if fn == "csc":
                return scale(Mul((NEG_ONE, ia, Func("ln", (Func("abs", (Add((Func("csc", (arg,)), Func("cot", (arg,)))),)),)))))
            if fn == "exp":
                return scale(Mul((ia, v)))
            if fn == "sinh":
                return scale(Mul((ia, Func("cosh", (arg,)))))
            if fn == "cosh":
                return scale(Mul((ia, Func("sinh", (arg,)))))
            if fn == "tanh":
                return scale(Mul((ia, Func("ln", (Func("cosh", (arg,)),)))))
            if fn == "ln":
                return scale(Mul((ia, Add((Mul((arg, Func("ln", (arg,)))), Mul((NEG_ONE, arg)))))))
            if fn == "atan":
                return scale(Mul((ia, Add((Mul((arg, Func("atan", (arg,)))), Mul((Num(Fraction(-1, 2)), Func("ln", (Add((ONE, Pow(arg, Num(Fraction(2))))),)))))))))
            if fn == "asin":
                return scale(Mul((ia, Add((Mul((arg, Func("asin", (arg,)))), Pow(Add((ONE, Mul((NEG_ONE, Pow(arg, Num(Fraction(2))))))), Num(Fraction(1, 2))))))))
            if fn == "acos":
                return scale(Mul((ia, Add((Mul((arg, Func("acos", (arg,)))), Mul((NEG_ONE, Pow(Add((ONE, Mul((NEG_ONE, Pow(arg, Num(Fraction(2))))))), Num(Fraction(1, 2))))))))))

    # 4. Standard radical algebraic patterns: (A*x^2 + B)^(-1/2) or sqrt(a^2 - x^2)
    if isinstance(v, Pow) and isinstance(v.exp, Num) and v.exp.val in (Fraction(-1, 2), Fraction(1, 2)):
        poly = as_poly(v.base, var)
        if poly and set(poly.keys()).issubset({0, 2}):
            c0 = poly.get(0, Fraction(0))
            c2 = poly.get(2, Fraction(0))
            if v.exp.val == Fraction(-1, 2):
                if c2 < 0 and c0 > 0:
                    # 1/sqrt(c0 - |c2|x^2) = 1/sqrt(|c2|) * asin(x * sqrt(|c2|/c0))
                    k = float(-c2)
                    a_sq = float(c0)
                    sqrt_k = simplify(Pow(Num(-c2), Num(Fraction(1, 2))))
                    arg_s = simplify(Mul((Sym(var), Pow(Num((-c2) / c0), Num(Fraction(1, 2))))))
                    return scale(Mul((Pow(sqrt_k, NEG_ONE), Func("asin", (arg_s,)))))
                if c2 > 0 and c0 != 0:
                    # 1/sqrt(c2*x^2 + c0) = 1/sqrt(c2) * ln|sqrt(c2)*x + sqrt(c2*x^2 + c0)|
                    sqrt_c2 = simplify(Pow(Num(c2), Num(Fraction(1, 2))))
                    inner = Add((Mul((sqrt_c2, Sym(var))), Pow(v.base, Num(Fraction(1, 2)))))
                    return scale(Mul((Pow(sqrt_c2, NEG_ONE), Func("ln", (Func("abs", (inner,)),)))))
            elif v.exp.val == Fraction(1, 2) and c2 < 0 and c0 > 0:
                # sqrt(a^2 - b^2 x^2) -> (x/2)*sqrt(...) + c0/(2*sqrt(-c2)) * asin(...)
                sqrt_k = simplify(Pow(Num(-c2), Num(Fraction(1, 2))))
                arg_s = simplify(Mul((Sym(var), Pow(Num((-c2) / c0), Num(Fraction(1, 2))))))
                part1 = Mul((Num(Fraction(1, 2)), Sym(var), v))
                part2 = Mul((Num(c0 / Fraction(2)), Pow(sqrt_k, NEG_ONE), Func("asin", (arg_s,))))
                return scale(Add((part1, part2)))

    return None


def _integrate_rational(P: dict[int, Fraction], Q: dict[int, Fraction], var: str) -> Expr | None:
    quo, rem = poly_divmod(P, Q)
    parts: list[Expr] = []
    # Integrate polynomial quotient
    for deg, coeff in quo.items():
        parts.append(simplify(Mul((Num(coeff / Fraction(deg + 1)), Pow(Sym(var), Num(Fraction(deg + 1)))))))
    if not rem:
        return simplify(Add(tuple(parts))) if parts else ZERO

    q_deg = max(Q.keys())
    if q_deg == 1:
        # r0 / (q1*x + q0)
        r0 = rem.get(0, Fraction(0))
        q1 = Q[1]
        parts.append(Mul((Num(r0 / q1), Func("ln", (Func("abs", (poly_to_expr(Q, var),)),)))))
        return simplify(Add(tuple(parts)))
    if q_deg == 2:
        # Normalize denominator leading coeff = 1
        a2 = Q[2]
        b = Q.get(1, Fraction(0)) / a2
        c = Q.get(0, Fraction(0)) / a2
        m = rem.get(1, Fraction(0)) / a2
        n = rem.get(0, Fraction(0)) / a2
        # Split (m*x + n)/(x^2 + b*x + c) = (m/2)*(2x+b)/(x^2+bx+c) + (n - m*b/2)/(x^2+bx+c)
        if m != 0:
            denom_expr = poly_to_expr({2: Fraction(1), 1: b, 0: c}, var)
            parts.append(Mul((Num(m / 2), Func("ln", (Func("abs", (denom_expr,)),)))))
        k = n - m * b / 2
        if k != 0:
            # 1 / ((x + b/2)^2 + (c - b^2/4))
            d = c - b * b / 4
            u = simplify(Add((Sym(var), Num(b / 2))))
            if d > 0:
                sq_d = simplify(Pow(Num(d), Num(Fraction(1, 2))))
                parts.append(Mul((Num(k), Pow(sq_d, NEG_ONE), Func("atan", (simplify(Mul((u, Pow(sq_d, NEG_ONE)))),)))))
            elif d == 0:
                parts.append(Mul((Num(-k), Pow(u, NEG_ONE))))
            else:
                # 1 / (u^2 - w^2) = 1/(2w) * ln|(u-w)/(u+w)|
                w2 = -d
                w = simplify(Pow(Num(w2), Num(Fraction(1, 2))))
                parts.append(Mul((Num(k), Pow(Mul((Num(Fraction(2)), w)), NEG_ONE), Func("ln", (Func("abs", (Mul((Add((u, Mul((NEG_ONE, w)))), Pow(Add((u, w)), NEG_ONE))),)),)))))
        return simplify(Add(tuple(parts)))
    return None


def _integrate_u_sub(expr: Expr, var: str) -> Expr | None:
    """Try symbolic u-substitution over nontrivial subexpressions."""
    cands = [s for s in _subexpressions(expr, var) if not (isinstance(s, Sym) and s.name == var)]
    # Prefer deeper compound arguments first (trig args, powers, denominators)
    cands.sort(key=lambda s: -s.node_count())
    for u in cands:
        try:
            du = diff(u, var, 1)
        except Exception:
            continue
        if du == ZERO or (var not in du.vars() and isinstance(u, Add) and len(u.terms) <= 2):
            continue
        # Test f'/f directly -> ln|u|
        ratio_log = simplify(Mul((expr, Pow(du, NEG_ONE))))
        if var not in ratio_log.vars():
            continue  # caught by linear or constant? Still handle if u non-linear:
        # Check f(u) == expr / du when substituted back
        quot = simplify(Mul((expr, Pow(du, NEG_ONE))))
        # Check if quot == k / u -> k * ln|u|
        prod_log = simplify(Mul((quot, u)))
        if var not in prod_log.vars():
            return simplify(Mul((prod_log, Func("ln", (Func("abs", (u,)),)))))
        # Check common unary function wrappers F(u) inside expr: e^u, sin(u), cos(u), u^p, 1/sqrt(1-u^2)
        for wrapper, F_u_fn in (
            (u, lambda x: Mul((Num(Fraction(1, 2)), Pow(x, Num(Fraction(2)))))),
            (Func("sin", (u,)), lambda x: Mul((NEG_ONE, Func("cos", (x,))))),
            (Func("cos", (u,)), lambda x: Func("sin", (x,))),
            (Func("tan", (u,)), lambda x: Mul((NEG_ONE, Func("ln", (Func("abs", (Func("cos", (x,)),)),))))),
            (Func("exp", (u,)), lambda x: Func("exp", (x,))),
            (Pow(Sym("e"), u), lambda x: Pow(Sym("e"), x)),
            (Pow(Func("cos", (u,)), Num(Fraction(-2))), lambda x: Func("tan", (x,))),
            (Pow(Func("sin", (u,)), Num(Fraction(-2))), lambda x: Mul((NEG_ONE, Func("cot", (x,))))),
        ):
            k = simplify(Mul((quot, Pow(wrapper, NEG_ONE))))
            if var not in k.vars():
                return simplify(Mul((k, F_u_fn(u))))
            # Numeric fallback verification in case algebra didn't collapse completely
            if _looks_equivalent(Mul((k, wrapper, du)), expr, var) and var not in k.vars():
                return simplify(Mul((k, F_u_fn(u))))
        # Also test u^p matches by factoring out u^p directly in quot
        if isinstance(quot, Pow) and quot.base == u and var not in quot.exp.vars():
            if isinstance(quot.exp, Num) and _is_neg_one_val(quot.exp.val):
                return Func("ln", (Func("abs", (u,)),))
            np1 = simplify(Add((quot.exp, ONE)))
            return simplify(Mul((Pow(np1, NEG_ONE), Pow(u, np1))))
        if isinstance(quot, Mul):
            cs = [f for f in quot.factors if var not in f.vars()]
            us = [f for f in quot.factors if var in f.vars()]
            if len(us) == 1 and isinstance(us[0], Pow) and us[0].base == u and var not in us[0].exp.vars():
                c_mul = simplify(Mul(tuple(cs))) if cs else ONE
                p = us[0].exp
                if isinstance(p, Num) and _is_neg_one_val(p.val):
                    return simplify(Mul((c_mul, Func("ln", (Func("abs", (u,)),)))))
                np1 = simplify(Add((p, ONE)))
                return simplify(Mul((c_mul, Pow(np1, NEG_ONE), Pow(u, np1))))
    return None


def _integrate_parts(expr: Expr, var: str) -> Expr | None:
    """Tabular & cyclic integration by parts for P(x)*exp/trig/ln & exp*trig."""
    c_part, v = _const_split(expr, var)
    if not isinstance(v, Mul):
        return None
    # Split into polynomial factor P(x) and single transcendental factor T(x)
    non_poly = [f for f in v.factors if as_poly(f, var) is None]
    poly_factors = [f for f in v.factors if as_poly(f, var) is not None]
    if len(non_poly) == 1:
        P_expr = simplify(Mul(tuple(poly_factors))) if poly_factors else ONE
        T = non_poly[0]
        p_dict = as_poly(P_expr, var)
        if p_dict is None:
            return None
        deg = max(p_dict.keys()) if p_dict else 0
        # P(x) * ln(ax+b)
        if isinstance(T, Func) and T.name == "ln":
            lin = _linear_arg(T.args[0], var)
            if lin:
                u = T
                dv = P_expr
                V = integrate(dv, var)
                if V is not None:
                    du = diff(u, var, 1)
                    rest = integrate(simplify(Mul((V, du))), var)
                    if rest is not None:
                        return simplify(Mul((c_part, Add((Mul((u, V)), Mul((NEG_ONE, rest)))))))
        # Tabular IBP for P(x) * e^(ax+b) / sin(ax+b) / cos(ax+b)
        is_tabular = False
        if isinstance(T, Func) and T.name in ("exp", "sin", "cos") and _linear_arg(T.args[0], var):
            is_tabular = True
        elif isinstance(T, Pow) and isinstance(T.base, Sym) and T.base.name == "e" and _linear_arg(T.exp, var):
            is_tabular = True
        if is_tabular and deg <= 8:
            u_cur = P_expr
            v_cur: Expr = T
            acc_terms: list[Expr] = []
            sign = ONE
            for _ in range(deg + 1):
                v_int = _integrate_basic(v_cur, var)
                if v_int is None:
                    acc_terms = []
                    break
                acc_terms.append(Mul((sign, u_cur, v_int)))
                u_cur = diff(u_cur, var, 1)
                if u_cur == ZERO:
                    break
                v_cur = v_int
                sign = Mul((NEG_ONE, sign))
            if acc_terms:
                return simplify(Mul((c_part, Add(tuple(acc_terms)))))

    # Cyclic IBP: e^(ax+c) * sin(bx+d) or e^(ax+c) * cos(bx+d)
    if len(non_poly) == 2 and not poly_factors:
        exp_f, trig_f = None, None
        for f in non_poly:
            if (isinstance(f, Func) and f.name == "exp") or (isinstance(f, Pow) and isinstance(f.base, Sym) and f.base.name == "e"):
                exp_f = f
            elif isinstance(f, Func) and f.name in ("sin", "cos"):
                trig_f = f
        if exp_f is not None and trig_f is not None:
            exp_arg = exp_f.args[0] if isinstance(exp_f, Func) else exp_f.exp
            lin_a = _linear_arg(exp_arg, var)
            lin_b = _linear_arg(trig_f.args[0], var)
            if lin_a and lin_b:
                a, _ = lin_a
                b, _ = lin_b
                denom = simplify(Add((Pow(a, Num(Fraction(2))), Pow(b, Num(Fraction(2))))))
                if trig_f.name == "sin":
                    inner = Add((Mul((a, trig_f)), Mul((NEG_ONE, b, Func("cos", trig_f.args)))))
                else:
                    inner = Add((Mul((a, trig_f)), Mul((b, Func("sin", trig_f.args)))))
                return simplify(Mul((c_part, exp_f, Pow(denom, NEG_ONE), inner)))
    return None


def integrate(expr: Expr, var: str, _depth: int = 0) -> Expr | None:
    if _depth > 8:
        return None
    e = simplify(expr)
    if var not in e.vars():
        return simplify(Mul((e, Sym(var))))

    # 1. Basic direct pattern
    res = _integrate_basic(e, var)
    if res is not None:
        return res

    # 2. Sum linearity (check before expanding big products)
    if isinstance(e, Add):
        parts = []
        for t in e.terms:
            it = integrate(t, var, _depth + 1)
            if it is None:
                parts = []
                break
            parts.append(it)
        if parts:
            return simplify(Add(tuple(parts)))

    # 3. Rational polynomial fractions P(x)/Q(x)
    rat = _extract_rational_frac(e, var)
    if rat is not None:
        P, Q = rat
        res = _integrate_rational(P, Q, var)
        if res is not None:
            return res

    # 4. Expand polynomial products like x*(x^2 + 3)
    if isinstance(e, (Mul, Pow)):
        ex = expand(e)
        if ex != e:
            if isinstance(ex, Add):
                parts = []
                for t in ex.terms:
                    it = integrate(t, var, _depth + 1)
                    if it is None:
                        parts = []
                        break
                    parts.append(it)
                if parts:
                    return simplify(Add(tuple(parts)))
            else:
                res = _integrate_basic(ex, var)
                if res is not None:
                    return res

    # 5. Substitution & Integration by Parts
    res = _integrate_u_sub(e, var)
    if res is not None:
        return res

    res = _integrate_parts(e, var)
    if res is not None:
        return res

    # 6. Optional SymPy final fallback if installed
    try:
        import sympy as sp  # type: ignore
        sx = sp.Symbol(var)
        se = sp.sympify(to_str(e).replace("π", "pi"))
        si = sp.integrate(se, sx)
        if not si.has(sp.Integral):
            return parse_expr(str(si))
    except Exception:
        pass
    return None


def gauss_kronrod_quad(fn, a: float, b: float) -> float:
    """Adaptive 15-point Gauss-Kronrod quadrature on finite [a, b]."""
    # 7-point Gauss nodes & 15-point Kronrod nodes on [-1, 1]
    xgk = [
        0.0,
        0.20778495500789847, 0.40584515137739717, 0.58608723546769113,
        0.74153118559939444, 0.86486442335976907, 0.94910791234275852,
        0.99145537112081264,
    ]
    wgk = [
        0.20948214108472783,
        0.20443294007529889, 0.19035057806478541, 0.16900472663926790,
        0.14065325971552592, 0.10479001032225018, 0.06309209262997855,
        0.02293532201052922,
    ]
    wg = [0.41795918367346939, 0.38183005050511894, 0.27970539148927667, 0.12948496616886969]

    def quad15(lo: float, hi: float) -> tuple[float, float]:
        mid = 0.5 * (lo + hi)
        hl = 0.5 * (hi - lo)
        f0 = fn(mid)
        res_g = wg[0] * f0
        res_k = wgk[0] * f0
        for j in range(1, 8):
            dx = hl * xgk[j]
            f_sum = fn(mid - dx) + fn(mid + dx)
            res_k += wgk[j] * f_sum
            if j % 2 == 0:
                res_g += wg[j // 2] * f_sum
        res_k *= hl
        res_g *= hl
        return res_k, abs(res_k - res_g)

    def rec(lo: float, hi: float, tol: float, depth: int) -> float:
        val, err = quad15(lo, hi)
        if err <= tol or depth >= 14 or abs(hi - lo) < 1e-13:
            return val
        mid = 0.5 * (lo + hi)
        return rec(lo, mid, tol * 0.5, depth + 1) + rec(mid, hi, tol * 0.5, depth + 1)

    if a == b:
        return 0.0
    sign = 1.0
    if a > b:
        a, b = b, a
        sign = -1.0
    return sign * rec(a, b, 1e-10, 0)


def definite_integrate(expr: Expr, var: str, a_expr: Expr, b_expr: Expr) -> dict[str, Any]:
    a_val = _eval_endpoint(a_expr)
    b_val = _eval_endpoint(b_expr)
    anti = integrate(expr, var)
    exact_expr: Expr | None = None
    exact_str: str | None = None
    num_res: float | None = None

    if anti is not None and math.isfinite(a_val) and math.isfinite(b_val):
        try:
            fa = subst(anti, {var: a_expr})
            fb = subst(anti, {var: b_expr})
            exact_expr = simplify(Add((fb, Mul((NEG_ONE, fa)))))
            if isinstance(exact_expr, Num) and _as_fraction(exact_expr.val) is not None:
                exact_str = to_str(exact_expr)
                num_res = float(exact_expr.val)
            else:
                v_num = exact_expr.evalf({})
                if not isinstance(v_num, complex) and math.isfinite(v_num):
                    exact_str = to_str(exact_expr)
                    num_res = float(v_num)
        except Exception:
            pass
    elif anti is not None:
        # Handle improper endpoints using limit()
        try:
            lim_b = limit_expr(anti, var, b_expr)[0] if not math.isfinite(b_val) else subst(anti, {var: b_expr})
            lim_a = limit_expr(anti, var, a_expr)[0] if not math.isfinite(a_val) else subst(anti, {var: a_expr})
            exact_expr = simplify(Add((lim_b, Mul((NEG_ONE, lim_a)))))
            exact_str = to_str(exact_expr)
            v = exact_expr.evalf({})
            if math.isfinite(v):
                num_res = float(v)
        except Exception:
            pass

    if num_res is None and math.isfinite(a_val) and math.isfinite(b_val):
        f = lambda t: float(expr.evalf({var: t}))
        num_res = gauss_kronrod_quad(f, a_val, b_val)

    return {
        "antiderivative": anti,
        "exact_expr": exact_expr,
        "exact_str": exact_str,
        "numeric": num_res,
    }


def _eval_endpoint(e: Expr) -> float:
    if isinstance(e, Sym) and e.name == "inf":
        return math.inf
    if isinstance(e, Mul) and len(e.factors) == 2 and isinstance(e.factors[0], Num) and isinstance(e.factors[1], Sym) and e.factors[1].name == "inf":
        return -math.inf if float(e.factors[0].val) < 0 else math.inf
    return float(e.evalf({}))


# =============================================================================
# Limits (Substitution, L'Hopital, 1^inf, x -> +/-inf)
# =============================================================================

def _split_num_den_expr(e: Expr) -> tuple[Expr, Expr] | None:
    s = simplify(e)
    if isinstance(s, Mul):
        num = [f for f in s.factors if not (isinstance(f, Pow) and isinstance(f.exp, Num) and not isinstance(f.exp.val, complex) and float(f.exp.val) < 0)]
        den = []
        for f in s.factors:
            if isinstance(f, Pow) and isinstance(f.exp, Num) and not isinstance(f.exp.val, complex) and float(f.exp.val) < 0:
                p = Num(_combine_scalar(Fraction(-1), f.exp.val, "*"))
                den.append(f.base if _is_one_val(p.val) else Pow(f.base, p))
        if den:
            return (simplify(Mul(tuple(num))) if num else ONE, simplify(Mul(tuple(den))))
    if isinstance(s, Pow) and isinstance(s.exp, Num) and not isinstance(s.exp.val, complex) and float(s.exp.val) < 0:
        p = Num(_combine_scalar(Fraction(-1), s.exp.val, "*"))
        return (ONE, s.base if _is_one_val(p.val) else Pow(s.base, p))
    return None


def _eval_limit_val(e: Expr, var: str, target_val: float) -> float:
    if math.isinf(target_val):
        probe = 1e6 if target_val > 0 else -1e6
        return float(e.evalf({var: probe}))
    return float(e.evalf({var: target_val}))


def limit_expr(expr: Expr, var: str, target: Expr, side: str = "") -> tuple[Expr, str]:
    """Compute symbolic limit lim_{var -> target} expr. Returns (Expr, method_note)."""
    t_val = _eval_endpoint(target)
    e = simplify(expr)

    # Infinity: substitute var = 1/t (t -> 0+) or -1/t (t -> 0-)
    if math.isinf(t_val):
        rat = _extract_rational_frac(e, var)
        if rat is not None:
            P, Q = rat
            dp, dq = (max(P.keys()) if P else 0), max(Q.keys())
            if dp < dq:
                return ZERO, "dominant degree ratio (deg num < deg den)"
            if dp == dq:
                return Num(P[dp] / Q[dq]), "dominant degree ratio"
            lead_ratio = P[dp] / Q[dq]
            sign_t = 1 if (t_val > 0 or (dp - dq) % 2 == 0) else -1
            res_inf = Mul((NEG_ONE, Sym("inf"))) if (float(lead_ratio) * sign_t < 0) else Sym("inf")
            return simplify(res_inf), "dominant degree growth"

        # Rewrite x -> 1/u as u -> 0+ for general expressions like (1 + 1/x)^x
        sgn = ONE if t_val > 0 else NEG_ONE
        u_sym = Sym("_u_lim")
        rewritten = simplify(subst(e, {var: Mul((sgn, Pow(u_sym, NEG_ONE)))}))
        res_u, note = limit_expr(rewritten, "_u_lim", ZERO, "+")
        return res_u, f"infinity transform ({note})"

    # Handle 1^inf form: b(x)^g(x) when b -> 1 and g -> +/-inf
    if isinstance(e, Pow) and var in e.exp.vars():
        try:
            b0 = float(e.base.evalf({var: t_val}))
            g_probe = float(e.exp.evalf({var: t_val + (1e-6 if side != "-" else -1e-6)}))
            if abs(b0 - 1.0) < 1e-8 and abs(g_probe) > 1e4:
                exponent_lim, note = limit_expr(simplify(Mul((e.exp, Add((e.base, NEG_ONE))))), var, target, side)
                return simplify(Func("exp", (exponent_lim,))), f"1^∞ exponential transform ({note})"
        except Exception:
            pass

    # Finite target: try direct numeric evaluation on raw AST BEFORE subst/simplify
    # (so 0/0 raises ZeroDivisionError instead of simplify collapsing 0*(0^-1) -> 0!)
    try:
        raw_v = e.evalf({var: t_val})
        if isinstance(raw_v, complex) or math.isfinite(float(raw_v)):
            sub_e = subst(e, {var: target})
            return sub_e, "direct substitution"
    except ZeroDivisionError:
        pass
    except Exception:
        pass

    # Quotient 0/0 or inf/inf -> L'Hopital's Rule
    nd = _split_num_den_expr(e)
    if nd is not None:
        num_e, den_e = nd
        eps = -1e-6 if side == "-" else 1e-6
        for step in range(1, 7):
            try:
                nv = float(num_e.evalf({var: t_val + eps}))
                dv = float(den_e.evalf({var: t_val + eps}))
            except Exception:
                break
            is_00 = abs(nv) < 1e-3 and abs(dv) < 1e-3
            is_inf = abs(nv) > 1e3 and abs(dv) > 1e3
            if not (is_00 or is_inf):
                break
            try:
                num_e = diff(num_e, var, 1)
                den_e = diff(den_e, var, 1)
                n0 = float(num_e.evalf({var: t_val}))
                d0 = float(den_e.evalf({var: t_val}))
                if abs(d0) < 1e-11:
                    continue
                if math.isfinite(n0) and math.isfinite(d0):
                    sub_val = simplify(Mul((num_e, Pow(den_e, NEG_ONE))))
                    sv = subst(sub_val, {var: target})
                    return sv, f"L'Hôpital's rule ({step}x)"
            except ZeroDivisionError:
                continue
            except Exception:
                continue

    # Combine sum of fractions e.g. 1/x - 1/sin(x)
    if isinstance(e, Add) and len(e.terms) >= 2:
        nd_parts = [_split_num_den_expr(t) for t in e.terms]
        if all(p is not None for p in nd_parts):
            common_den = ONE
            for _, d in nd_parts:  # type: ignore
                common_den = simplify(Mul((common_den, d)))
            num_terms = []
            for j, (nj, dj) in enumerate(nd_parts):  # type: ignore
                others = [nd_parts[k][1] for k in range(len(nd_parts)) if k != j]  # type: ignore
                num_terms.append(Mul((nj, *others)))
            combined = simplify(Mul((Add(tuple(num_terms)), Pow(common_den, NEG_ONE))))
            if combined != e:
                return limit_expr(combined, var, target, side)

    # Numeric fallback limit probe
    deltas = [-1e-4, -1e-6, -1e-8] if side == "-" else [1e-4, 1e-6, 1e-8]
    vals = []
    for d in deltas:
        try:
            vals.append(float(e.evalf({var: t_val + d})))
        except Exception:
            pass
    if len(vals) >= 2 and abs(vals[-1] - vals[-2]) < 1e-4 and math.isfinite(vals[-1]):
        if side == "":
            # Check left limit agrees
            try:
                lv = float(e.evalf({var: t_val - 1e-7}))
                if abs(lv - vals[-1]) > 1e-3:
                    raise ValueError(f"Left limit ({fmt_real(lv)}) ≠ Right limit ({fmt_real(vals[-1])})")
            except ValueError:
                raise
            except Exception:
                pass
        fr = _rationalize(vals[-1], 1000, 1e-7)
        return (Num(fr) if fr is not None else Num(vals[-1])), "numerical limit convergence"

    raise ValueError("Limit does not exist or could not be determined")


def taylor_series(expr: Expr, var: str, x0: Expr = ZERO, order: int = 5) -> Expr:
    order = max(0, min(order, 10))
    terms: list[Expr] = []
    cur = simplify(expr)
    fact = 1
    dx = simplify(Add((Sym(var), Mul((NEG_ONE, x0)))))
    for k in range(order + 1):
        val_at = simplify(subst(cur, {var: x0}))
        if val_at != ZERO:
            coeff = simplify(Mul((val_at, Num(Fraction(1, fact)))))
            t = coeff if k == 0 else simplify(Mul((coeff, dx if k == 1 else Pow(dx, Num(Fraction(k))))))
            terms.append(t)
        if k < order:
            cur = diff(cur, var, 1)
            fact *= (k + 1)
    return simplify(Add(tuple(terms))) if terms else ZERO


# =============================================================================
# Linear Algebra (Exact Fraction + Complex Matrices & Vectors)
# =============================================================================

def _parse_bracket_list(s: str) -> Any:
    """Parse matrix/vector literal like [[1,2],[3,4]] or [1 2; 3 4] into nested Expr lists."""
    txt = s.strip()
    if not (txt.startswith("[") and txt.endswith("]")):
        raise ValueError("Expected bracketed vector/matrix")
    # Support semicolon MATLAB-style rows: [1 2; 3 4]
    if ";" in txt and "[[" not in txt:
        inner = txt[1:-1].strip()
        rows_s = [r.strip() for r in inner.split(";") if r.strip()]
        rows = []
        for rs in rows_s:
            if "," in rs:
                cells = [c.strip() for c in rs.split(",") if c.strip()]
            else:
                cells = [c.strip() for c in rs.split() if c.strip()]
            rows.append([_scalar_from_str(c) for c in cells])
        return rows

    # Depth-aware split for standard nested [[...],[...]] or [a, b, c]
    inner = txt[1:-1].strip()
    if not inner:
        return []
    elems = _split_top_level(inner, ",")
    if any(el.strip().startswith("[") for el in elems):
        return [_parse_bracket_list(el.strip()) for el in elems]
    return [_scalar_from_str(el.strip()) for el in elems]


def _split_top_level(s: str, sep: str = ",") -> list[str]:
    out = []
    depth = 0
    buf = []
    for ch in s:
        if ch in "([":
            depth += 1
        elif ch in ")]":
            depth = max(0, depth - 1)
        if ch == sep and depth == 0:
            out.append("".join(buf))
            buf = []
        else:
            buf.append(ch)
    if buf or s.endswith(sep):
        out.append("".join(buf))
    return out


def _scalar_from_str(s: str) -> Fraction | float | complex:
    e = parse_expr(s)
    if isinstance(e, Num):
        return e.val
    if e.vars():
        raise ValueError(f"Non-numeric matrix entry '{s}'")
    v = e.evalf({})
    if isinstance(v, complex):
        return v
    fr = _rationalize(float(v), 10000, 1e-10)
    return fr if fr is not None else float(v)


def _is_matrix(x: Any) -> bool:
    return isinstance(x, list) and len(x) > 0 and isinstance(x[0], list)


def _is_vector(x: Any) -> bool:
    return isinstance(x, list) and (len(x) == 0 or not isinstance(x[0], list))


def fmt_vec(v: list[Any]) -> str:
    return "[" + ", ".join(fmt_real(x) for x in v) + "]"


def fmt_mat(M: list[list[Any]]) -> str:
    return "[" + ", ".join(fmt_vec(r) for r in M) + "]"


def fmt_mat_lines(M: list[list[Any]]) -> str:
    rows = [[fmt_real(x) for x in r] for r in M]
    widths = [max(len(r[j]) for r in rows) for j in range(len(rows[0]))] if rows and rows[0] else []
    return "\n".join("  [ " + "  ".join(rows[i][j].rjust(widths[j]) for j in range(len(rows[i]))) + " ]" for i in range(len(rows)))


def mat_transpose(M: list[list[Any]]) -> list[list[Any]]:
    return [[M[r][c] for r in range(len(M))] for c in range(len(M[0]))]


def mat_mul(A: list[list[Any]], B: list[list[Any]]) -> list[list[Any]]:
    if len(A[0]) != len(B):
        raise ValueError(f"Incompatible matrix dimensions ({len(A)}x{len(A[0])} vs {len(B)}x{len(B[0])})")
    out = []
    for i in range(len(A)):
        row = []
        for j in range(len(B[0])):
            acc: Any = Fraction(0)
            for k in range(len(B)):
                acc = _combine_scalar(acc, _combine_scalar(A[i][k], B[k][j], "*"), "+")
            row.append(acc)
        out.append(row)
    return out


def mat_add(A: list[list[Any]], B: list[list[Any]], sign: int = 1) -> list[list[Any]]:
    if len(A) != len(B) or len(A[0]) != len(B[0]):
        raise ValueError("Matrix dimensions must match")
    return [
        [_combine_scalar(A[i][j], _combine_scalar(Fraction(sign), B[i][j], "*"), "+") for j in range(len(A[0]))]
        for i in range(len(A))
    ]


def mat_rref(M: list[list[Any]]) -> tuple[list[list[Any]], int, list[int]]:
    A = [list(r) for r in M]
    rows, cols = len(A), len(A[0])
    piv_cols: list[int] = []
    r = 0
    for c in range(cols):
        if r >= rows:
            break
        piv = None
        best_mag = 0.0
        for i in range(r, rows):
            mag = abs(A[i][c])
            if mag > 1e-11 and mag > best_mag:
                best_mag = mag
                piv = i
        if piv is None:
            continue
        A[r], A[piv] = A[piv], A[r]
        pv = A[r][c]
        A[r] = [x / pv if isinstance(x, Fraction) and isinstance(pv, Fraction) else x / pv for x in A[r]]
        for i in range(rows):
            if i != r and not _is_zero_val(A[i][c]):
                fac = A[i][c]
                A[i] = [A[i][j] - fac * A[r][j] for j in range(cols)]
        piv_cols.append(c)
        r += 1
    return A, len(piv_cols), piv_cols


def mat_det(M: list[list[Any]]) -> Any:
    n = len(M)
    if n != len(M[0]):
        raise ValueError("Determinant requires a square matrix")
    A = [list(r) for r in M]
    sign = Fraction(1)
    det_acc: Any = Fraction(1)
    for c in range(n):
        piv = None
        for i in range(c, n):
            if not _is_zero_val(A[i][c]):
                piv = i
                break
        if piv is None:
            return Fraction(0)
        if piv != c:
            A[c], A[piv] = A[piv], A[c]
            sign = -sign
        pv = A[c][c]
        det_acc = det_acc * pv
        for i in range(c + 1, n):
            if not _is_zero_val(A[i][c]):
                fac = A[i][c] / pv
                for j in range(c, n):
                    A[i][j] = A[i][j] - fac * A[c][j]
    return sign * det_acc


def mat_inv(M: list[list[Any]]) -> list[list[Any]]:
    n = len(M)
    if n != len(M[0]):
        raise ValueError("Inverse requires a square matrix")
    aug = [list(M[i]) + [Fraction(1) if i == j else Fraction(0) for j in range(n)] for i in range(n)]
    rref, rank, _ = mat_rref(aug)
    if rank < n:
        raise ValueError("Matrix is singular (det = 0, not invertible)")
    return [row[n:] for row in rref]


def mat_pow(M: list[list[Any]], k: int) -> list[list[Any]]:
    n = len(M)
    if n != len(M[0]):
        raise ValueError("Matrix power requires square matrix")
    if k < 0:
        M = mat_inv(M)
        k = -k
    res: list[list[Any]] = [[Fraction(1) if i == j else Fraction(0) for j in range(n)] for i in range(n)]
    base = M
    while k > 0:
        if k & 1:
            res = mat_mul(res, base)
        base = mat_mul(base, base)
        k >>= 1
    return res


def mat_nullspace(M: list[list[Any]]) -> list[list[Any]]:
    rref, _, piv_cols = mat_rref(M)
    cols = len(M[0])
    piv_set = set(piv_cols)
    free_cols = [c for c in range(cols) if c not in piv_set]
    basis = []
    for fc in free_cols:
        vec = [Fraction(0)] * cols
        vec[fc] = Fraction(1)
        for r_idx, pc in enumerate(piv_cols):
            vec[pc] = -rref[r_idx][fc]
        basis.append(vec)
    return basis


def mat_solve(A: list[list[Any]], b: list[Any]) -> dict[str, Any]:
    if len(A) != len(b):
        raise ValueError("Dimension mismatch between A and b")
    n_vars = len(A[0])
    aug = [list(A[i]) + [b[i]] for i in range(len(A))]
    rref, _, piv_cols = mat_rref(aug)
    if n_vars in piv_cols:
        return {"status": "inconsistent", "solution": None, "rref": rref}
    piv_set = set(piv_cols)
    free = [c for c in range(n_vars) if c not in piv_set]
    if not free:
        sol = [Fraction(0)] * n_vars
        for r_idx, pc in enumerate(piv_cols):
            sol[pc] = rref[r_idx][n_vars]
        return {"status": "unique", "solution": sol, "rref": rref}
    # Particular + homogeneous nullspace
    part = [Fraction(0)] * n_vars
    for r_idx, pc in enumerate(piv_cols):
        part[pc] = rref[r_idx][n_vars]
    null_basis = mat_nullspace(A)
    return {"status": "infinite", "particular": part, "nullspace": null_basis, "rref": rref}


def mat_lu(M: list[list[Any]]) -> tuple[list[list[Any]], list[list[Any]]]:
    n = len(M)
    if n != len(M[0]):
        raise ValueError("LU requires square matrix")
    L = [[Fraction(1) if i == j else Fraction(0) for j in range(n)] for i in range(n)]
    U = [[Fraction(0) for _ in range(n)] for _ in range(n)]
    for i in range(n):
        for k in range(i, n):
            s = sum(L[i][j] * U[j][k] for j in range(i))
            U[i][k] = M[i][k] - s
        if _is_zero_val(U[i][i]):
            raise ValueError("Zero pivot in Doolittle LU")
        for k in range(i + 1, n):
            s = sum(L[k][j] * U[j][i] for j in range(i))
            L[k][i] = (M[k][i] - s) / U[i][i]
    return L, U


def mat_qr(M: list[list[Any]]) -> tuple[list[list[float]], list[list[float]]]:
    m, n = len(M), len(M[0])
    A = [[float(M[i][j]) for j in range(n)] for i in range(m)]
    Q = [[0.0] * n for _ in range(m)]
    R = [[0.0] * n for _ in range(n)]
    for j in range(n):
        v = [A[i][j] for i in range(m)]
        for i in range(j):
            q_i = [Q[k][i] for k in range(m)]
            R[i][j] = sum(q_i[k] * v[k] for k in range(m))
            v = [v[k] - R[i][j] * q_i[k] for k in range(m)]
        norm = math.sqrt(sum(x * x for x in v))
        R[j][j] = norm
        if norm > 1e-12:
            for i in range(m):
                Q[i][j] = v[i] / norm
    return Q, R


def mat_charpoly(M: list[list[Any]]) -> list[Any]:
    """Faddeev-LeVerrier characteristic polynomial coeffs [c_n, c_{n-1}, ..., c_0] for det(lambda*I - M)."""
    n = len(M)
    if n != len(M[0]):
        raise ValueError("Characteristic polynomial requires square matrix")
    I = [[Fraction(1) if i == j else Fraction(0) for j in range(n)] for i in range(n)]
    coeffs: list[Any] = [Fraction(1)]
    B = [[Fraction(0) for _ in range(n)] for _ in range(n)]
    for k in range(1, n + 1):
        AB = mat_mul(M, B) if k > 1 else [[Fraction(0) for _ in range(n)] for _ in range(n)]
        M_cur = AB if k > 1 else [[Fraction(0) for _ in range(n)] for _ in range(n)]
        if k > 1:
            ck_prev = coeffs[-1]
            # B_{k} = A*B_{k-1} + c_{n-k+1}*I
            B_tmp = mat_add(mat_mul(M, B), [[ck_prev * I[i][j] for j in range(n)] for i in range(n)])
        else:
            B_tmp = I
        MB = mat_mul(M, B_tmp)
        tr = Fraction(0)
        for i in range(n):
            tr = tr + MB[i][i]
        ck = -tr / Fraction(k)
        coeffs.append(ck)
        B = B_tmp
    return coeffs


def _solve_quadratic_vals(a: Any, b: Any, c: Any) -> list[Any]:
    disc = b * b - 4 * a * c
    if not isinstance(disc, complex) and float(disc) >= 0:
        d = float(disc)
        sd = math.sqrt(d)
        r1 = (-float(b) + sd) / (2.0 * float(a))
        r2 = (-float(b) - sd) / (2.0 * float(a))
        fr1, fr2 = _rationalize(r1), _rationalize(r2)
        return [fr1 if fr1 is not None else r1, fr2 if fr2 is not None else r2]
    sd = cmath.sqrt(complex(disc))
    return [(-complex(b) + sd) / (2 * complex(a)), (-complex(b) - sd) / (2 * complex(a))]


def _solve_cubic_vals(a: Any, b: Any, c: Any, d: Any) -> list[Any]:
    """Solve a*x^3 + b*x^2 + c*x + d = 0 (real/complex roots, exact rational search first)."""
    a_f, b_f, c_f, d_f = float(a), float(b), float(c), float(d)
    # Try depressed Cardano + rational root hint
    p = (3 * a_f * c_f - b_f * b_f) / (3 * a_f * a_f)
    q = (2 * b_f**3 - 9 * a_f * b_f * c_f + 27 * a_f**2 * d_f) / (27 * a_f**3)
    disc = (q / 2.0) ** 2 + (p / 3.0) ** 3
    shift = -b_f / (3.0 * a_f)
    roots: list[Any] = []
    if disc > 1e-11:
        u = math.copysign(abs(-q / 2.0 + math.sqrt(disc)) ** (1 / 3), -q / 2.0 + math.sqrt(disc))
        v = math.copysign(abs(-q / 2.0 - math.sqrt(disc)) ** (1 / 3), -q / 2.0 - math.sqrt(disc))
        t1 = u + v
        r1 = t1 + shift
        re_23 = -0.5 * t1 + shift
        im_23 = (math.sqrt(3) / 2.0) * (u - v)
        roots = [r1, complex(re_23, im_23), complex(re_23, -im_23)]
    elif abs(p) < 1e-12 and abs(q) < 1e-12:
        roots = [shift, shift, shift]
    else:
        r_ang = math.sqrt(-p / 3.0)
        cos_phi = max(-1.0, min(1.0, (-q / 2.0) / (r_ang ** 3)))
        phi = math.acos(cos_phi)
        for k in range(3):
            roots.append(2.0 * r_ang * math.cos((phi + 2.0 * math.pi * k) / 3.0) + shift)
    cleaned: list[Any] = []
    for rt in roots:
        if isinstance(rt, complex):
            if abs(rt.imag) < 1e-9:
                fr = _rationalize(rt.real)
                cleaned.append(fr if fr is not None else _snap_float(rt.real))
            else:
                cleaned.append(complex(_snap_float(rt.real), _snap_float(rt.imag)))
        else:
            fr = _rationalize(rt)
            cleaned.append(fr if fr is not None else _snap_float(rt))
    return cleaned


def mat_eigen(M: list[list[Any]]) -> dict[str, Any]:
    n = len(M)
    if n != len(M[0]):
        raise ValueError("Eigenvalues require a square matrix")
    cp = mat_charpoly(M)
    eigs: list[Any] = []
    if n == 1:
        eigs = [M[0][0]]
    elif n == 2:
        eigs = _solve_quadratic_vals(cp[0], cp[1], cp[2])
    elif n == 3 and all(not isinstance(x, complex) for x in cp):
        eigs = _solve_cubic_vals(cp[0], cp[1], cp[2], cp[3])
    else:
        # QR iteration for real eigenvalues of symmetric / real matrices
        Ak = [[float(M[i][j]) for j in range(n)] for i in range(n)]
        for _ in range(120):
            Q, R = mat_qr(Ak)
            Ak = mat_mul(R, Q)
            off = sum(abs(Ak[i][j]) for i in range(n) for j in range(n) if i != j)
            if off < 1e-9:
                break
        eigs = [(_rationalize(Ak[i][i]) or _snap_float(Ak[i][i])) for i in range(n)]

    # Deduplicate close eigenvalues & compute eigenspaces (A - lambda*I) v = 0
    unique_eigs: list[Any] = []
    for ev in eigs:
        if not any(abs(complex(ev) - complex(u)) < 1e-7 for u in unique_eigs):
            unique_eigs.append(ev)

    pairs: list[tuple[Any, list[list[Any]]]] = []
    for ev in unique_eigs:
        shifted = [
            [M[i][j] - (ev if i == j else 0) for j in range(n)]
            for i in range(n)
        ]
        basis = mat_nullspace(shifted)
        if not basis:
            # Numeric SVD/nullspace fallback for floating eigenvalues
            rref, _, pivs = mat_rref([[float(x) if not isinstance(x, complex) else x for x in row] for row in shifted])
            free = [c for c in range(n) if c not in set(pivs)]
            for fc in free:
                v = [0.0] * n
                v[fc] = 1.0
                for ri, pc in enumerate(pivs):
                    v[pc] = -rref[ri][fc]
                basis.append(v)
        pairs.append((ev, basis))
    return {"charpoly": cp, "eigenvalues": eigs, "pairs": pairs}


# =============================================================================
# Vector Operations
# =============================================================================

def vec_dot(a: list[Any], b: list[Any]) -> Any:
    if len(a) != len(b):
        raise ValueError("Vectors must have equal dimension")
    acc: Any = Fraction(0)
    for x, y in zip(a, b):
        acc = _combine_scalar(acc, _combine_scalar(x, y, "*"), "+")
    return acc


def vec_cross(a: list[Any], b: list[Any]) -> list[Any]:
    if len(a) != 3 or len(b) != 3:
        raise ValueError("Cross product requires 3D vectors")
    return [
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    ]


def vec_norm(a: list[Any]) -> float:
    return math.sqrt(sum(abs(x) ** 2 for x in a))


# =============================================================================
# Classical & Coordinate Geometry Engine (2D & 3D)
# =============================================================================

def _parse_points(text: str) -> list[tuple[float, ...]]:
    pts = []
    for m in re.finditer(r"\(([^()]+)\)", text):
        parts = [p.strip() for p in m.group(1).split(",")]
        if len(parts) in (2, 3):
            try:
                vals = tuple(float(parse_expr(p).evalf({})) for p in parts)
                pts.append(vals)
            except Exception:
                pass
    return pts


def _parse_kv_nums(text: str) -> dict[str, float]:
    out: dict[str, float] = {}
    for m in re.finditer(r"\b([a-zA-Z_][a-zA-Z0-9_]*)\s*=\s*([+-]?(?:\d+(?:\.\d+)?|\.\d+|pi(?:/\d+)?)(?:\s*(?:deg|rad))?)", text, re.I):
        k = m.group(1).lower()
        raw = m.group(2).strip()
        is_deg = raw.lower().endswith("deg")
        raw_num = re.sub(r"\s*(?:deg|rad)$", "", raw, flags=re.I).strip()
        try:
            val = float(parse_expr(raw_num).evalf({}))
            if is_deg:
                out[k + "_deg"] = val
                val = math.radians(val)
            out[k] = val
        except Exception:
            pass
    return out


def _line_from_2pts(p1: tuple[float, ...], p2: tuple[float, ...]) -> tuple[float, float, float]:
    x1, y1 = p1[0], p1[1]
    x2, y2 = p2[0], p2[1]
    if abs(x1 - x2) < 1e-12 and abs(y1 - y2) < 1e-12:
        raise ValueError("Points must be distinct")
    # (y1 - y2)x + (x2 - x1)y + (x1*y2 - x2*y1) = 0
    a = y1 - y2
    b = x2 - x1
    c = x1 * y2 - x2 * y1
    return a, b, c


def _fmt_line_eq(a: float, b: float, c: float) -> tuple[str, str]:
    # Standard form ax + by + c = 0 (normalize sign)
    if a < 0 or (abs(a) < 1e-11 and b < 0):
        a, b, c = -a, -b, -c
    terms = []
    if abs(a) > 1e-11:
        terms.append(f"{'' if abs(a - 1) < 1e-10 else fmt_real(a)}x")
    if abs(b) > 1e-11:
        bs = f"{'' if abs(abs(b) - 1) < 1e-10 else fmt_real(abs(b))}y"
        terms.append((" + " if b > 0 else " - ") + bs if terms else (bs if b > 0 else "-" + bs))
    if abs(c) > 1e-11:
        terms.append((" + " if c > 0 else " - ") + fmt_real(abs(c)))
    std = "".join(terms) + " = 0"
    if abs(b) > 1e-11:
        m = -a / b
        k = -c / b
        slope_s = f"{fmt_real(m)}x" if abs(m) > 1e-11 else ""
        if abs(k) > 1e-11:
            int_s = (f" + {fmt_real(k)}" if k > 0 else f" - {fmt_real(-k)}") if slope_s else fmt_real(k)
        else:
            int_s = "" if slope_s else "0"
        si = f"y = {slope_s}{int_s}".strip()
    else:
        si = f"x = {fmt_real(-c / a)}"
    return si, std


def _parse_line_abc(s: str) -> tuple[float, float, float] | None:
    """Parse ax + by + c = 0 or y = mx + c into (a, b, c)."""
    eq = s.strip()
    if "=" in eq:
        lhs, rhs = eq.split("=", 1)
        expr_s = f"({lhs}) - ({rhs})"
    else:
        expr_s = eq
    e = parse_expr(expr_s)
    if e.vars() - {"x", "y"}:
        return None
    c = float(e.evalf({"x": 0.0, "y": 0.0}))
    a = float(e.evalf({"x": 1.0, "y": 0.0})) - c
    b = float(e.evalf({"x": 0.0, "y": 1.0})) - c
    return a, b, c


def solve_geometry(query: str) -> dict[str, Any] | None:
    q = query.strip()
    low = q.lower()
    pts = _parse_points(q)
    kv = _parse_kv_nums(q)

    # 1. Distance between two 2D/3D points
    if re.match(r"^(?:dist|distance)\b", low) and "line" not in low and "plane" not in low and len(pts) == 2:
        p1, p2 = pts[0], pts[1]
        if len(p1) != len(p2):
            raise ValueError("Points must have same dimension")
        d = math.sqrt(sum((a - b) ** 2 for a, b in zip(p1, p2)))
        ans = fmt_real(d)
        sub = [
            f"Points: {p1} -> {p2}",
            f"Δ = ({', '.join(fmt_real(b - a) for a, b in zip(p1, p2))})",
            f"Euclidean Distance = {ans}",
        ]
        return {"answer": ans, "subtitle": f"Distance {p1} ↔ {p2}", "badge": "Geometry", "preview": "\n".join(sub)}

    # 2. Point to Line distance: distance from (x,y) to line 3x+4y-5=0
    if re.search(r"dist(?:ance)?\b.*\bline\b", low) and len(pts) == 1:
        m_line = re.search(r"line\s+(.+)$", q, re.I)
        if m_line:
            abc = _parse_line_abc(m_line.group(1))
            if abc:
                a, b, c = abc
                x0, y0 = pts[0][0], pts[0][1]
                denom = math.hypot(a, b)
                dist_v = abs(a * x0 + b * y0 + c) / denom
                # Foot of perpendicular: (x0 - a*k, y0 - b*k), k = (ax0+by0+c)/(a^2+b^2)
                k = (a * x0 + b * y0 + c) / (a * a + b * b)
                fx, fy = x0 - a * k, y0 - b * k
                rx, ry = x0 - 2 * a * k, y0 - 2 * b * k
                ans = fmt_real(dist_v)
                prev = "\n".join([
                    f"Point: ({fmt_real(x0)}, {fmt_real(y0)})",
                    f"Line: {_fmt_line_eq(a, b, c)[1]}",
                    f"Perpendicular Distance: {ans}",
                    f"Foot of Perpendicular: ({fmt_real(fx)}, {fmt_real(fy)})",
                    f"Reflection across Line: ({fmt_real(rx)}, {fmt_real(ry)})",
                ])
                return {"answer": ans, "subtitle": f"Foot ({fmt_real(fx)}, {fmt_real(fy)})", "badge": "Geometry", "preview": prev}

    # 3. Midpoint / Section formula
    if re.match(r"^(?:midpoint|mid)\b", low) and len(pts) == 2:
        p1, p2 = pts[0], pts[1]
        if len(p1) == len(p2):
            mid = tuple(0.5 * (a + b) for a, b in zip(p1, p2))
            ans = "(" + ", ".join(fmt_real(x) for x in mid) + ")"
            return {"answer": ans, "subtitle": f"Midpoint of {p1} and {p2}", "badge": "Geometry", "preview": f"Midpoint = {ans}"}

    if re.match(r"^section\b", low) and len(pts) == 2:
        m_rat = re.search(r"ratio\s+([+-]?\d+(?:\.\d+)?)\s*:\s*([+-]?\d+(?:\.\d+)?)", low)
        if m_rat:
            m_r, n_r = float(m_rat.group(1)), float(m_rat.group(2))
            ext = "external" in low
            den = (m_r - n_r) if ext else (m_r + n_r)
            p1, p2 = pts[0], pts[1]
            res = tuple(((m_r * b - n_r * a) if ext else (m_r * b + n_r * a)) / den for a, b in zip(p1, p2))
            ans = "(" + ", ".join(fmt_real(x) for x in res) + ")"
            return {"answer": ans, "subtitle": f"Section point ({'external' if ext else 'internal'} {m_r:g}:{n_r:g})", "badge": "Geometry", "preview": f"Point = {ans}"}

    # 4. Slope / Collinearity
    if re.match(r"^slope\b", low) and len(pts) == 2:
        dx = pts[1][0] - pts[0][0]
        dy = pts[1][1] - pts[0][1]
        ans = "∞ (vertical)" if abs(dx) < 1e-12 else fmt_real(dy / dx)
        ang = math.degrees(math.atan2(dy, dx))
        return {"answer": ans, "subtitle": f"Angle: {fmt_real(ang)}°", "badge": "Geometry", "preview": f"Slope m = {ans}\nInclination = {fmt_real(ang)}°"}

    if re.match(r"^collinear\b", low) and len(pts) >= 3:
        x1, y1 = pts[0][0], pts[0][1]
        x2, y2 = pts[1][0], pts[1][1]
        col = all(abs((x2 - x1) * (p[1] - y1) - (y2 - y1) * (p[0] - x1)) < 1e-9 for p in pts[2:])
        ans = "Yes (Collinear)" if col else "No (Not Collinear)"
        return {"answer": ans, "subtitle": f"Checked {len(pts)} points", "badge": "Geometry", "preview": f"Collinear: {ans}"}

    # 5. Line intersection
    if re.match(r"^(?:line\s+intersect|intersect)\b", low):
        body = re.sub(r"^(?:line\s+intersect|intersect)\s+", "", q, flags=re.I)
        parts = re.split(r"\s+(?:and|with|,)\s+", body, maxsplit=1, flags=re.I)
        if len(parts) == 2:
            l1 = _parse_line_abc(parts[0])
            l2 = _parse_line_abc(parts[1])
            if l1 and l2:
                a1, b1, c1 = l1
                a2, b2, c2 = l2
                det = a1 * b2 - a2 * b1
                if abs(det) < 1e-11:
                    ans = "Coincident (∞ solutions)" if abs(a1 * c2 - a2 * c1) < 1e-11 else "Parallel (No intersection)"
                    return {"answer": ans, "subtitle": f"{parts[0]} || {parts[1]}", "badge": "Geometry", "preview": ans}
                ix = (b1 * c2 - b2 * c1) / det
                iy = (c1 * a2 - c2 * a1) / det
                dot = a1 * a2 + b1 * b2
                ang = math.degrees(math.acos(max(-1.0, min(1.0, abs(dot) / (math.hypot(a1, b1) * math.hypot(a2, b2))))))
                ans = f"({fmt_real(ix)}, {fmt_real(iy)})"
                prev = f"Intersection: {ans}\nAcute angle between lines: {fmt_real(ang)}°"
                return {"answer": ans, "subtitle": f"Angle: {fmt_real(ang)}°", "badge": "Geometry", "preview": prev}

    # 6. Line equation from 2 points or point + slope
    if re.match(r"^line\b", low) and len(pts) == 2:
        a, b, c = _line_from_2pts(pts[0], pts[1])
        si, std = _fmt_line_eq(a, b, c)
        x_int = "none" if abs(a) < 1e-11 else fmt_real(-c / a)
        y_int = "none" if abs(b) < 1e-11 else fmt_real(-c / b)
        prev = f"Slope-Intercept: {si}\nStandard Form: {std}\nx-intercept: {x_int}\ny-intercept: {y_int}"
        return {"answer": si, "subtitle": std, "badge": "Geometry", "preview": prev}

    if re.match(r"^line\b", low) and len(pts) == 1 and ("m" in kv or "slope" in kv):
        m = kv.get("m", kv.get("slope", 0.0))
        x0, y0 = pts[0][0], pts[0][1]
        si, std = _fmt_line_eq(m, -1.0, y0 - m * x0)
        return {"answer": si, "subtitle": std, "badge": "Geometry", "preview": f"Slope-Intercept: {si}\nStandard Form: {std}"}

    # 7. Coordinate Triangle (3 points) -> Area, Perimeter, Centroid, Circumcenter, Incenter, Orthocenter!
    if re.match(r"^triangle\b", low) and len(pts) == 3:
        (x1, y1), (x2, y2), (x3, y3) = pts[0][:2], pts[1][:2], pts[2][:2]
        area = 0.5 * abs(x1 * (y2 - y3) + x2 * (y3 - y1) + x3 * (y1 - y2))
        a = math.hypot(x2 - x3, y2 - y3)
        b = math.hypot(x1 - x3, y1 - y3)
        c = math.hypot(x1 - x2, y1 - y2)
        perim = a + b + c
        gx, gy = (x1 + x2 + x3) / 3.0, (y1 + y2 + y3) / 3.0
        extra: list[tuple[str, str]] = []
        if area > 1e-10:
            ix = (a * x1 + b * x2 + c * x3) / perim
            iy = (a * y1 + b * y2 + c * y3) / perim
            inradius = 2.0 * area / perim
            d_c = 2.0 * (x1 * (y2 - y3) + x2 * (y3 - y1) + x3 * (y1 - y2))
            cx = ((x1**2 + y1**2) * (y2 - y3) + (x2**2 + y2**2) * (y3 - y1) + (x3**2 + y3**2) * (y1 - y2)) / d_c
            cy = ((x1**2 + y1**2) * (x3 - x2) + (x2**2 + y2**2) * (x1 - x3) + (x3**2 + y3**2) * (x2 - x1)) / d_c
            R = math.hypot(x1 - cx, y1 - cy)
            # Euler line: H = 3*G - 2*O
            hx, hy = 3.0 * gx - 2.0 * cx, 3.0 * gy - 2.0 * cy
            extra = [
                ("Centroid G", f"({fmt_real(gx)}, {fmt_real(gy)})"),
                ("Circumcenter O", f"({fmt_real(cx)}, {fmt_real(cy)})  R={fmt_real(R)}"),
                ("Incenter I", f"({fmt_real(ix)}, {fmt_real(iy)})  r={fmt_real(inradius)}"),
                ("Orthocenter H", f"({fmt_real(hx)}, {fmt_real(hy)})"),
            ]
        ans = f"Area = {fmt_real(area)}"
        prev_lines = [
            f"Vertices: ({x1:g},{y1:g}), ({x2:g},{y2:g}), ({x3:g},{y3:g})",
            f"Sides: a={fmt_real(a)}, b={fmt_real(b)}, c={fmt_real(c)}",
            f"Area = {fmt_real(area)}  ·  Perimeter = {fmt_real(perim)}",
        ] + [f"{k}: {v}" for k, v in extra]
        return {
            "answer": ans,
            "subtitle": f"Perimeter={fmt_real(perim)} · Centroid=({fmt_real(gx)}, {fmt_real(gy)})",
            "badge": "Coord Geom",
            "preview": "\n".join(prev_lines),
            "sub_items": extra,
        }

    # 8. Classical Triangle by 3 sides or SAS
    if re.match(r"^triangle\b", low) and not pts:
        if "a" in kv and "b" in kv and ("angle" in kv or "gamma" in kv or "c_angle" in kv):
            a = kv["a"]
            b = kv["b"]
            ang = kv.get("angle", kv.get("gamma", kv.get("c_angle", 0.0)))
            c = math.sqrt(max(0.0, a * a + b * b - 2 * a * b * math.cos(ang)))
            sides = [a, b, c]
        else:
            nums = [float(x) for x in re.findall(r"(?<![a-zA-Z0-9_.])([+-]?\d+(?:\.\d+)?)", re.sub(r"triangle|sides?", "", low))]
            sides = nums[:3]
        if len(sides) == 3:
            a, b, c = sides
            if a + b <= c or a + c <= b or b + c <= a or min(sides) <= 0:
                raise ValueError("Invalid triangle: fails triangle inequality")
            s = 0.5 * (a + b + c)
            area = math.sqrt(s * (s - a) * (s - b) * (s - c))
            A = math.degrees(math.acos(max(-1.0, min(1.0, (b * b + c * c - a * a) / (2 * b * c)))))
            B = math.degrees(math.acos(max(-1.0, min(1.0, (a * a + c * c - b * b) / (2 * a * c)))))
            C = 180.0 - A - B
            r_in = area / s
            R_circ = (a * b * c) / (4.0 * area)
            kind_side = "Equilateral" if abs(a - b) < 1e-9 and abs(b - c) < 1e-9 else ("Isosceles" if (abs(a - b) < 1e-9 or abs(b - c) < 1e-9 or abs(a - c) < 1e-9) else "Scalene")
            mx_ang = max(A, B, C)
            kind_ang = "Right" if abs(mx_ang - 90.0) < 1e-7 else ("Obtuse" if mx_ang > 90.0 else "Acute")
            ans = f"Area = {fmt_real(area)}"
            prev = "\n".join([
                f"Type: {kind_ang} {kind_side} Triangle",
                f"Sides: a={fmt_real(a)}, b={fmt_real(b)}, c={fmt_real(c)}",
                f"Angles: A={fmt_real(A)}°, B={fmt_real(B)}°, C={fmt_real(C)}°",
                f"Area = {fmt_real(area)}  ·  Perimeter = {fmt_real(2 * s)}",
                f"Inradius r = {fmt_real(r_in)}  ·  Circumradius R = {fmt_real(R_circ)}",
            ])
            return {"answer": ans, "subtitle": f"{kind_ang} {kind_side} · Angles {fmt_real(A)}°, {fmt_real(B)}°, {fmt_real(C)}°", "badge": "Geometry", "preview": prev}

    # 9. Coordinate & Classical Circles
    if re.match(r"^circle\b", low):
        if len(pts) == 3:
            (x1, y1), (x2, y2), (x3, y3) = pts[0][:2], pts[1][:2], pts[2][:2]
            d_c = 2.0 * (x1 * (y2 - y3) + x2 * (y3 - y1) + x3 * (y1 - y2))
            if abs(d_c) < 1e-11:
                raise ValueError("Points are collinear — no unique circle")
            h = ((x1**2 + y1**2) * (y2 - y3) + (x2**2 + y2**2) * (y3 - y1) + (x3**2 + y3**2) * (y1 - y2)) / d_c
            k = ((x1**2 + y1**2) * (x3 - x2) + (x2**2 + y2**2) * (x1 - x3) + (x3**2 + y3**2) * (x2 - x1)) / d_c
            r = math.hypot(x1 - h, y1 - k)
        elif len(pts) == 1 and ("r" in kv or "radius" in kv or re.search(r"radius\s+([0-9.]+)", low)):
            h, k = pts[0][0], pts[0][1]
            r = kv.get("r", kv.get("radius", 0.0))
            if r == 0.0:
                mr = re.search(r"radius\s+([0-9.]+)", low)
                if mr:
                    r = float(mr.group(1))
        elif "r" in kv or "radius" in kv or re.search(r"(?:r|radius)\s*[:=]?\s*([0-9.]+)", low):
            h, k = 0.0, 0.0
            r = kv.get("r", kv.get("radius", 0.0))
            if r == 0.0:
                mr = re.search(r"(?:r|radius)\s*[:=]?\s*([0-9.]+)", low)
                if mr:
                    r = float(mr.group(1))
        elif "=" in q:
            # General circle equation: A(x^2 + y^2) + Dx + Ey + F = 0
            eq_body = re.sub(r"^circle\s+", "", q, flags=re.I).strip()
            lhs_c, rhs_c = eq_body.split("=", 1)
            ce = simplify(Add((parse_expr(lhs_c), Mul((NEG_ONE, parse_expr(rhs_c))))))
            c00 = float(ce.evalf({"x": 0.0, "y": 0.0}))
            ax2 = 0.5 * (float(ce.evalf({"x": 1.0, "y": 0.0})) + float(ce.evalf({"x": -1.0, "y": 0.0})) - 2.0 * c00)
            ay2 = 0.5 * (float(ce.evalf({"x": 0.0, "y": 1.0})) + float(ce.evalf({"x": 0.0, "y": -1.0})) - 2.0 * c00)
            if abs(ax2) > 1e-9 and abs(ax2 - ay2) < 1e-8:
                dx = (float(ce.evalf({"x": 1.0, "y": 0.0})) - float(ce.evalf({"x": -1.0, "y": 0.0}))) / (2.0 * ax2)
                ey = (float(ce.evalf({"x": 0.0, "y": 1.0})) - float(ce.evalf({"x": 0.0, "y": -1.0}))) / (2.0 * ax2)
                f0 = c00 / ax2
                h, k = -0.5 * dx, -0.5 * ey
                r2 = h * h + k * k - f0
                if r2 <= 0:
                    raise ValueError("Imaginary/degenerate circle (r² <= 0)")
                r = math.sqrt(r2)
            else:
                r = 0.0
                h, k = 0.0, 0.0
        else:
            r = 0.0
            h, k = 0.0, 0.0
        if r > 0:
            area = math.pi * r * r
            circ = 2 * math.pi * r
            eq = f"(x {'-' if h >= 0 else '+'} {fmt_real(abs(h))})^2 + (y {'-' if k >= 0 else '+'} {fmt_real(abs(k))})^2 = {fmt_real(r*r)}"
            show_center = bool(pts) or ("=" in q and "r=" not in low)
            ans = f"Center ({fmt_real(h)}, {fmt_real(k)}), r = {fmt_real(r)}" if show_center else f"Area = {fmt_real(area)}, C = {fmt_real(circ)}"
            prev = f"Equation: {eq}\nCenter: ({fmt_real(h)}, {fmt_real(k)})  ·  Radius: {fmt_real(r)}\nArea: {fmt_real(area)}  ·  Circumference: {fmt_real(circ)}"
            return {"answer": ans, "subtitle": eq, "badge": "Geometry", "preview": prev}

    # 10. Polar <-> Cartesian Coordinates
    if re.match(r"^polar\b", low) and len(pts) == 1:
        x, y = pts[0][0], pts[0][1]
        r = math.hypot(x, y)
        th_rad = math.atan2(y, x)
        th_deg = math.degrees(th_rad)
        ans = f"(r={fmt_real(r)}, θ={fmt_real(th_deg)}°)"
        prev = f"Cartesian: ({fmt_real(x)}, {fmt_real(y)})\nr = {fmt_real(r)}\nθ = {fmt_real(th_rad)} rad ({fmt_real(th_deg)}°)"
        return {"answer": ans, "subtitle": f"θ = {fmt_real(th_rad)} rad", "badge": "Coord Geom", "preview": prev}

    if re.match(r"^cartesian\b", low) and len(pts) == 1:
        r = pts[0][0]
        raw_t = re.search(r"\([^,]+,([^)]+)\)", q).group(1).strip()  # type: ignore
        is_deg = "deg" in raw_t.lower() or "°" in raw_t
        t_clean = raw_t.lower().replace("deg", "").replace("rad", "").replace("°", "").strip()
        th = math.radians(float(parse_expr(t_clean).evalf({}))) if is_deg else float(parse_expr(t_clean).evalf({}))
        x, y = r * math.cos(th), r * math.sin(th)
        ans = f"({fmt_real(x)}, {fmt_real(y)})"
        return {"answer": ans, "subtitle": f"From polar r={fmt_real(r)}, θ={fmt_real(th)} rad", "badge": "Coord Geom", "preview": f"Cartesian = {ans}"}

    # 11. Conic Sections (Parabola / Ellipse / Hyperbola)
    if re.match(r"^(?:conic\s+)?parabola\b", low) and "=" in q:
        body = re.sub(r"^(?:conic\s+)?parabola\s+", "", q, flags=re.I).strip()
        lhs_p, rhs_p = body.split("=", 1)
        pe = simplify(Add((parse_expr(lhs_p), Mul((NEG_ONE, parse_expr(rhs_p))))))
        # Test y^2 = 4ax + ... or y = ax^2 + bx + c
        c00 = float(pe.evalf({"x": 0.0, "y": 0.0}))
        ax2 = 0.5 * (float(pe.evalf({"x": 1.0, "y": 0.0})) + float(pe.evalf({"x": -1.0, "y": 0.0})) - 2.0 * c00)
        ay2 = 0.5 * (float(pe.evalf({"x": 0.0, "y": 1.0})) + float(pe.evalf({"x": 0.0, "y": -1.0})) - 2.0 * c00)
        bx = 0.5 * (float(pe.evalf({"x": 1.0, "y": 0.0})) - float(pe.evalf({"x": -1.0, "y": 0.0})))
        dy = 0.5 * (float(pe.evalf({"x": 0.0, "y": 1.0})) - float(pe.evalf({"x": 0.0, "y": -1.0})))
        if abs(ay2) > 1e-9 and abs(ax2) < 1e-9 and abs(bx) > 1e-9:
            # ay2*y^2 + dy*y + bx*x + c00 = 0 -> (y - k)^2 = 4p(x - h)
            p4 = -bx / ay2
            p = p4 / 4.0
            k = -dy / (2.0 * ay2)
            h = (ay2 * k * k - c00) / bx
            ans = f"Focus ({fmt_real(h + p)}, {fmt_real(k)}), Vertex ({fmt_real(h)}, {fmt_real(k)})"
            prev = f"Horizontal Parabola (y - {fmt_real(k)})^2 = {fmt_real(p4)}(x - {fmt_real(h)})\nVertex: ({fmt_real(h)}, {fmt_real(k)})\nFocus: ({fmt_real(h + p)}, {fmt_real(k)})\nDirectrix: x = {fmt_real(h - p)}\nLatus Rectum: {fmt_real(abs(p4))}  ·  e = 1"
            return {"answer": ans, "subtitle": f"Directrix x = {fmt_real(h - p)} · LR = {fmt_real(abs(p4))}", "badge": "Conics", "preview": prev}
        if abs(ax2) > 1e-9 and abs(ay2) < 1e-9 and abs(dy) > 1e-9:
            p4 = -dy / ax2
            p = p4 / 4.0
            h = -bx / (2.0 * ax2)
            k = (ax2 * h * h - c00) / dy
            ans = f"Focus ({fmt_real(h)}, {fmt_real(k + p)}), Vertex ({fmt_real(h)}, {fmt_real(k)})"
            prev = f"Vertical Parabola (x - {fmt_real(h)})^2 = {fmt_real(p4)}(y - {fmt_real(k)})\nVertex: ({fmt_real(h)}, {fmt_real(k)})\nFocus: ({fmt_real(h)}, {fmt_real(k + p)})\nDirectrix: y = {fmt_real(k - p)}\nLatus Rectum: {fmt_real(abs(p4))}  ·  e = 1"
            return {"answer": ans, "subtitle": f"Directrix y = {fmt_real(k - p)} · LR = {fmt_real(abs(p4))}", "badge": "Conics", "preview": prev}

    if re.match(r"^(?:conic\s+)?ellipse\b", low) and "a" in kv and "b" in kv:
        a, b = max(kv["a"], kv["b"]), min(kv["a"], kv["b"])
        c = math.sqrt(max(0.0, a * a - b * b))
        ecc = c / a
        lr = 2 * b * b / a
        area = math.pi * a * b
        ans = f"e = {fmt_real(ecc)}, foci (±{fmt_real(c)}, 0)"
        prev = f"Ellipse a={fmt_real(a)}, b={fmt_real(b)}\nEccentricity e = {fmt_real(ecc)}\nFoci: (±{fmt_real(c)}, 0)\nDirectrices: x = ±{fmt_real(a/ecc if ecc>0 else math.inf)}\nLatus Rectum: {fmt_real(lr)}\nArea: {fmt_real(area)}"
        return {"answer": ans, "subtitle": f"Area = {fmt_real(area)} · Latus Rectum = {fmt_real(lr)}", "badge": "Conics", "preview": prev}

    if re.match(r"^(?:conic\s+)?hyperbola\b", low) and "a" in kv and "b" in kv:
        a, b = kv["a"], kv["b"]
        c = math.sqrt(a * a + b * b)
        ecc = c / a
        lr = 2 * b * b / a
        ans = f"e = {fmt_real(ecc)}, foci (±{fmt_real(c)}, 0)"
        prev = f"Hyperbola x^2/{fmt_real(a*a)} - y^2/{fmt_real(b*b)} = 1\nEccentricity e = {fmt_real(ecc)}\nFoci: (±{fmt_real(c)}, 0)\nAsymptotes: y = ±{fmt_real(b/a)}x\nLatus Rectum: {fmt_real(lr)}"
        return {"answer": ans, "subtitle": f"Asymptotes y = ±{fmt_real(b/a)}x", "badge": "Conics", "preview": prev}

    # 12. Regular Polygons & Circle Sectors
    if re.match(r"^sector\b", low) and ("r" in kv or "radius" in kv) and ("angle" in kv or "theta" in kv):
        r = kv.get("r", kv.get("radius", 0.0))
        th = kv.get("angle", kv.get("theta", 0.0))
        arc = r * th
        area = 0.5 * r * r * th
        chord = 2 * r * math.sin(th / 2.0)
        seg = 0.5 * r * r * (th - math.sin(th))
        ans = f"Area = {fmt_real(area)}, Arc = {fmt_real(arc)}"
        prev = f"Radius r={fmt_real(r)}, Angle θ={fmt_real(th)} rad\nArc Length: {fmt_real(arc)}\nSector Area: {fmt_real(area)}\nChord Length: {fmt_real(chord)}\nSegment Area: {fmt_real(seg)}"
        return {"answer": ans, "subtitle": f"Chord={fmt_real(chord)} · Segment Area={fmt_real(seg)}", "badge": "Geometry", "preview": prev}

    if re.match(r"^polygon\b", low):
        nums = [float(x) for x in re.findall(r"(?<![a-zA-Z_.])\d+(?:\.\d+)?", low)]
        n = int(kv.get("n", kv.get("sides", nums[0] if nums else 0)))
        s = kv.get("s", kv.get("side", nums[1] if len(nums) > 1 else 0.0))
        if n >= 3 and s > 0:
            perim = n * s
            apothem = s / (2.0 * math.tan(math.pi / n))
            area = 0.5 * perim * apothem
            int_ang = (n - 2) * 180.0 / n
            ext_ang = 360.0 / n
            diags = n * (n - 3) // 2
            ans = f"Area = {fmt_real(area)}, Interior = {fmt_real(int_ang)}°"
            prev = f"Regular {n}-gon (side={fmt_real(s)})\nArea: {fmt_real(area)}  ·  Perimeter: {fmt_real(perim)}\nInterior Angle: {fmt_real(int_ang)}°  ·  Exterior: {fmt_real(ext_ang)}°\nApothem: {fmt_real(apothem)}  ·  Diagonals: {diags}"
            return {"answer": ans, "subtitle": f"Perimeter={fmt_real(perim)} · Diagonals={diags}", "badge": "Geometry", "preview": prev}

    # 13. 3D Planes & Solids (Sphere, Cylinder, Cone, Frustum, Cube, Cuboid, Torus)
    if re.match(r"^plane\b", low) and len(pts) == 3 and all(len(p) == 3 for p in pts):
        p1, p2, p3 = pts
        v1 = [p2[i] - p1[i] for i in range(3)]
        v2 = [p3[i] - p1[i] for i in range(3)]
        nrm = [v1[1] * v2[2] - v1[2] * v2[1], v1[2] * v2[0] - v1[0] * v2[2], v1[0] * v2[1] - v1[1] * v2[0]]
        d = -(nrm[0] * p1[0] + nrm[1] * p1[1] + nrm[2] * p1[2])
        eq = f"{fmt_real(nrm[0])}x + {fmt_real(nrm[1])}y + {fmt_real(nrm[2])}z + {fmt_real(d)} = 0".replace("+ -", "- ")
        dist0 = abs(d) / math.sqrt(sum(c * c for c in nrm))
        return {"answer": eq, "subtitle": f"Normal=({fmt_real(nrm[0])}, {fmt_real(nrm[1])}, {fmt_real(nrm[2])}) · Dist origin={fmt_real(dist0)}", "badge": "3D Geom", "preview": f"Plane Equation: {eq}\nNormal Vector: ({fmt_real(nrm[0])}, {fmt_real(nrm[1])}, {fmt_real(nrm[2])})\nDistance from Origin: {fmt_real(dist0)}"}

    if re.match(r"^sphere\b", low):
        r = kv.get("r", kv.get("radius", 0.0))
        if r == 0.0:
            m = re.search(r"(\d+(?:\.\d+)?)", q)
            r = float(m.group(1)) if m else 0.0
        if r > 0:
            vol = (4.0 / 3.0) * math.pi * r**3
            sa = 4.0 * math.pi * r**2
            return {"answer": f"V = {fmt_real(vol)}, SA = {fmt_real(sa)}", "subtitle": f"Sphere r={fmt_real(r)}", "badge": "3D Geom", "preview": f"Sphere r = {fmt_real(r)}\nVolume = {fmt_real(vol)}\nSurface Area = {fmt_real(sa)}"}

    if re.match(r"^cylinder\b", low) and ("r" in kv or "radius" in kv) and ("h" in kv or "height" in kv):
        r = kv.get("r", kv.get("radius", 0.0))
        h = kv.get("h", kv.get("height", 0.0))
        vol = math.pi * r * r * h
        csa = 2 * math.pi * r * h
        tsa = csa + 2 * math.pi * r * r
        return {"answer": f"V = {fmt_real(vol)}, TSA = {fmt_real(tsa)}", "subtitle": f"Curved SA = {fmt_real(csa)}", "badge": "3D Geom", "preview": f"Cylinder r={fmt_real(r)}, h={fmt_real(h)}\nVolume = {fmt_real(vol)}\nCurved SA = {fmt_real(csa)}\nTotal SA = {fmt_real(tsa)}"}

    if re.match(r"^cone\b", low) and ("r" in kv or "radius" in kv) and ("h" in kv or "height" in kv):
        r = kv.get("r", kv.get("radius", 0.0))
        h = kv.get("h", kv.get("height", 0.0))
        l = math.hypot(r, h)
        vol = (1.0 / 3.0) * math.pi * r * r * h
        csa = math.pi * r * l
        tsa = csa + math.pi * r * r
        return {"answer": f"V = {fmt_real(vol)}, TSA = {fmt_real(tsa)}", "subtitle": f"Slant l={fmt_real(l)} · Curved SA={fmt_real(csa)}", "badge": "3D Geom", "preview": f"Cone r={fmt_real(r)}, h={fmt_real(h)}\nSlant Height l = {fmt_real(l)}\nVolume = {fmt_real(vol)}\nCurved SA = {fmt_real(csa)}\nTotal SA = {fmt_real(tsa)}"}

    if re.match(r"^frustum\b", low) and "r1" in kv and "r2" in kv and "h" in kv:
        r1, r2, h = kv["r1"], kv["r2"], kv["h"]
        l = math.hypot(abs(r1 - r2), h)
        vol = (math.pi * h / 3.0) * (r1**2 + r1 * r2 + r2**2)
        csa = math.pi * (r1 + r2) * l
        tsa = csa + math.pi * (r1**2 + r2**2)
        return {"answer": f"V = {fmt_real(vol)}, TSA = {fmt_real(tsa)}", "subtitle": f"Slant l={fmt_real(l)} · CSA={fmt_real(csa)}", "badge": "3D Geom", "preview": f"Frustum r1={fmt_real(r1)}, r2={fmt_real(r2)}, h={fmt_real(h)}\nSlant = {fmt_real(l)}\nVolume = {fmt_real(vol)}\nCurved SA = {fmt_real(csa)}\nTotal SA = {fmt_real(tsa)}"}

    if re.match(r"^cube\b", low):
        s = kv.get("s", kv.get("side", 0.0))
        if s == 0.0:
            m = re.search(r"(\d+(?:\.\d+)?)", q)
            s = float(m.group(1)) if m else 0.0
        if s > 0:
            return {"answer": f"V = {fmt_real(s**3)}, SA = {fmt_real(6*s**2)}", "subtitle": f"Space diagonal = {fmt_real(s*math.sqrt(3))}", "badge": "3D Geom", "preview": f"Cube side = {fmt_real(s)}\nVolume = {fmt_real(s**3)}\nTotal SA = {fmt_real(6*s**2)}\nSpace Diagonal = {fmt_real(s*math.sqrt(3))}"}

    if re.match(r"^torus\b", low) and ("r" in kv and ("rmaj" in kv or "R" in q)):
        R = kv.get("rmaj", 0.0)
        mr = re.search(r"\bR\s*=\s*([0-9.]+)", q)
        if mr:
            R = float(mr.group(1))
        r = kv["r"]
        if R > 0 and r > 0:
            vol = 2 * math.pi**2 * R * r**2
            sa = 4 * math.pi**2 * R * r
            return {"answer": f"V = {fmt_real(vol)}, SA = {fmt_real(sa)}", "subtitle": f"Torus R={fmt_real(R)}, r={fmt_real(r)}", "badge": "3D Geom", "preview": f"Torus R={fmt_real(R)}, r={fmt_real(r)}\nVolume = {fmt_real(vol)}\nSurface Area = {fmt_real(sa)}"}

    if re.match(r"^pythagoras\b", low) and "a" in kv and "b" in kv:
        c = math.hypot(kv["a"], kv["b"])
        return {"answer": fmt_real(c), "subtitle": f"Hypotenuse of ({fmt_real(kv['a'])}, {fmt_real(kv['b'])})", "badge": "Geometry", "preview": f"c = sqrt({fmt_real(kv['a'])}^2 + {fmt_real(kv['b'])}^2) = {fmt_real(c)}"}

    return None


# =============================================================================
# Algebra, Equation Solver & Differential Equations
# =============================================================================

def solve_equation(query: str) -> dict[str, Any] | None:
    q = re.sub(r"^(?:solve|roots?\s+of)\s+", "", query.strip(), flags=re.I).strip()

    # Check ODE: mentions y' or y''
    if "y'" in q or "y''" in q:
        return _solve_ode(q)

    # Multiple comma-separated linear equations -> system solver
    if "," in q and "=" in q:
        eqs = [s.strip() for s in q.split(",") if "=" in s]
        if len(eqs) >= 2:
            return _solve_linear_system(eqs)

    if "=" not in q:
        q = q + " = 0"
    lhs_s, rhs_s = q.split("=", 1)
    diff_e = simplify(Add((parse_expr(lhs_s), Mul((NEG_ONE, parse_expr(rhs_s))))))
    vars_in = sorted(diff_e.vars())
    if not vars_in:
        return None
    var = "x" if "x" in vars_in else vars_in[0]
    poly = as_poly(diff_e, var)
    if poly is not None and poly:
        deg = max(poly.keys())
        if deg == 1:
            a = poly[1]
            b = poly.get(0, Fraction(0))
            root = -b / a
            ans = f"{var} = {fmt_real(root)}"
            return {"answer": ans, "subtitle": f"Linear solution ({to_str(diff_e)} = 0)", "badge": "Algebra", "preview": f"Equation: {lhs_s.strip()} = {rhs_s.strip()}\nSolution: {ans} (≈ {fmt_real(float(root))})"}
        if deg == 2:
            a, b, c = poly[2], poly.get(1, Fraction(0)), poly.get(0, Fraction(0))
            roots = _solve_quadratic_vals(a, b, c)
            r_strs = [fmt_real(r) for r in roots]
            ans = f"{var} = {', '.join(r_strs)}"
            disc = b * b - 4 * a * c
            return {"answer": ans, "subtitle": f"Quadratic roots (Δ = {fmt_real(disc)})", "badge": "Algebra", "preview": f"Equation: {to_str(diff_e)} = 0\nDiscriminant Δ = {fmt_real(disc)}\nRoots: {ans}"}
        if deg == 3:
            a, b, c, d = poly[3], poly.get(2, Fraction(0)), poly.get(1, Fraction(0)), poly.get(0, Fraction(0))
            roots = _solve_cubic_vals(a, b, c, d)
            r_strs = [fmt_real(r) for r in roots]
            ans = f"{var} = {', '.join(r_strs)}"
            return {"answer": ans, "subtitle": "Cubic roots", "badge": "Algebra", "preview": f"Equation: {to_str(diff_e)} = 0\nRoots: {ans}"}

    # Transcendental equation: multi-start Newton-Raphson
    df = diff(diff_e, var, 1)
    found: list[float] = []
    for seed in (-10.0, -3.0, -1.0, 0.1, 0.7, 1.5, 3.0, 6.0, 10.0):
        x = seed
        for _ in range(40):
            try:
                fx = float(diff_e.evalf({var: x}))
                dfx = float(df.evalf({var: x}))
                if abs(fx) < 1e-11:
                    if not any(abs(x - r) < 1e-6 for r in found):
                        found.append(x)
                    break
                if abs(dfx) < 1e-13:
                    break
                x_next = x - fx / dfx
                if abs(x_next - x) < 1e-12:
                    if abs(float(diff_e.evalf({var: x_next}))) < 1e-8 and not any(abs(x_next - r) < 1e-6 for r in found):
                        found.append(x_next)
                    break
                x = x_next
            except Exception:
                break
    if found:
        found.sort()
        r_strs = [fmt_real(r) for r in found[:6]]
        ans = f"{var} ≈ {', '.join(r_strs)}"
        return {"answer": ans, "subtitle": f"Numerical root(s) for {lhs_s.strip()} = {rhs_s.strip()}", "badge": "Solver", "preview": f"Found roots: {ans}"}
    return None


def _solve_linear_system(eqs: list[str]) -> dict[str, Any]:
    exprs = []
    vset: set[str] = set()
    for eq in eqs:
        lhs, rhs = eq.split("=", 1)
        e = simplify(Add((parse_expr(lhs), Mul((NEG_ONE, parse_expr(rhs))))))
        vset |= e.vars()
        exprs.append(e)
    vars_list = sorted(vset)
    A: list[list[Any]] = []
    b: list[Any] = []
    for e in exprs:
        c0 = e.evalf({v: 0.0 for v in vars_list})
        c0_f = _rationalize(float(c0)) or float(c0)
        row = []
        for v in vars_list:
            env = {k: 0.0 for k in vars_list}
            env[v] = 1.0
            cv = float(e.evalf(env)) - float(c0)
            row.append(_rationalize(cv) or cv)
        A.append(row)
        b.append(-c0_f)
    res = mat_solve(A, b)
    if res["status"] == "inconsistent":
        return {"answer": "No solution (Inconsistent system)", "subtitle": f"{len(eqs)} equations", "badge": "LinAlg", "preview": "System is inconsistent."}
    if res["status"] == "unique":
        sol = res["solution"]
        pairs = [f"{v} = {fmt_real(val)}" for v, val in zip(vars_list, sol)]
        ans = ", ".join(pairs)
        return {"answer": ans, "subtitle": "Unique solution to linear system", "badge": "LinAlg", "preview": "Solution:\n" + "\n".join(pairs)}
    part = ", ".join(f"{v}={fmt_real(val)}" for v, val in zip(vars_list, res["particular"]))
    null_s = ", ".join(fmt_vec(nv) for nv in res["nullspace"])
    ans = f"Infinitely many solutions ({part})"
    return {"answer": ans, "subtitle": f"Nullspace basis: {null_s}", "badge": "LinAlg", "preview": f"Particular: ({part})\nNullspace basis: {null_s}"}


def _solve_ode(q: str) -> dict[str, Any] | None:
    lhs, rhs = q.split("=", 1) if "=" in q else (q, "0")
    if rhs.strip() != "0":
        return None
    norm = lhs.replace("y''", "__y2__").replace("y'", "__y1__")
    e = parse_expr(norm)
    a = float(e.evalf({"__y2__": 1.0, "__y1__": 0.0, "y": 0.0}))
    b = float(e.evalf({"__y2__": 0.0, "__y1__": 1.0, "y": 0.0}))
    c = float(e.evalf({"__y2__": 0.0, "__y1__": 0.0, "y": 1.0}))
    if abs(a) < 1e-12 and abs(b) > 1e-12:
        r = -c / b
        rf = _rationalize(r) or r
        ans = f"y(x) = C*e^({fmt_real(rf)}*x)"
        return {"answer": ans, "subtitle": "1st-order homogeneous ODE", "badge": "ODE", "preview": f"ODE: {q}\nGeneral Solution: {ans}"}
    if abs(a) > 1e-12:
        roots = _solve_quadratic_vals(a, b, c)
        r1, r2 = roots[0], roots[1]
        if isinstance(r1, complex):
            alpha = _rationalize(r1.real) or _snap_float(r1.real)
            beta = _rationalize(abs(r1.imag)) or _snap_float(abs(r1.imag))
            trig = f"(C1*cos({fmt_real(beta)}*x) + C2*sin({fmt_real(beta)}*x))"
            ans = f"y(x) = {trig}" if _is_zero_val(alpha) else f"y(x) = e^({fmt_real(alpha)}*x)*{trig}"
        elif abs(float(r1) - float(r2)) < 1e-10:
            ans = f"y(x) = (C1 + C2*x)*e^({fmt_real(r1)}*x)"
        else:
            ans = f"y(x) = C1*e^({fmt_real(r1)}*x) + C2*e^({fmt_real(r2)}*x)"
        return {"answer": ans, "subtitle": f"2nd-order linear ODE (char roots: {fmt_real(r1)}, {fmt_real(r2)})", "badge": "ODE", "preview": f"ODE: {q}\nCharacteristic roots: r = {fmt_real(r1)}, {fmt_real(r2)}\nGeneral Solution: {ans}"}
    return None


# =============================================================================
# High-Level Unified Router for Search Engines
# =============================================================================

def _split_func_call(q: str, names: tuple[str, ...]) -> tuple[str, list[str]] | None:
    s = q.strip()
    m = re.match(r"^([a-zA-Z_][a-zA-Z0-9_]*)\s*\(", s)
    if not m or m.group(1).lower() not in names:
        return None
    # Verify opening '(' matches the final ')' at the end of s (not '(2x+1)/(...)')
    depth = 0
    for idx in range(m.end() - 1, len(s)):
        if s[idx] == "(":
            depth += 1
        elif s[idx] == ")":
            depth -= 1
            if depth == 0:
                if idx == len(s) - 1:
                    inner = s[m.end():idx]
                    return m.group(1).lower(), [a.strip() for a in _split_top_level(inner, ",")]
                return None
    return None


def _handle_matrix_or_vector_cmd(q: str) -> dict[str, Any] | None:
    low = q.lower().strip()

    # Matrix/vector function call or natural prefix: det(...), inv(...), rref(...), eigenvalues(...), dot(...), cross(...)
    fn_names = (
        "det", "determinant", "inv", "inverse", "rref", "rank", "trace", "tr",
        "transpose", "trans", "adj", "adjugate", "nullspace", "kernel", "lu", "qr",
        "charpoly", "eigenvalues", "eig", "eigvals", "eigenvectors", "eigvecs",
        "dot", "cross", "norm", "mag", "unit", "proj", "angle", "solve_linear",
    )
    fn = None
    arg_raw = ""
    call = _split_func_call(q, fn_names)
    if call:
        fn, args = call
        arg_raw = ",".join(args)
    else:
        m = re.match(r"^(det|determinant|inv|inverse|rref|rank|trace|transpose|adj|adjugate|nullspace|kernel|lu|qr|charpoly|eigenvalues|eigenvectors|eigvals|eig|dot|cross|norm|unit|proj|angle)\s+(?:of\s+)?(.+)$", q, re.I)
        if m:
            fn = m.group(1).lower()
            arg_raw = m.group(2).strip()

    if fn:
        if fn in ("dot", "cross", "proj", "angle"):
            parts = _split_top_level(arg_raw, ",")
            if len(parts) == 2:
                v1 = _parse_bracket_list(parts[0])
                v2 = _parse_bracket_list(parts[1])
                if fn == "dot":
                    val = vec_dot(v1, v2)
                    ans = fmt_real(val)
                    return {"answer": ans, "subtitle": f"Dot product {fmt_vec(v1)} · {fmt_vec(v2)}", "badge": "LinAlg", "preview": f"{fmt_vec(v1)} · {fmt_vec(v2)} = {ans}"}
                if fn == "cross":
                    res = vec_cross(v1, v2)
                    ans = fmt_vec(res)
                    return {"answer": ans, "subtitle": f"Cross product {fmt_vec(v1)} × {fmt_vec(v2)}", "badge": "LinAlg", "preview": f"{fmt_vec(v1)} × {fmt_vec(v2)} = {ans}"}
                if fn == "proj":
                    d = vec_dot(v1, v2)
                    n2 = vec_dot(v2, v2)
                    s = d / n2
                    res = [s * x for x in v2]
                    ans = fmt_vec(res)
                    return {"answer": ans, "subtitle": f"Projection of {fmt_vec(v1)} onto {fmt_vec(v2)}", "badge": "LinAlg", "preview": f"proj_b(a) = {ans}"}
                if fn == "angle":
                    cos_t = max(-1.0, min(1.0, float(vec_dot(v1, v2)) / (vec_norm(v1) * vec_norm(v2))))
                    rad = math.acos(cos_t)
                    deg = math.degrees(rad)
                    ans = f"{fmt_real(deg)}° ({fmt_real(rad)} rad)"
                    return {"answer": ans, "subtitle": "Angle between vectors", "badge": "LinAlg", "preview": f"cos θ = {fmt_real(cos_t)}\nAngle = {ans}"}

        if fn == "solve_linear":
            parts = _split_top_level(arg_raw, ",")
            if len(parts) == 2:
                A = _parse_bracket_list(parts[0])
                b = _parse_bracket_list(parts[1])
                res = mat_solve(A, b)
                if res["status"] == "unique":
                    ans = fmt_vec(res["solution"])
                    return {"answer": ans, "subtitle": "Unique solution x to Ax = b", "badge": "LinAlg", "preview": f"x = {ans}\n\nRREF:\n{fmt_mat_lines(res['rref'])}"}
                if res["status"] == "inconsistent":
                    return {"answer": "No solution", "subtitle": "System Ax = b is inconsistent", "badge": "LinAlg", "preview": f"RREF:\n{fmt_mat_lines(res['rref'])}"}
                return {"answer": f"Particular {fmt_vec(res['particular'])}", "subtitle": f"Nullspace basis: {len(res['nullspace'])} vectors", "badge": "LinAlg", "preview": f"Particular: {fmt_vec(res['particular'])}\nNullspace: {', '.join(fmt_vec(v) for v in res['nullspace'])}"}

        obj = _parse_bracket_list(arg_raw)
        if fn in ("norm", "mag") and _is_vector(obj):
            nrm = vec_norm(obj)
            ans = fmt_real(nrm)
            return {"answer": ans, "subtitle": f"Euclidean norm ||{fmt_vec(obj)}||", "badge": "LinAlg", "preview": f"||{fmt_vec(obj)}|| = {ans}"}
        if fn == "unit" and _is_vector(obj):
            nrm = vec_norm(obj)
            if nrm < 1e-12:
                raise ValueError("Zero vector has no unit vector")
            u = [x / nrm for x in obj]
            ans = fmt_vec(u)
            return {"answer": ans, "subtitle": "Unit vector", "badge": "LinAlg", "preview": f"Unit vector = {ans}"}

        if _is_matrix(obj):
            if fn in ("det", "determinant"):
                val = mat_det(obj)
                ans = fmt_real(val)
                return {"answer": ans, "subtitle": f"Determinant ({len(obj)}×{len(obj[0])})", "badge": "LinAlg", "preview": f"Matrix:\n{fmt_mat_lines(obj)}\n\ndet = {ans}"}
            if fn in ("inv", "inverse"):
                res = mat_inv(obj)
                return {"answer": fmt_mat(res), "subtitle": "Matrix Inverse A⁻¹", "badge": "LinAlg", "preview": f"A⁻¹:\n{fmt_mat_lines(res)}"}
            if fn == "rref":
                res, rank, _ = mat_rref(obj)
                return {"answer": fmt_mat(res), "subtitle": f"RREF (rank = {rank})", "badge": "LinAlg", "preview": f"RREF (rank={rank}):\n{fmt_mat_lines(res)}"}
            if fn == "rank":
                _, rank, _ = mat_rref(obj)
                return {"answer": str(rank), "subtitle": f"Matrix Rank ({len(obj)}×{len(obj[0])})", "badge": "LinAlg", "preview": f"rank = {rank}"}
            if fn in ("trace", "tr"):
                n = min(len(obj), len(obj[0]))
                tr = Fraction(0)
                for i in range(n):
                    tr = _combine_scalar(tr, obj[i][i], "+")
                return {"answer": fmt_real(tr), "subtitle": "Matrix Trace", "badge": "LinAlg", "preview": f"trace = {fmt_real(tr)}"}
            if fn in ("transpose", "trans"):
                res = mat_transpose(obj)
                return {"answer": fmt_mat(res), "subtitle": "Matrix Transpose Aᵀ", "badge": "LinAlg", "preview": f"Aᵀ:\n{fmt_mat_lines(res)}"}
            if fn in ("adj", "adjugate"):
                d = mat_det(obj)
                inv = mat_inv(obj)
                adj = [[x * d for x in row] for row in inv]
                return {"answer": fmt_mat(adj), "subtitle": "Adjugate Matrix", "badge": "LinAlg", "preview": f"adj(A):\n{fmt_mat_lines(adj)}"}
            if fn in ("nullspace", "kernel"):
                basis = mat_nullspace(obj)
                ans = ", ".join(fmt_vec(v) for v in basis) if basis else "{0} (trivial)"
                return {"answer": ans, "subtitle": f"Nullity = {len(basis)}", "badge": "LinAlg", "preview": f"Nullspace basis:\n{ans}"}
            if fn == "lu":
                L, U = mat_lu(obj)
                return {"answer": f"L={fmt_mat(L)}, U={fmt_mat(U)}", "subtitle": "LU Decomposition", "badge": "LinAlg", "preview": f"L:\n{fmt_mat_lines(L)}\n\nU:\n{fmt_mat_lines(U)}"}
            if fn == "qr":
                Q, R = mat_qr(obj)
                return {"answer": f"Q={fmt_mat(Q)}, R={fmt_mat(R)}", "subtitle": "QR Decomposition", "badge": "LinAlg", "preview": f"Q:\n{fmt_mat_lines(Q)}\n\nR:\n{fmt_mat_lines(R)}"}
            if fn == "charpoly":
                cp = mat_charpoly(obj)
                deg = len(cp) - 1
                p_expr = poly_to_expr({deg - i: (_as_fraction(c) or _rationalize(float(c)) or Fraction(0)) for i, c in enumerate(cp)}, "λ")
                return {"answer": to_str(p_expr), "subtitle": "Characteristic polynomial det(λI - A)", "badge": "LinAlg", "preview": f"p(λ) = {to_str(p_expr)}"}
            if fn in ("eigenvalues", "eig", "eigvals", "eigenvectors", "eigvecs"):
                eig = mat_eigen(obj)
                evals = ", ".join(fmt_real(x) for x in eig["eigenvalues"])
                pair_lines = []
                for ev, basis in eig["pairs"]:
                    b_str = ", ".join(fmt_vec(v) for v in basis) if basis else "numeric"
                    pair_lines.append(f"λ={fmt_real(ev)}: {b_str}")
                ans = "; ".join(pair_lines) if fn in ("eigenvectors", "eigvecs") else evals
                return {"answer": ans, "subtitle": f"Eigenvalues ({len(obj)}×{len(obj)})", "badge": "LinAlg", "preview": "\n".join(pair_lines)}

    # Matrix/vector inline expression: A * B, A + B, A^k, A^T
    if "[[" in q:
        m_pow = re.match(r"^\s*(\[\[.*\]\])\s*\^\s*([Tt]|-?\d+)\s*$", q)
        if m_pow:
            A = _parse_bracket_list(m_pow.group(1))
            if m_pow.group(2).lower() == "t":
                res = mat_transpose(A)
                return {"answer": fmt_mat(res), "subtitle": "Transpose Aᵀ", "badge": "LinAlg", "preview": f"Aᵀ:\n{fmt_mat_lines(res)}"}
            res = mat_pow(A, int(m_pow.group(2)))
            return {"answer": fmt_mat(res), "subtitle": f"Matrix Power A^{m_pow.group(2)}", "badge": "LinAlg", "preview": fmt_mat_lines(res)}
        # Two matrices binary op
        mats = list(re.finditer(r"\[\[.*?\]\]", q))
        if len(mats) == 2:
            between = q[mats[0].end():mats[1].start()].strip()
            A = _parse_bracket_list(mats[0].group(0))
            B = _parse_bracket_list(mats[1].group(0))
            if between in ("*", "×", ""):
                res = mat_mul(A, B)
                return {"answer": fmt_mat(res), "subtitle": "Matrix Product A × B", "badge": "LinAlg", "preview": fmt_mat_lines(res)}
            if between == "+":
                res = mat_add(A, B, 1)
                return {"answer": fmt_mat(res), "subtitle": "Matrix Sum A + B", "badge": "LinAlg", "preview": fmt_mat_lines(res)}
            if between == "-":
                res = mat_add(A, B, -1)
                return {"answer": fmt_mat(res), "subtitle": "Matrix Difference A - B", "badge": "LinAlg", "preview": fmt_mat_lines(res)}
    return None


def _handle_calculus_cmd(q: str) -> dict[str, Any] | None:
    low = q.lower().strip()

    # 1. Definite / Indefinite Integral
    # Examples:
    # - integral of x^2
    # - integrate sin(x)*e^x
    # - definite integral of x^2 from 0 to 3
    # - integrate x^2 from 0 to 2
    # - int(x^2, x) / int(x^2, x, 0, 3) / ∫ x^2 dx
    m_int_fn = _split_func_call(q, ("int", "integrate", "integral"))
    if m_int_fn:
        _, args = m_int_fn
        expr = parse_expr(args[0])
        var = args[1] if len(args) >= 2 and re.match(r"^[a-zA-Z]$", args[1]) else (sorted(expr.vars())[0] if expr.vars() else "x")
        if len(args) == 4:
            a_e, b_e = parse_expr(args[2]), parse_expr(args[3])
            dres = definite_integrate(expr, var, a_e, b_e)
            ans = dres["exact_str"] or fmt_real(dres["numeric"])
            prev = [f"Definite Integral: ∫_({args[2]})^({args[3]}) ({to_str(expr)}) d{var}"]
            if dres["antiderivative"] is not None:
                prev.append(f"Antiderivative: {to_str(dres['antiderivative'])}")
            if dres["exact_str"] and dres["numeric"] is not None:
                prev.append(f"Exact: {dres['exact_str']}  (≈ {fmt_real(dres['numeric'])})")
            elif dres["numeric"] is not None:
                prev.append(f"Numeric (Gauss-Kronrod): {fmt_real(dres['numeric'])}")
            return {"answer": ans, "subtitle": f"∫_({args[2]})^({args[3]}) ({to_str(expr)}) d{var}", "badge": "Integral", "preview": "\n".join(prev)}
        anti = integrate(expr, var)
        if anti is not None:
            ans = f"{to_str(anti)} + C"
            return {"answer": ans, "subtitle": f"∫ ({to_str(expr)}) d{var}", "badge": "Integral", "preview": f"Integrand: {to_str(expr)}\nAntiderivative: {ans}"}
        raise ValueError(f"Could not find closed-form antiderivative for {to_str(expr)}")

    m_int_nl = re.match(
        r"^(?:definite\s+integral|indefinite\s+integral|integral|integrate|antiderivative|∫)\s*(?:of\s+)?(.+?)(?:\s+d([a-zA-Z]))?(?:\s+from\s+(.+?)\s+to\s+(.+))?$",
        q.strip(), re.I
    )
    if m_int_nl:
        body = m_int_nl.group(1).strip()
        var = m_int_nl.group(2)
        a_s, b_s = m_int_nl.group(3), m_int_nl.group(4)
        # Handle trailing "dx" inside body when bounds exist
        if not var:
            m_dx = re.search(r"\s+d([a-zA-Z])$", body)
            if m_dx:
                var = m_dx.group(1)
                body = body[:m_dx.start()].strip()
        expr = parse_expr(body)
        if not var:
            vs = sorted(expr.vars())
            var = "x" if "x" in vs else (vs[0] if vs else "x")
        if a_s and b_s:
            dres = definite_integrate(expr, var, parse_expr(a_s), parse_expr(b_s))
            ans = dres["exact_str"] or fmt_real(dres["numeric"])
            prev = [f"∫_({a_s})^({b_s}) ({to_str(expr)}) d{var}"]
            if dres["antiderivative"] is not None:
                prev.append(f"Antiderivative: {to_str(dres['antiderivative'])}")
            if dres["exact_str"] and dres["numeric"] is not None and dres["exact_str"] != fmt_real(dres["numeric"]):
                prev.append(f"Exact: {dres['exact_str']}  (≈ {fmt_real(dres['numeric'])})")
            else:
                prev.append(f"Value: {ans}")
            return {"answer": ans, "subtitle": f"Definite Integral from {a_s} to {b_s}", "badge": "Integral", "preview": "\n".join(prev)}
        anti = integrate(expr, var)
        if anti is not None:
            ans = f"{to_str(anti)} + C"
            return {"answer": ans, "subtitle": f"∫ ({to_str(expr)}) d{var}", "badge": "Integral", "preview": f"Integrand: {to_str(expr)}\nAntiderivative: {ans}"}
        raise ValueError(f"No elementary antiderivative for {to_str(expr)} — provide bounds 'from a to b' for numerical evaluation")

    # 2. Vector Calculus: gradient, divergence, curl
    m_grad = _split_func_call(q, ("grad", "gradient"))
    if m_grad:
        expr = parse_expr(m_grad[1][0])
        vars_v = [v.strip() for v in m_grad[1][1:]] if len(m_grad[1]) > 1 else sorted(expr.vars() or {"x", "y", "z"})
        comps = [to_str(diff(expr, v, 1)) for v in vars_v]
        ans = "⟨" + ", ".join(comps) + "⟩"
        return {"answer": ans, "subtitle": f"∇f wrt ({', '.join(vars_v)})", "badge": "Vector Calc", "preview": "\n".join(f"∂f/∂{v} = {c}" for v, c in zip(vars_v, comps))}

    m_div = _split_func_call(q, ("div", "divergence"))
    if m_div and len(m_div[1]) in (2, 3):
        vars_v = ["x", "y", "z"][:len(m_div[1])]
        terms = [diff(parse_expr(s), v, 1) for s, v in zip(m_div[1], vars_v)]
        res = simplify(Add(tuple(terms)))
        ans = to_str(res)
        return {"answer": ans, "subtitle": f"∇·F across ({', '.join(vars_v)})", "badge": "Vector Calc", "preview": f"div F = {ans}"}

    m_curl = _split_func_call(q, ("curl",))
    if m_curl and len(m_curl[1]) == 3:
        P, Q, R = [parse_expr(s) for s in m_curl[1]]
        cx = simplify(diff(R, "y") - diff(Q, "z"))
        cy = simplify(diff(P, "z") - diff(R, "x"))
        cz = simplify(diff(Q, "x") - diff(P, "y"))
        ans = f"⟨{to_str(cx)}, {to_str(cy)}, {to_str(cz)}⟩"
        return {"answer": ans, "subtitle": "∇ × F (3D curl)", "badge": "Vector Calc", "preview": f"curl F = {ans}"}

    # 3. Derivatives (1st / n-th / partial)
    m_diff_fn = _split_func_call(q, ("diff", "derive", "derivative", "d"))
    if m_diff_fn:
        args = m_diff_fn[1]
        expr = parse_expr(args[0])
        var = args[1] if len(args) >= 2 and re.match(r"^[a-zA-Z]$", args[1]) else ("x" if "x" in expr.vars() else (sorted(expr.vars())[0] if expr.vars() else "x"))
        order = int(args[2]) if len(args) >= 3 and args[2].isdigit() else 1
        d_res = diff(expr, var, order)
        ans = to_str(d_res)
        return {"answer": ans, "subtitle": f"d^{order}/d{var}^{order} ({to_str(expr)})" if order > 1 else f"d/d{var} ({to_str(expr)})", "badge": "Derivative", "preview": f"Expression: {to_str(expr)}\nDerivative ({order}): {ans}"}

    m_ddx = re.match(r"^(?:(partial)\s+)?(?:d(?:\^(\d+))?/d([a-zA-Z])(?:\^\2)?|(\d+)(?:st|nd|rd|th)?\s+derivative|derivative|differentiate)\s*(?:of\s+)?(.+?)(?:\s+(?:with respect to|wrt|w\.r\.t\.?)\s+([a-zA-Z]))?$", q, re.I)
    if m_ddx:
        order = int(m_ddx.group(2) or m_ddx.group(4) or 1)
        expr_s = m_ddx.group(5).strip()
        expr = parse_expr(expr_s)
        var = m_ddx.group(3) or m_ddx.group(6)
        if not var:
            vs = sorted(expr.vars())
            var = "x" if "x" in vs else (vs[0] if vs else "x")
        d_res = diff(expr, var, order)
        ans = to_str(d_res)
        lbl = f"∂/∂{var}" if m_ddx.group(1) else (f"d^{order}/d{var}^{order}" if order > 1 else f"d/d{var}")
        return {"answer": ans, "subtitle": f"{lbl} ({to_str(expr)})", "badge": "Derivative", "preview": f"Expression: {to_str(expr)}\n{lbl}: {ans}"}

    # 4. Limits
    m_lim_fn = _split_func_call(q, ("lim", "limit"))
    if m_lim_fn and len(m_lim_fn[1]) >= 3:
        args = m_lim_fn[1]
        expr = parse_expr(args[0])
        var = args[1]
        t_raw = args[2]
        side = args[3] if len(args) >= 4 else ""
        res, note = limit_expr(expr, var, parse_expr(t_raw), side)
        ans = to_str(res)
        return {"answer": ans, "subtitle": f"lim {var}→{t_raw} ({note})", "badge": "Limit", "preview": f"lim_({var}→{t_raw}) {to_str(expr)} = {ans}\nMethod: {note}"}

    m_lim_nl = re.match(r"^(?:limit|lim)\s+(?:(?:of\s+)?(.+?)\s+as\s+([a-zA-Z])\s*(?:->|→|to)\s*([^\s]+)|([a-zA-Z])\s*(?:->|→|to)\s*([^\s]+)\s+(?:of\s+)?(.+))$", q, re.I)
    if m_lim_nl:
        if m_lim_nl.group(1):
            expr_s, var, tgt = m_lim_nl.group(1), m_lim_nl.group(2), m_lim_nl.group(3)
        else:
            var, tgt, expr_s = m_lim_nl.group(4), m_lim_nl.group(5), m_lim_nl.group(6)
        side = "+" if tgt.endswith("+") else ("-" if tgt.endswith("-") else "")
        tgt_clean = tgt.rstrip("+-")
        expr = parse_expr(expr_s)
        res, note = limit_expr(expr, var, parse_expr(tgt_clean), side)
        ans = to_str(res)
        return {"answer": ans, "subtitle": f"lim {var}→{tgt} ({note})", "badge": "Limit", "preview": f"lim_({var}→{tgt}) {to_str(expr)} = {ans}\nMethod: {note}"}

    # 5. Taylor / Maclaurin Series
    m_tay_fn = _split_func_call(q, ("taylor", "maclaurin", "series"))
    if m_tay_fn:
        args = m_tay_fn[1]
        expr = parse_expr(args[0])
        var = args[1] if len(args) >= 2 and re.match(r"^[a-zA-Z]$", args[1]) else ("x" if "x" in expr.vars() else "x")
        x0 = parse_expr(args[2]) if len(args) >= 3 else ZERO
        order = int(args[3]) if len(args) >= 4 else 5
        res = taylor_series(expr, var, x0, order)
        ans = to_str(res)
        return {"answer": ans, "subtitle": f"Taylor series order {order} at {var}={to_str(x0)}", "badge": "Series", "preview": f"{ans} + O({var}^{order+1})"}

    m_tay_nl = re.match(r"^(?:taylor|maclaurin|series)\s+(?:of\s+)?(.+?)(?:\s+(?:around|at)\s+([a-zA-Z]\s*=\s*)?([^\s]+))?(?:\s+order\s+(\d+))?$", q, re.I)
    if m_tay_nl:
        expr = parse_expr(m_tay_nl.group(1))
        var = "x" if "x" in expr.vars() else (sorted(expr.vars())[0] if expr.vars() else "x")
        x0 = parse_expr(m_tay_nl.group(3)) if m_tay_nl.group(3) else ZERO
        order = int(m_tay_nl.group(4)) if m_tay_nl.group(4) else 5
        res = taylor_series(expr, var, x0, order)
        ans = to_str(res)
        return {"answer": ans, "subtitle": f"Series around {var}={to_str(x0)} (order {order})", "badge": "Series", "preview": f"{ans} + O(({var})^{order+1})"}

    # 6. Summation / Product: sum k^2 for k=1 to 10
    m_sum = re.match(r"^(sum|summation|prod|product)\s+(.+?)\s+(?:for|where|from)\s+([a-zA-Z])\s*=\s*(-?\d+)\s+(?:to|\.\.)\s*(-?\d+)$", q, re.I)
    if m_sum:
        kind = m_sum.group(1).lower()
        expr = parse_expr(m_sum.group(2))
        var = m_sum.group(3)
        lo, hi = int(m_sum.group(4)), int(m_sum.group(5))
        if hi - lo > 10000:
            raise ValueError("Range too large (max 10,000 terms)")
        is_prod = kind.startswith("prod")
        acc: Any = 1.0 if is_prod else 0.0
        for k in range(lo, hi + 1):
            v = expr.evalf({var: float(k)})
            acc = acc * v if is_prod else acc + v
        ans = fmt_real(acc)
        return {"answer": ans, "subtitle": f"{'Π' if is_prod else 'Σ'} {to_str(expr)} ({var}={lo}..{hi})", "badge": "Series", "preview": f"{'Product' if is_prod else 'Sum'} = {ans}"}

    return None


def _handle_algebra_misc(q: str) -> dict[str, Any] | None:
    low = q.lower().strip()
    if re.match(r"^(?:solve|roots?\s+of)\s+", low):
        return solve_equation(q)
    # Also solve direct equations like "x^2 - 5x + 6 = 0" without needing "solve "
    if "=" in q and not re.search(r"^(?:circle|parabola|ellipse|hyperbola|triangle|sphere|cone|cylinder|frustum|sector|polygon|line)\b", low):
        return solve_equation(q)
    if re.match(r"^(?:expand)\b", low):
        arg = re.sub(r"^expand\s*(?:of\s+)?", "", q, flags=re.I)
        if arg.startswith("(") and arg.endswith(")") and arg.count("(") == arg.count(")"):
            pass
        res = expand(parse_expr(arg))
        ans = to_str(res)
        return {"answer": ans, "subtitle": "Expanded form", "badge": "Algebra", "preview": f"Expanded: {ans}"}
    if re.match(r"^(?:simplify)\b", low):
        arg = re.sub(r"^simplify\s*(?:of\s+)?", "", q, flags=re.I)
        e = parse_expr(arg)
        # Cancel rational common polynomial factor if univariate
        vs = sorted(e.vars())
        if len(vs) == 1:
            rat = _extract_rational_frac(e, vs[0])
            if rat:
                P, Q = rat
                quo, rem = poly_divmod(P, Q)
                if not rem:
                    ans = to_str(poly_to_expr(quo, vs[0]))
                    return {"answer": ans, "subtitle": "Simplified polynomial", "badge": "Algebra", "preview": f"Simplified: {ans}"}
        ans = to_str(simplify(e))
        return {"answer": ans, "subtitle": "Simplified expression", "badge": "Algebra", "preview": f"Simplified: {ans}"}
    if re.match(r"^(?:factor|factorize)\b", low):
        arg = re.sub(r"^(?:factor|factorize)\s*(?:of\s+)?", "", q, flags=re.I).strip()
        if re.match(r"^\d+$", arg):
            n = int(arg)
            if 2 <= n <= 10**12:
                facs: dict[int, int] = {}
                tmp, d = n, 2
                while d * d <= tmp:
                    while tmp % d == 0:
                        facs[d] = facs.get(d, 0) + 1
                        tmp //= d
                    d += 1 if d == 2 else 2
                if tmp > 1:
                    facs[tmp] = facs.get(tmp, 0) + 1
                ans = " × ".join(f"{p}^{e}" if e > 1 else str(p) for p, e in sorted(facs.items()))
                return {"answer": ans, "subtitle": f"Prime factorization of {n}", "badge": "Number", "preview": f"{n} = {ans}"}
        e = parse_expr(arg)
        vs = sorted(e.vars())
        if len(vs) == 1:
            var = vs[0]
            poly = as_poly(e, var)
            if poly and max(poly.keys()) in (2, 3):
                deg = max(poly.keys())
                if deg == 2:
                    a, b, c = poly[2], poly.get(1, Fraction(0)), poly.get(0, Fraction(0))
                    rts = _solve_quadratic_vals(a, b, c)
                    if all(not isinstance(r, complex) for r in rts):
                        f1 = simplify(Add((Sym(var), Num(-rts[0] if isinstance(rts[0], Fraction) else -_rationalize(float(rts[0]))))))
                        f2 = simplify(Add((Sym(var), Num(-rts[1] if isinstance(rts[1], Fraction) else -_rationalize(float(rts[1]))))))
                        lead = "" if a == 1 else f"{fmt_real(a)}*"
                        ans = f"{lead}({to_str(f1)})*({to_str(f2)})"
                        return {"answer": ans, "subtitle": "Factored form", "badge": "Algebra", "preview": f"Factored: {ans}"}
                elif deg == 3:
                    a, b, c, d = poly[3], poly.get(2, Fraction(0)), poly.get(1, Fraction(0)), poly.get(0, Fraction(0))
                    rts = _solve_cubic_vals(a, b, c, d)
                    if all(not isinstance(r, complex) and _rationalize(float(r)) is not None for r in rts):
                        lead = "" if a == 1 else f"{fmt_real(a)}*"
                        facs_s = "*".join(f"({to_str(simplify(Add((Sym(var), Num(-(_rationalize(float(r)) or Fraction(0)))))))})" for r in rts)
                        ans = lead + facs_s
                        return {"answer": ans, "subtitle": "Factored cubic", "badge": "Algebra", "preview": f"Factored: {ans}"}
    return None


def _eval_arithmetic_or_complex(q: str) -> dict[str, Any] | None:
    s_nl = re.sub(r"^(?:what\s+is|calculate|calc|eval)\s+", "", q.strip(), flags=re.I)
    s_nl = re.sub(r"\btimes\b", "*", s_nl, flags=re.I)
    s_nl = re.sub(r"\bdivided\s+by\b", "/", s_nl, flags=re.I)
    s_nl = re.sub(r"\bplus\b", "+", s_nl, flags=re.I)
    s_nl = re.sub(r"\bminus\b", "-", s_nl, flags=re.I)
    s_nl = re.sub(r"\bsquare\s+root\s+of\s+([0-9.]+)", r"sqrt(\1)", s_nl, flags=re.I)
    s_nl = re.sub(r"\bhalf\s+of\s+([0-9.]+)", r"(\1/2)", s_nl, flags=re.I)

    m_pct = re.match(r"^\s*([+-]?\d+(?:\.\d+)?)\s*%\s+of\s+([+-]?\d+(?:\.\d+)?)\s*$", s_nl, re.I)
    if m_pct:
        val = (float(m_pct.group(1)) / 100.0) * float(m_pct.group(2))
        ans = fmt_real(val)
        return {"answer": ans, "subtitle": f"{m_pct.group(1)}% of {m_pct.group(2)}", "badge": "Math", "preview": f"{m_pct.group(1)}% of {m_pct.group(2)} = {ans}"}

    # Require math operators/functions/constants so normal app searches like "firefox" do not trigger!
    low = s_nl.lower()
    has_op = any(ch in s_nl for ch in "+-*/^%!()×÷−")
    has_fn = bool(re.match(r"^(sqrt|cbrt|sin|cos|tan|asin|acos|atan|sinh|cosh|tanh|ln|log|log10|log2|exp|abs|fact|factorial|gamma|erf|ncr|npr|gcd|lcm|deg|rad|re|im|conj|arg)\s*\(", low))
    if not (has_op or has_fn):
        return None

    e = parse_expr(s_nl)
    if e.vars():
        return None
    val = e.evalf({})
    if isinstance(val, complex):
        ans = fmt_complex(val)
        mag = abs(val)
        ang = math.degrees(cmath.phase(val))
        return {"answer": ans, "subtitle": f"Complex (|z|={fmt_real(mag)}, ∠={fmt_real(ang)}°)", "badge": "Complex", "preview": f"Value: {ans}\nMagnitude |z| = {fmt_real(mag)}\nPhase ∠ = {fmt_real(ang)}° ({fmt_real(cmath.phase(val))} rad)"}
    exact_s = to_str(e)
    ans = fmt_real(val)
    extra = f"Exact fraction: {exact_s}\nDecimal: {ans}" if "/" in exact_s and exact_s != ans else f"Result: {ans}"
    return {"answer": ans, "subtitle": f"Exact: {exact_s}" if "/" in exact_s and exact_s != ans else f"{s_nl} = {ans}", "badge": "Math", "preview": f"Expression: {s_nl}\n{extra}"}


def _strip_calc_prefixes(s: str) -> str:
    cur = s.strip()
    while True:
        nxt = re.sub(r"^(?:=|calc\b|calculate\b|eval\b|math\b)\s*", "", cur, flags=re.I).strip()
        if nxt == cur:
            break
        cur = nxt
    # Strip a lone trailing '=' (e.g., "2 + 2 =" or "integral of x^2 =")
    cur = re.sub(r"\s*=\s*$", "", cur).strip()
    return cur


def _eval_single_math(raw_query: str) -> tuple[dict[str, Any] | None, ValueError | None]:
    q = _strip_calc_prefixes(raw_query)
    if not q:
        return None, None
    q_clean = re.sub(r"^(?:what\s+is\s+(?:the\s+)?|find\s+(?:the\s+)?|compute\s+(?:the\s+)?|evaluate\s+(?:the\s+)?)", "", q, flags=re.I).strip()
    if not q_clean:
        return None, None

    first_err: ValueError | None = None
    for candidate in (q_clean, q):
        for handler in (_handle_matrix_or_vector_cmd, _handle_calculus_cmd, solve_geometry, _handle_algebra_misc):
            try:
                res = handler(candidate)
                if res is not None:
                    return res, None
            except ValueError as exc:
                if first_err is None:
                    first_err = exc
            except Exception:
                pass

    try:
        res = _eval_arithmetic_or_complex(q_clean)
        if res is not None:
            return res, None
    except ValueError as exc:
        if first_err is None:
            first_err = exc
    except Exception:
        pass
    return None, first_err


def _eval_batch_queries(q: str) -> dict[str, Any] | None:
    parts = [p.strip() for p in _split_top_level(q, ",") if p.strip()]
    if len(parts) < 2:
        return None
    results: list[tuple[str, dict[str, Any]]] = []
    for part in parts:
        res, err = _eval_single_math(part)
        if res is None or err is not None:
            return None
        results.append((_strip_calc_prefixes(part), res))
    answers = [str(r["answer"]) for _, r in results]
    lines = [f"{p}  →  {r['answer']}" for p, r in results]
    sub_items = [(p, str(r["answer"])) for p, r in results]
    return {
        "answer": "  |  ".join(answers),
        "subtitle": f"{len(results)} expressions evaluated",
        "badge": f"Batch ({len(results)})",
        "preview": "\n".join(lines),
        "sub_items": sub_items,
    }


def evaluate_math_query(raw_query: str) -> dict[str, Any] | None:
    """Unified entrypoint returning {'answer', 'subtitle', 'badge', 'preview', optional 'sub_items'} or None."""
    q = raw_query.strip()
    if not q:
        return None

    # Wait quietly while user is still typing an English prefix like "what is integral of"
    if re.match(r"^(?:what\s+is|find|compute|evaluate)?\s*(?:the\s+)?(?:integral|integrate|derivative|differentiate|limit|lim|taylor|maclaurin|solve|expand|factor|simplify)\s*(?:of\s+)?$", q, re.I):
        return None

    res, err = _eval_single_math(q)
    if res is not None:
        return res

    # If multiple comma-separated expressions were pasted at once, evaluate as a batch!
    batch = _eval_batch_queries(q)
    if batch is not None:
        return batch

    if err is not None:
        cleaned = _strip_calc_prefixes(q)
        return {"answer": f"Math error: {err}", "subtitle": cleaned, "badge": "Math", "preview": f"Query: {cleaned}\nError: {err}"}
    return None


def eval_math_str(raw_query: str) -> str | None:
    res = evaluate_math_query(raw_query)
    if res and not str(res.get("answer", "")).startswith("Math error:"):
        return str(res["answer"])
    return None


def _safe_eval_plot_expr(py_expr: str, env_base: dict[str, Any]):
    """Compile a strictly whitelisted math AST evaluator (no attributes, subscripts, or arbitrary builtins)."""
    import ast
    import operator

    bin_ops = {
        ast.Add: operator.add,
        ast.Sub: operator.sub,
        ast.Mult: operator.mul,
        ast.Div: operator.truediv,
        ast.FloorDiv: operator.floordiv,
        ast.Mod: operator.mod,
        ast.Pow: operator.pow,
    }
    un_ops = {ast.UAdd: operator.pos, ast.USub: operator.neg}

    tree = ast.parse(py_expr, mode="eval")

    def _check(node: ast.AST) -> None:
        if isinstance(node, ast.Expression):
            _check(node.body)
        elif isinstance(node, ast.Constant):
            if not isinstance(node.value, (int, float)) or isinstance(node.value, bool):
                raise ValueError("Unsupported literal")
        elif isinstance(node, ast.Name):
            if node.id != "x" and node.id not in env_base:
                raise ValueError(f"Unknown symbol: {node.id}")
        elif isinstance(node, ast.UnaryOp) and type(node.op) in un_ops:
            _check(node.operand)
        elif isinstance(node, ast.BinOp) and type(node.op) in bin_ops:
            _check(node.left)
            _check(node.right)
        elif isinstance(node, ast.Call) and isinstance(node.func, ast.Name) and node.func.id in env_base and not node.keywords:
            if not callable(env_base[node.func.id]):
                raise ValueError("Non-callable target")
            for a in node.args:
                _check(a)
        else:
            raise ValueError(f"Disallowed AST node: {type(node).__name__}")

    def _eval(node: ast.AST, x_val: float) -> float:
        if isinstance(node, ast.Expression):
            return _eval(node.body, x_val)
        if isinstance(node, ast.Constant):
            return float(node.value)
        if isinstance(node, ast.Name):
            return float(x_val) if node.id == "x" else float(env_base[node.id])
        if isinstance(node, ast.UnaryOp):
            return float(un_ops[type(node.op)](_eval(node.operand, x_val)))
        if isinstance(node, ast.BinOp):
            lv = _eval(node.left, x_val)
            rv = _eval(node.right, x_val)
            if isinstance(node.op, ast.Pow) and abs(rv) > 1000:
                raise ValueError("Exponent out of bounds")
            return float(bin_ops[type(node.op)](lv, rv))
        if isinstance(node, ast.Call):
            fn = env_base[node.func.id]
            args = [_eval(a, x_val) for a in node.args]
            return float(fn(*args))
        raise ValueError("Invalid AST")

    _check(tree)
    return lambda x_val: _eval(tree, x_val)


def render_plot_png(raw_expr: str, out_path: str | None = None, x_min: float = -10.0, x_max: float = 10.0) -> dict[str, Any] | None:
    """Render a crisp 2D coordinate plot PNG using Pillow (zero extra deps)."""
    try:
        from PIL import Image, ImageDraw
    except Exception:
        return None
    expr_s = re.sub(r"^(?:plot|graph)\s+", "", raw_expr.strip(), flags=re.I).strip()
    expr_s = re.sub(r"^\s*y\s*=\s*", "", expr_s, flags=re.I)
    if not expr_s or len(expr_s) > 256:
        return None
    env_base = {
        "sin": math.sin, "cos": math.cos, "tan": math.tan, "asin": math.asin,
        "acos": math.acos, "atan": math.atan, "sinh": math.sinh, "cosh": math.cosh,
        "tanh": math.tanh, "exp": math.exp, "log": math.log, "ln": math.log,
        "log10": math.log10, "sqrt": math.sqrt, "abs": abs, "floor": math.floor,
        "ceil": math.ceil, "pi": math.pi, "e": math.e,
    }
    py_expr = expr_s.replace("^", "**")
    py_expr = re.sub(r"(\d)([a-zA-Z(])", r"\1*\2", py_expr)
    try:
        fn = _safe_eval_plot_expr(py_expr, env_base)
    except Exception:
        return None
    w, h = 440, 220
    xs = [x_min + (x_max - x_min) * i / (w - 1) for i in range(w)]
    ys: list[float | None] = []
    for x in xs:
        try:
            v = fn(x)
            ys.append(v if math.isfinite(v) and abs(v) < 1e6 else None)
        except Exception:
            ys.append(None)
    finite = [y for y in ys if y is not None]
    if len(finite) < 4:
        return None
    y_lo, y_hi = min(finite), max(finite)
    if abs(y_hi - y_lo) < 1e-9:
        y_lo -= 1.0
        y_hi += 1.0
    pad = (y_hi - y_lo) * 0.12
    y_lo -= pad
    y_hi += pad

    img = Image.new("RGBA", (w, h), (16, 18, 28, 255))
    draw = ImageDraw.Draw(img)
    # Axes
    if y_lo <= 0 <= y_hi:
        ay = int(round((y_hi - 0.0) / (y_hi - y_lo) * (h - 1)))
        draw.line([(0, ay), (w - 1, ay)], fill=(70, 80, 110, 255), width=1)
    if x_min <= 0 <= x_max:
        ax = int(round((0.0 - x_min) / (x_max - x_min) * (w - 1)))
        draw.line([(ax, 0), (ax, h - 1)], fill=(70, 80, 110, 255), width=1)

    pts: list[tuple[int, int]] = []
    prev_y: float | None = None
    for i, y in enumerate(ys):
        if y is None or (prev_y is not None and abs(y - prev_y) > (y_hi - y_lo) * 0.7):
            if len(pts) >= 2:
                draw.line(pts, fill=(137, 180, 250, 255), width=2)
            pts = []
            prev_y = y
            continue
        py = int(round((y_hi - y) / (y_hi - y_lo) * (h - 1)))
        pts.append((i, max(0, min(h - 1, py))))
        prev_y = y
    if len(pts) >= 2:
        draw.line(pts, fill=(137, 180, 250, 255), width=2)

    if not out_path:
        import hashlib, os
        from pathlib import Path
        cdir = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "waybar-shell"
        cdir.mkdir(parents=True, exist_ok=True)
        hsh = hashlib.sha1(expr_s.encode("utf-8")).hexdigest()[:10]
        out_path = str(cdir / f"plot-{hsh}.png")
    img.save(out_path, "PNG")
    return {"path": out_path, "expr": expr_s, "y_min": round(y_lo, 3), "y_max": round(y_hi, 3)}


if __name__ == "__main__":
    import sys
    query = " ".join(sys.argv[1:]).strip()
    if query:
        import json
        print(json.dumps(evaluate_math_query(query), indent=2, ensure_ascii=False))

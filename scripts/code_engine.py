#!/usr/bin/env python3
"""Offline-first 4-language (C, C++, Python, Java) DSA Code Engine for Milkyway Intelligence."""

from __future__ import annotations

import json
import re
from pathlib import Path
from typing import Any

LIBRARY_PATH = Path(__file__).resolve().with_name("code_library.json")

_LANG_MAP = {
    "c": "c",
    "c++": "cpp",
    "cpp": "cpp",
    "cxx": "cpp",
    "python": "python",
    "py": "python",
    "java": "java",
}

_LANG_LABELS = {
    "c": "C",
    "cpp": "C++",
    "python": "Python",
    "java": "Java",
}

_TRIGGERS_RE = re.compile(
    r"^(?:what\s+(?:is|'s)\s+(?:the\s+)?code\s+(?:for|of)|"
    r"give\s+(?:me\s+)?(?:the\s+)?code\s+(?:for|of)|"
    r"show\s+(?:me\s+)?(?:the\s+)?code\s+(?:for|of)|"
    r"write\s+(?:a\s+)?(?:program|code)\s+(?:for|of)|"
    r"code\s+(?:for|of)|algorithm\s+(?:for|of)|dsa\s+)",
    re.I,
)
_LANG_PHRASE_RE = re.compile(r"\b(?:in|using|lang|language)?\s*(c\+\+|cpp|cxx|python|java|py|c)\b", re.I)

_LIB_CACHE: list[dict[str, Any]] | None = None


def load_library() -> list[dict[str, Any]]:
    global _LIB_CACHE
    if _LIB_CACHE is not None:
        return _LIB_CACHE
    if not LIBRARY_PATH.exists():
        _LIB_CACHE = []
        return _LIB_CACHE
    data = json.loads(LIBRARY_PATH.read_text(encoding="utf-8"))
    if isinstance(data, dict):
        _LIB_CACHE = list(data.get("algorithms", []))
    elif isinstance(data, list):
        _LIB_CACHE = data
    else:
        _LIB_CACHE = []
    return _LIB_CACHE


def _normalize(text: str) -> str:
    s = text.lower().replace("c++", " cpp ")
    s = re.sub(r"[^a-z0-9+\s_-]+", " ", s)
    return " ".join(s.split())


def extract_code_intent(query: str) -> tuple[str, str, bool]:
    """Return (topic_query, preferred_lang, explicit_code_intent)."""
    q = query.strip()
    explicit = bool(_TRIGGERS_RE.search(q))
    cleaned = _TRIGGERS_RE.sub(" ", q).strip()

    preferred_lang = "python"
    lang_matches = list(_LANG_PHRASE_RE.finditer(cleaned))
    if lang_matches:
        last_tok = lang_matches[-1].group(1).lower()
        preferred_lang = _LANG_MAP.get(last_tok, "python")
        # Remove language marker only when it looks like a language qualifier
        cleaned_wo_lang = _LANG_PHRASE_RE.sub(" ", cleaned).strip()
        if cleaned_wo_lang:
            cleaned = cleaned_wo_lang

    return " ".join(cleaned.split()), preferred_lang, explicit


def score_algorithm(topic_q: str, algo: dict[str, Any]) -> int:
    nq = _normalize(topic_q)
    if not nq:
        return 0
    title = _normalize(algo.get("title", ""))
    aid = _normalize(algo.get("id", "").replace("_", " "))
    aliases = [_normalize(a) for a in algo.get("aliases", [])]
    cat = _normalize(algo.get("category", ""))

    if nq == title or nq == aid or nq in aliases:
        return 1000
    if title.startswith(nq) or any(a.startswith(nq) for a in aliases):
        return 850
    if nq in title or any(nq in a for a in aliases):
        return 720

    q_tokens = set(nq.split())
    hay_tokens = set(title.split()) | set(aid.split()) | set(cat.split())
    for a in aliases:
        hay_tokens.update(a.split())
    overlap = q_tokens & hay_tokens
    if not overlap:
        return 0
    ratio = len(overlap) / max(1, len(q_tokens))
    if ratio >= 1.0:
        return 680 + len(overlap) * 15
    if ratio >= 0.5 and len(nq) >= 3:
        return int(400 * ratio) + len(overlap) * 10
    return 0


def lookup_code(query: str, limit: int = 5) -> dict[str, Any] | None:
    """Search offline DSA library; returns top matches + detected preferred language."""
    topic_q, pref_lang, explicit = extract_code_intent(query)
    lib = load_library()
    if not lib:
        return None

    # Allow listing all when query explicitly is "code" or "dsa"
    if not topic_q and explicit:
        matches = [(500, algo) for algo in lib[:limit]]
    else:
        matches = []
        for algo in lib:
            sc = score_algorithm(topic_q, algo)
            # Without an explicit "code for..." trigger, require stronger match so app searches aren't polluted
            min_sc = 350 if explicit else 650
            if sc >= min_sc:
                matches.append((sc, algo))
        matches.sort(key=lambda x: (-x[0], x[1].get("title", "")))

    if not matches:
        return None

    results = []
    for sc, algo in matches[:limit]:
        entry = dict(algo)
        entry["score"] = sc
        entry["preferred_lang"] = pref_lang
        entry["preferred_label"] = _LANG_LABELS.get(pref_lang, "Python")
        results.append(entry)

    return {
        "query": query,
        "topic": topic_q,
        "preferred_lang": pref_lang,
        "explicit": explicit,
        "matches": results,
    }


def format_preview(algo: dict[str, Any], lang: str | None = None) -> str:
    chosen = lang if lang in ("c", "cpp", "python", "java") else algo.get("preferred_lang", "python")
    lbl = _LANG_LABELS.get(chosen, "Python")
    code = (algo.get("code") or {}).get(chosen, "")
    lines = [
        f"{algo.get('title', '')}  [{algo.get('category', '')}]",
        f"Time: {algo.get('time_complexity', '?')}  |  Space: {algo.get('space_complexity', '?')}",
        f"Verified: {'Yes (4-lang suite)' if algo.get('verified') else 'Unverified'}",
        "",
        f"--- {lbl} ---",
        code,
        "",
        "--- Sample Input ---",
        str(algo.get("sample_input", "")),
        "--- Sample Output ---",
        str(algo.get("sample_output", "")),
    ]
    if algo.get("edge_cases"):
        lines.extend(["", f"Edge cases: {algo['edge_cases']}"])
    return "\n".join(lines)


if __name__ == "__main__":
    import sys
    q = " ".join(sys.argv[1:]) or "what is the code for dutch national flag in java"
    res = lookup_code(q)
    print(json.dumps(res, indent=2, ensure_ascii=False))

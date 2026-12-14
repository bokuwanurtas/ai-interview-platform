"""Materialize the approved split only. No answer keys or private data."""
from pathlib import Path
import json
import hashlib

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "datasets"
OUTPUT = DATA / "processed" / "knowledge.jsonl"


def rows(path):
    for line in path.read_text(encoding="utf8").splitlines():
        yield json.loads(line)


def key(question):
    return " ".join(question.casefold().split()).rstrip("?.!")


def base_documents():
    hidden = {key(x["question"]) for x in rows(DATA / "processed/holdout_questions.jsonl")}
    lookup = {(s, x["question"]): x for s in ("hr", "software")
              for x in rows(DATA / "cleaned" / (s + "_review.jsonl"))}
    seen = set()
    for row in rows(DATA / "processed/development_questions.jsonl"):
        source, q = row["source"], row["question"]
        k = key(q)
        if k in hidden or k in seen or len(q) > 500 or not k:
            raise ValueError("Split violation or malformed question")
        seen.add(k)
        meta = lookup[source, q]
        categories = [c if c != 'General Program' else 'General Programming' for c in meta['categories']]
        difficulty = meta["levels"][0] if len(meta["levels"]) == 1 else "Unknown"
        yield dict(id=hashlib.sha256(k.encode()).hexdigest(), source=source,
                   question=q, topic=", ".join(sorted(set(categories))), difficulty=difficulty)


def documents():
    base = list(base_documents())
    yield from base
    extra = OUTPUT.with_name("expanded_questions.jsonl")
    if not extra.exists():
        return
    seen = {key(d["question"]) for d in base}
    seen.update(key(d["question"]) for d in rows(OUTPUT.with_name("holdout_questions.jsonl")))
    for d in rows(extra):
        k = key(d["question"])
        if (set(d) != set(base[0]) or d["source"] != "software" or not k or k in seen
                or len(d["question"]) > 280 or hashlib.sha256(k.encode()).hexdigest() != d["id"]):
            raise ValueError("Invalid expansion or split overlap")
        seen.add(k)
        yield d


if __name__ == "__main__":
    docs = list(documents())
    OUTPUT.write_text("".join(json.dumps(x, ensure_ascii=False) + "\n" for x in docs), encoding="utf8")
    print(len(docs), "development questions. All holdout keys excluded.")

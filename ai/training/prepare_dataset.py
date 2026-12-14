"""Prepare local review files from the three interview archives, without extracting private records."""
import csv
import hashlib
import io
import json
from collections import Counter
from pathlib import Path
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1] / "datasets"
RAW = ROOT / "raw"


def json_rows(stream):
    """Stream the top-level array, keeping only a partial record between chunks."""
    decoder = json.JSONDecoder()
    buf = ""
    state = "start"
    while chunk := stream.read(1024 * 1024):
        buf += chunk
        pos = 0
        while pos < len(buf):
            if buf[pos].isspace():
                pos += 1
                continue
            if state == "start" and buf[pos] == "[":
                state = "first"
            elif state in ("first", "after") and buf[pos] == "]":
                state = "end"
            elif state == "after" and buf[pos] == ",":
                state = "next"
            elif state in ("first", "next") and buf[pos] == "{":
                try:
                    row, pos = decoder.raw_decode(buf, pos)
                except json.JSONDecodeError:
                    break
                yield row
                state = "after"
                continue
            else:
                raise ValueError("Unexpected JSON array structure")
            pos += 1
        buf = buf[pos:]
        if len(buf) > 2000000:
            raise ValueError("Invalid or oversized JSON record")
    if state != "end" or buf.strip():
        raise ValueError("Incomplete JSON array")


def save(path, rows):
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8") as out:
        for row in rows:
            out.write(json.dumps(row, ensure_ascii=False) + "\n")


def key(text):
    return " ".join(text.casefold().split()).rstrip("?.!")


def review(rows, hr):
    counts = Counter()
    questions, answers, categories = {}, Counter(), Counter()
    for row in rows:
        counts["rows"] += 1
        q = row["question" if hr else "Question"].strip()
        a = row["ideal_answer" if hr else "Answer"].strip()
        category = row["category" if hr else "Category"].strip()
        if not key(q) or not a:
            counts["missing"] += 1
            continue
        if a.endswith(q):
            a = a[:-len(q)].strip()
            counts["question_suffix"] += 1
        if not a:
            counts["empty_after_cleanup"] += 1
            continue
        categories[category] += 1
        answers[a] += 1
        k = key(q)
        if k not in questions:
            questions[k] = {"question": q, "categories": set(), "answers": set(), "levels": set(), "rows": 0}
        item = questions[k]
        item["categories"].add(category)
        item["levels"].add(row["difficulty" if hr else "Difficulty"].strip())
        item["answers"].add(a)
        item["rows"] += 1
    result = []
    for k, item in questions.items():
        for field in ("categories", "levels", "answers"):
            item[field] = sorted(item[field])
        item["review_required"] = True
        result.append(item)
    counts["unique_questions"] = len(result)
    counts["duplicate_questions"] = sum(x["rows"] - 1 for x in result)
    counts["unique_answer_texts"] = len(answers)
    counts["multiple_answers"] = sum(len(x["answers"]) > 1 for x in result)
    counts["conflicting_difficulties"] = sum(len(x["levels"]) > 1 for x in result)
    return result, dict(counts, categories=dict(categories))


def main():
    report = {}
    pool = {}
    for name, member, kind in [
        ("Interview Selection Dataset", "Data - Base.csv", "selection"),
        ("Software Engineering Interview Questions Dataset", "Software Questions.csv", "software"),
        ("HR Interview Questions and Ideal Answers", "hr_interview_questions_dataset.json", "hr"),
    ]:
        with ZipFile(RAW / (name + ".zip")) as archive, archive.open(member) as src:
            text = io.TextIOWrapper(src, encoding="utf-8-sig" if kind == "hr" else "cp1252",
                                    errors="replace" if kind == "selection" else "strict", newline="")
            if kind == "selection":
                reader = csv.reader(text)
                report[kind] = {"columns": len(next(reader)), "rows": sum(1 for r in reader if r),
                                "excluded": "Candidate details and hiring outcomes. Aggregate counts only."}
            else:
                rows = json_rows(text) if kind == "hr" else csv.DictReader(text)
                items, report[kind] = review(rows, kind == "hr")
                save(ROOT / "cleaned" / (kind + "_review.jsonl"), items)
                for item in items:
                    k = key(item["question"])
                    pool.setdefault(k, {"question": item["question"], "source": kind})
            print(kind, report[kind], flush=True)
    # Deterministic, question-only partitions. No model targets until human review.
    keys = sorted(pool, key=lambda s: hashlib.sha256(s.encode()).digest())
    cut = len(keys) // 5
    for label, part in [("holdout", keys[:cut]), ("development", keys[cut:])]:
        save(ROOT / "processed" / (label + "_questions.jsonl"), (pool[k] for k in part))
        report[label] = len(part)
    (ROOT / "audit.json").write_text(json.dumps(report, indent=2), encoding="utf8")


if __name__ == "__main__":
    main()

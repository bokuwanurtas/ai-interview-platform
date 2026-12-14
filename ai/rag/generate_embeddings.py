"""Compute and cache local question vectors. Resume after interrupted batches."""
import json
import math
import urllib.request
from prepare_knowledge import OUTPUT, rows, documents

MODEL = "bge-m3"
DIM = 1024
CACHE = OUTPUT.with_name("bge-m3.vectors.jsonl")


def embed(texts):
    body = dict(model=MODEL, input=texts, truncate=False, keep_alive="15m",
                options=dict(num_gpu=0, num_ctx=512))
    req = urllib.request.Request("http://127.0.0.1:11434/api/embed",
                                 data=json.dumps(body).encode(), headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=120) as response:
        vectors = json.load(response)["embeddings"]
    if len(vectors) != len(texts) or any(len(v) != DIM or not all(map(math.isfinite, v))
                                         or not any(v) for v in vectors):
        raise ValueError("Invalid embedding response")
    return vectors


def cached():
    return {v["id"]: v for v in rows(CACHE) if v["model"] == MODEL} if CACHE.exists() else {}


def generate(docs):
    known = cached()
    missing = [d for d in docs if known.get(d["id"], {}).get("doc") != d]
    for i in range(0, len(missing), 12):
        batch = missing[i:i+12]
        vectors = embed([d["topic"] + ". " + d["question"] for d in batch])
        with CACHE.open("a", encoding="utf8") as out:
            for d, vector in zip(batch, vectors):
                print(json.dumps(dict(id=d["id"], doc=d, model=MODEL, vector=vector)), file=out)
        print(i+len(batch), "/", len(missing), flush=True)
    print(len(docs), "vectors ready")


if __name__ == "__main__":
    docs = list(rows(OUTPUT))
    if docs != list(documents()):
        raise ValueError("Run prepare_knowledge.py first")
    generate(docs)

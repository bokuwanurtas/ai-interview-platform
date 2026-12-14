"""Screen new questions against evaluation queries, baseline and each other."""
from expand import CAT, OUT, rows, base_documents, json
from generate_embeddings import cached, embed
from import_knowledge import sql, literal


def select():
    cache = cached()
    base = list(base_documents())
    docs = base + [x["doc"] for x in rows(CAT)]
    hidden = list(rows(OUT / "holdout_questions.jsonl"))
    values = []
    for i,d in enumerate(docs):
        x = cache[d["id"]]
        if x["doc"] != d:
            raise ValueError("stale vector")
        values.append(f"({i},{literal(json.dumps(x['vector']))})")
    for offset in range(0,len(hidden),12):
        for j,v in enumerate(embed([x["question"] for x in hidden[offset:offset+12]])):
            values.append(f"({-1-offset-j},{literal(json.dumps(v))})")
    pairs = sql("CREATE TEMP TABLE pool(i int,v vector(1024)); INSERT INTO pool VALUES " +
                ",\n".join(values) + f""";
        ALTER TABLE pool ALTER COLUMN v SET STORAGE PLAIN;
        SELECT a.i,b.i FROM pool a CROSS JOIN pool b
        WHERE a.i >= {len(base)} AND b.i < a.i
        AND (a.v <=> b.v) <= CASE WHEN b.i < 0 THEN 0.22 ELSE 0.10 END
        ORDER BY a.i,b.i;""")
    reject = {}
    for pair in pairs.splitlines():
        a,b = map(int,pair.split("|"))
        if b not in reject:
            reject.setdefault(a, "holdout" if b < 0 else "duplicate")
    kept = [d for i,d in enumerate(docs) if i>=len(base) and i not in reject]
    if not kept:
        raise ValueError("empty expansion")
    path = OUT / "expanded_questions.jsonl"
    path.with_suffix(".tmp").write_text("".join(json.dumps(d,ensure_ascii=False)+"\n" for d in kept), encoding="utf8")
    path.with_suffix(".tmp").replace(path)
    print("accepted",len(kept),"holdout",list(reject.values()).count("holdout"),"total rejected",len(reject))


if __name__ == "__main__":
    select()

"""Build a local review catalog and cache candidate embeddings without publishing."""
import hashlib
import json
import re
from zipfile import ZipFile
from prepare_knowledge import DATA, rows, key, base_documents
from generate_embeddings import generate

REPOS = {
    "ViacheslavChernyshov/java-interview-questions-and-answers": "3ee442a7fb3a6a18adda4327bd433475e2b8ba41",
    "ivankupach/fullstack-interview-questions": "ff5ff7bb6b042c4bcd7753e098ee55ba3350da40",
}
OUT = DATA / "processed"
CAT = OUT / "github_review.jsonl"
BLOCK = re.compile(r"stored procedure|load balanc|blue.green|microservices?|oauth|docker|branching|infrastructure as code|\biac\b|\bmvc\b|merge conflict|unit test|normali[sz]ation|\bcdn\b|content delivery network|cookie|\borm\b|blockchain|===|pagerank|recursi|notification system|caching|\bseo\b|password|closure|messaging system|\bgit\b|authentication system|anomaly detection", re.I)


def clean(q):
    return " ".join(q.replace(chr(96), "").replace("**", "").split()).strip()


def extract(paths, read, java):
    for p in sorted(paths):
        m = re.fullmatch(r"eng/(\d+)\. ([^/]+)/(0*[1-9]\d*)\. .*\.md", p)
        if java and m:
            t = read(p).strip()
            title, _, body = t.partition("\n")
            if not title.startswith("# "):
                continue
            ru = [s for s in paths if s.startswith("ru/" + m[1] + ". ") and
                  s.split("/")[-1].startswith(m[3] + ". ") and s.endswith(".md")]
            parts = re.split(r"(?im)^## .*?tricky questions.*$", body, maxsplit=1)
            follow = re.findall(r"(?m)^### \d+[.)] (.+\?)\s*$", parts[-1]) if len(parts)>1 else []
            yield p, "Java " + m[2], title[2:], "Unknown", parts[0], follow, ru[0] if len(ru)==1 else None
        elif not java and re.fullmatch(r"[\w-]+/README.md", p):
            for n, q, body in re.findall(r"^### (\d+)\. ([^\n]+)\n(.*?)(?=^#{1,3} |\Z)", read(p), re.M|re.S):
                level = next((v for k,v in zip(("Junior","Middle","Senior"),("Easy","Medium","Hard"))
                              if k in body[:65]), "Unknown")
                answer = re.split(r"(?im)^> .*?follow-up", body, maxsplit=1)[0].strip().split("\n",1)[-1]
                follow = re.findall(r"(?im)^> \*\*Follow-up:\*\* (.+?\?)", body)
                yield p+"#"+n, p.split("/")[0], q, level, answer, follow, None


def build():
    seen = {key(x["question"]) for x in base_documents()}
    seen.update(key(x["question"]) for x in rows(OUT / "holdout_questions.jsonl"))
    docs = []
    with CAT.open("w", encoding="utf8") as dest:
        for repo, rev in REPOS.items():
            name = repo.split("/")[1]
            archive = DATA / "raw" / f"{name}-{rev}.zip"
            with ZipFile(archive) as z:
                paths = {p.split("/",1)[1]:p for p in z.namelist() if "/" in p}
                def read(p):
                    return z.read(paths[p]).decode("utf-8-sig").replace("\r\n","\n")
                if not read("LICENSE").startswith("MIT License"):
                    raise ValueError(repo)
                (DATA / (name+".LICENSE")).write_text(read("LICENSE"), encoding="utf8")
                count = len(docs)
                for path, topic, title, difficulty, answer, follow, ru in extract(paths,read,name.startswith("java")):
                    q = clean(title)
                    if "?" not in q:
                        q = q.rstrip(".")
                        q += "?"
                    k = key(q)
                    if (k in seen or BLOCK.search(q) or not 10 <= len(q) <= 280 or len(answer.strip()) < 40
                            or re.search(r"https?://|[<>{}\[\]]|ignore previous|system prompt|^\W", q, re.I)):
                        continue
                    seen.add(k)
                    doc = dict(id=hashlib.sha256(k.encode()).hexdigest(), source="software",
                               question=q, topic=topic, difficulty=difficulty)
                    docs.append(doc)
                    print(json.dumps(dict(doc=doc, repo=repo, revision=rev, path=path, ru_path=ru,
                                          answer_markdown=answer.strip(), followups=list(map(clean,follow))),
                                     ensure_ascii=False), file=dest)
                print(repo, len(docs)-count, hashlib.sha256(archive.read_bytes()).hexdigest())
    return docs


if __name__ == "__main__":
    generate(build())

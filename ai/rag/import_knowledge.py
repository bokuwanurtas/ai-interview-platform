"""Import the complete checked corpus in one transaction through Compose psql."""
import json
import subprocess
from prepare_knowledge import ROOT, documents
from generate_embeddings import cached, DIM

PROJECT = ROOT.parent / "ai-interview-platform"


def sql(script):
    command = ["docker", "compose", "exec", "-T", "-e", "PGCLIENTENCODING=UTF8", "postgres",
               "sh", "-c", 'exec psql -X -qAt -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB"']
    return subprocess.run(command, cwd=PROJECT, input=script, encoding="utf8",
                          stdout=subprocess.PIPE, check=True).stdout.strip()


def literal(value):
    return "'" + value.replace("'", "''") + "'"


if __name__ == "__main__":
    cache = cached()
    values = []
    for doc in documents():
        entry = cache[doc["id"]]
        if entry["doc"] != doc or len(entry["vector"]) != DIM:
            raise ValueError("Stale vector. Regenerate embeddings.")
        data = [doc[k] for k in ("id", "source", "question", "topic", "difficulty")]
        values.append("(" + ",".join(map(literal, data + [json.dumps(entry["vector"], allow_nan=False)])) + ")")
    if not values:
        raise ValueError("Refusing empty import")
    print(sql("""
        BEGIN;
        SET LOCAL standard_conforming_strings = on;
        CREATE EXTENSION IF NOT EXISTS vector;
        CREATE TABLE IF NOT EXISTS practice_knowledge_bge_m3 (
            id text PRIMARY KEY, source text NOT NULL CHECK(source IN ('software','hr')),
            question text UNIQUE NOT NULL, topic text NOT NULL, difficulty text NOT NULL,
            embedding vector(1024) NOT NULL
        );
        DELETE FROM practice_knowledge_bge_m3;
        INSERT INTO practice_knowledge_bge_m3(id,source,question,topic,difficulty,embedding) VALUES
        """ + ",\n".join(values) + """;
        SELECT count(*) FROM practice_knowledge_bge_m3;
        COMMIT;
    """), "indexed")

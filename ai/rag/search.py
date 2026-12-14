import sys
import json
from time import perf_counter
from generate_embeddings import embed
from import_knowledge import sql, literal


def search(query):
    vector = literal(json.dumps(embed([query])[0]))
    return sql(f"""SELECT round((1-(embedding <=> {vector}::vector))::numeric,3), source, topic, question
        FROM practice_knowledge_bge_m3 ORDER BY embedding <=> {vector}::vector, id LIMIT 3;""")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit("Provide a search query")
    start = perf_counter()
    print(search(" ".join(sys.argv[1:])))
    print(round(1000*(perf_counter()-start)), "ms")

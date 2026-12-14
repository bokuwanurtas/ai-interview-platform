"""Additional topic probes. Run before importing and again after."""
import json
import sys
from prepare_knowledge import ROOT
from search import search

CASES = [
    ("Как работает HashMap при коллизиях ключей?", "collision"),
    ("Как Spring внедряет зависимости через конструктор?", "dependency injection|constructor injection"),
    ("Как Hibernate загружает связанные объекты лениво?", "lazy"),
    ("How does Kafka divide partitions among consumers in a group?", "consumer group|rebalance"),
    ("How does the JVM collect garbage?", "garbage|gc"),
    ("How do you use useEffect in React?", "useeffect"),
    ("What are generics in TypeScript?", "generic"),
    ("Зачем нужен VACUUM в PostgreSQL?", "vacuum"),
    ("What is the purpose of a Redis eviction policy?", "eviction|evict"),
    ("How does Node.js handle its event loop?", "event loop"),
]


if __name__ == "__main__":
    phase = sys.argv[1]
    if phase not in ("before","after"):
        raise ValueError(phase)
    report = []
    for query, expected in CASES:
        hits = search(query).splitlines()
        rank = next((i for i,line in enumerate(hits,1)
                     if any(w in line.split("|",3)[-1].lower() for w in expected.split("|"))), None)
        report.append(dict(query=query,expected=expected,results=hits,rank=rank))
        print(rank,hits[0][:120])
    (ROOT / f"evaluation/coverage_{phase}.json").write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding="utf8")

"""Small hand-labelled smoke check, not an accuracy estimate for the interviewer."""
import json
from time import perf_counter
from search import search
from prepare_knowledge import ROOT

CASES = [
    ("en", "How do indexes make SQL reads faster?", "index"),
    ("ru", "Как ускорить поиск строк в базе с помощью индексов?", "index"),
    ("kk", "Дерекқордағы индекс сұрауды қалай жылдамдатады?", "index"),
    ("mixed", "SQL индексі қалай работает при поиске строк?", "index"),
    ("en", "Describe an API that follows REST conventions", "restful"),
    ("ru", "Чем отличаются запросы GET и POST?", "get and post"),
    ("kk", "Командада келіспеушілікті қалай шешесіз?", "disagreement|conflict"),
    ("mixed", "Java-да несколько потоков қалай работают?", "thread"),
    ("en", "How would you resolve disagreements with teammates?", "disagreement|conflict"),
    ("ru", "Для чего нужен внешний ключ в таблице SQL?", "foreign key"),
    ("kk", "Сұрыпталған массивте екілік іздеу қалай жұмыс істейді?", "binary search"),
    ("mixed", "Что такое транзакция және ACID қасиеттері?", "acid")
]

if __name__ == "__main__":
    report = []
    for lang, query, expected in CASES:
        start = perf_counter()
        hits = search(query).splitlines()
        rank = next((i for i, hit in enumerate(hits, 1)
                     if any(w in hit.split("|")[-1].lower() for w in expected.split("|"))), None)
        report.append(dict(language=lang, query=query, expected=expected, rank=rank,
                           elapsed_ms=round((perf_counter()-start)*1000), results=hits))
        print(lang, rank, hits[0][:95], flush=True)
    for n in (1, 3):
        print("Hits at", n, sum(1 for r in report if r["rank"] and r["rank"] <= n), "/", len(CASES))
    (ROOT / "evaluation/rag_smoke.json").write_text(json.dumps(report, ensure_ascii=False, indent=2),
                                                    encoding="utf8")

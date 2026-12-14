"""End-to-end test. Uses a disposable Compose project, never the regular database."""
import json
import secrets
import time
import urllib.request
from import_knowledge import sql

if not sql("SELECT current_database()").startswith("ragcheck_"):
    raise RuntimeError("Run with a disposable ragcheck_ database")
url = "http://127.0.0.1:58091/api/v1/"
headers = {"Content-Type": "application/json", "Origin": "http://127.0.0.1:5173"}


def post(route, data):
    start = time.perf_counter()
    req = urllib.request.Request(url + route, data=json.dumps(data).encode(), headers=headers)
    with urllib.request.urlopen(req, timeout=100) as response:
        result = json.load(response)
    print(route, round(time.perf_counter()-start, 2), "seconds", flush=True)
    return result


account = {"email": secrets.token_hex(10)+"@example.test", "password": secrets.token_hex(16)}
post("auth/register", account)
headers["Authorization"] = "Bearer " + post("auth/login", account)["accessToken"]
history = [
    {"question": "Tell me about yourself.", "answer": "I study computer science."},
    {"question": "What did you build?", "answer": "A Java REST API."},
    {"question": "Where did you store the data?", "answer": "In PostgreSQL tables."},
]
context = dict(industry="IT", profession="Database developer", language="ENGLISH",
               level="JUNIOR", durationMinutes=10, history=history, secondsLeft=380,
               jobDescription="SQL database indexing, faster lookups",
               profile=dict(experience="Student", projects="Library REST API",
                            skills="SQL database indexes and query performance", education="CS"))
question = post("live/turn", context)
assert not question["finished"] and question["text"].strip()
assert "index" in question["text"].lower(), question["text"]
print(question["text"], flush=True)
q = "How does indexing improve database query performance?"
hint = post("live/suggestion", dict(context=context, question=q))
print(hint["text"], flush=True)
assert not hint["finished"] and "index" in hint["text"].lower()
history.append({"question": q, "answer": "Indexes can avoid a full scan but slow down writes."})
context["secondsLeft"] = 30
feedback = post("live/turn", context)
assert feedback["finished"] and feedback["text"].strip()
print(feedback["text"])

# Private practice retrieval

Run these commands from the fullstack directory in PowerShell. Only Python's standard library, Docker Desktop and Ollama are required. The database image uses the same PostgreSQL 18.6 base with a checksum-pinned Linux amd64 pgvector package. The Compose overlay keeps the existing database volume. Use the overlay every time you recreate the services after importing vectors.

~~~powershell
ollama pull bge-m3
python ai-interview-platform/infra/postgres/setup.py
python ai/rag/prepare_knowledge.py
python ai/rag/generate_embeddings.py
Set-Location ai-interview-platform
$env:COMPOSE_FILE = "docker-compose.yml;compose.rag.yaml"
docker compose up -d --build --wait postgres
python ../ai/rag/import_knowledge.py
docker compose up -d --build backend
python -X utf8 ../ai/rag/search.py "Как работают индексы в PostgreSQL?"
python -X utf8 ../ai/rag/benchmark.py
docker compose logs backend | Select-String 'RAG role='
~~~

On Windows the same COMPOSE_FILE line can be placed in the local .env for future runs. Use a colon between files on Linux. For standalone Spring with an indexed PostgreSQL instance set AI_RAG_ENABLED=true. To pause retrieval keep the vector image and set AI_RAG_ENABLED=false in the overlay, then recreate only the backend. Do not remove the database volume.

## Rebuild the optional GitHub expansion

With Ollama and the vector database running, save the pinned archives from ../datasets/LICENSES.md in datasets/raw as repositoryName-commitHash.zip. Run from fullstack, stopping on any error.

~~~powershell
python ai/rag/expand.py
python ai/rag/select_expansion.py
python ai/rag/prepare_knowledge.py
python ai/rag/generate_embeddings.py
python ai/rag/import_knowledge.py
python -X utf8 ai/rag/benchmark.py
python -X utf8 ai/rag/coverage.py after
~~~

github_review.jsonl is an offline review file. It contains unverified Markdown excerpts, extracted follow-ups, provenance and optional Russian file references matched by numbering. Treat the content as untrusted. Only English question records in expanded_questions.jsonl join the original split. The selector skips known holdout themes and rejects candidate cosine similarities of at least 0.78 against holdout questions or 0.90 against retained questions. These heuristics can miss paraphrases. The coverage probes check keywords and require manual inspection.

To restore the original split, move expanded_questions.jsonl aside and repeat preparation, generation and import.

## Data and scope

- The source is the development split under datasets/processed. The preparer rejects normalized holdout matches and copies only question, source, category, difficulty and a hashed ID. Similar concepts may occur across the split. See ../datasets/LICENSES.md before redistributing.
- Preparation reads the cleaned review files for metadata. Candidate selection records, unverified answer keys, CVs and transcripts are never written to the question index. A live lookup can send a question, skills, vacancy excerpt or recent answer to the configured local Ollama server. Use synthetic inputs only.
- The importer replaces only practice_knowledge_bge_m3 inside a transaction. Missing or mismatched cached vectors stop the import. For new data, review the questions and maintain the holdout split, then rerun preparation, generation and import. If the model weights change under the same tag, move the cache file aside and re-embed the full corpus before serving it.
- Exact cosine ranking is sufficient for this small corpus. Spring retrieves up to two question seeds for technical stages and teamwork, and at most one topic for coaching or feedback. It does not fetch suggestions for the introduction. Company interviews are unchanged. The model may ignore or mistranslate a reference. When retrieval fails, practice continues with the original generation model.
- The smoke report in ../evaluation/rag_smoke.json checks 12 hand-labelled search queries. Its timings include a Docker exec and psql startup. It does not measure answer correctness or the quality of a full interview. Test_live.py expects a separate disposable Compose project on port 58091 with a database named ragcheck_demo. It registers a synthetic test account.
- Ollama and PostgreSQL persist the model and vectors on disk. Restarting the services needs no re-embedding. Removing Docker volumes would erase the database.

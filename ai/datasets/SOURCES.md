# Interview data shortlist

Reviewed 2026-12-14. Counts and licenses below come from publisher listings. Counts may include translations and duplicates. No new material has been imported.

| Priority | Source | Declared license | Use |
| --- | --- | --- | --- |
| 1 | [ViacheslavChernyshov, Java questions and answers](https://github.com/ViacheslavChernyshov/java-interview-questions-and-answers) | MIT | Start with the 29 Spring and 21 database entries in the topic index. Align Russian and English versions under one concept ID. |
| 2 | [ivankupach, fullstack questions](https://github.com/ivankupach/fullstack-interview-questions) | MIT | Start with [PostgreSQL](https://github.com/ivankupach/fullstack-interview-questions/blob/main/postgres/README.md). Extract the short answer, difficulty and follow-up separately. Some follow-ups contain their own answers. |
| 3 | [JavaJub, Russian Java interview guides](https://github.com/JavaJub/java-interview) | CC BY 4.0 | Review junior and trainee phrasing. Preserve the author's requested attribution and indicate modifications. Treat company claims as unverified. |
| 4 | [Max00035, ML Systems Interview Bench](https://huggingface.co/datasets/Max00035/ml-systems-interview-bench) | Apache-2.0 | 30 examples with concepts, rubrics, answers and follow-ups. Reserve for evaluator testing or schema design. |
| 5 | [ISSAI, MMLU Redux Kazakh](https://huggingface.co/datasets/issai/MMLU_Redux_2.0_Kazakh) | CC BY 4.0 | 5,700 multiple-choice evaluation items across 57 subjects. Keep outside RAG. Does not measure natural dialogue. |

## First experiment

1. Record upstream revisions, license files and attribution before importing. Review provenance and technical correctness. Keep only approved examples.
2. Compare each concept with the existing 172 development and 42 holdout questions. Keep translations, paraphrases and their follow-ups in the same split. Exclude holdout matches from retrieval.
3. Keep reference answers and rubrics separate from the interviewer prompt. Give the interviewer only the question and appropriate follow-up.
4. Test the same synthetic Java interviews with and without retrieval. Compare repeated questions, unsupported CV claims, technical correctness, language consistency and latency.
5. For Kazakh and mixed speech, commission native review of a small set of paired interview turns before expanding coverage.

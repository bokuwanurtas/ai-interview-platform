INSERT INTO specializations (id, code, display_name) VALUES
    ('00000000-0000-4000-8000-000000000001', 'BACKEND', 'Backend'),
    ('00000000-0000-4000-8000-000000000002', 'FRONTEND', 'Frontend'),
    ('00000000-0000-4000-8000-000000000003', 'FULLSTACK', 'Fullstack'),
    ('00000000-0000-4000-8000-000000000004', 'MOBILE', 'Mobile'),
    ('00000000-0000-4000-8000-000000000005', 'DATA_AI', 'Data/AI'),
    ('00000000-0000-4000-8000-000000000006', 'DATABASE', 'Database'),
    ('00000000-0000-4000-8000-000000000007', 'DEVOPS', 'DevOps'),
    ('00000000-0000-4000-8000-000000000008', 'QA', 'QA'),
    ('00000000-0000-4000-8000-000000000009', 'CS', 'CS'),
    ('00000000-0000-4000-8000-000000000010', 'CUSTOM', 'Custom');

INSERT INTO technologies (id, slug, name, category) VALUES
    ('00000000-0000-4000-8100-000000000001', 'go', 'Go', 'LANGUAGE'),
    ('00000000-0000-4000-8100-000000000002', 'sql', 'SQL', 'LANGUAGE'),
    ('00000000-0000-4000-8100-000000000003', 'node-js', 'Node.js', 'RUNTIME'),
    ('00000000-0000-4000-8100-000000000004', 'react', 'React', 'FRAMEWORK'),
    ('00000000-0000-4000-8100-000000000005', 'java', 'Java', 'LANGUAGE'),
    ('00000000-0000-4000-8100-000000000006', 'cpp', 'C++', 'LANGUAGE');

INSERT INTO specialization_technologies (specialization_id, technology_id)
SELECT specialization.id, technology.id
FROM (VALUES
    ('BACKEND', 'go'), ('BACKEND', 'sql'), ('BACKEND', 'node-js'), ('BACKEND', 'java'),
    ('FRONTEND', 'react'), ('FULLSTACK', 'react'), ('FULLSTACK', 'node-js'),
    ('DATA_AI', 'sql'), ('DATABASE', 'sql'), ('CS', 'cpp')
) AS links (code, slug)
JOIN specializations specialization ON specialization.code = links.code
JOIN technologies technology ON technology.slug = links.slug;

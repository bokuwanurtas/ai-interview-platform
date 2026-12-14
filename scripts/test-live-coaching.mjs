import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';

// Only run against a disposable local Compose project.
const root = 'http://127.0.0.1:58091/api/v1';
let token;
async function post(path, body) {
  const start = Date.now();
  const response = await fetch(root + path, {
    method: 'POST', headers: {'Content-Type':'application/json', Origin:'http://127.0.0.1:5173',
      ...(token ? {Authorization:'Bearer ' + token} : {})},
    body: JSON.stringify(body), signal: AbortSignal.timeout(100000)
  });
  const data = await response.json();
  console.log(path, response.status, Date.now()-start, 'ms');
  assert.ok(response.ok, data.code ?? response.statusText);
  return data;
}
const account = {email:randomUUID()+'@example.test', password:'synthetic test password 421'};
await post('/auth/register',account);
token=(await post('/auth/login',account)).accessToken;
const text = [
  'Опыт работы', 'Стажировка в Tech Solutions. Разрабатывал REST API на Java и Spring Boot, работал с PostgreSQL и Spring Data JPA. Настроил авторизацию через JWT, оптимизировал SQL-запросы и писал тесты с JUnit и Mockito.',
  'Проекты', 'AI Interviewer. В команде из пяти человек разрабатывал backend на Java 21 и Spring Boot. Подключил локальную модель Qwen3 через Ollama. В Online Shop реализовал каталог, корзину и оформление заказов, настроил права доступа и Docker.',
  'Технические навыки', 'Java 17/21, SQL, Spring Boot, Spring MVC, Spring Security, Spring Data JPA, Hibernate, PostgreSQL, MySQL, REST API, JWT, JUnit 5, Mockito, Git, GitHub, Docker, Maven, Postman, Swagger.',
  'Образование','Astana IT University. Учусь на третьем курсе Software Engineering.'
].join('\n');
const profile = await post('/resumes/parse',{text});
assert.match(profile.projects,/Ollama/);
const context = {profile,history:[],profession:'Backend-разработчик',industry:'IT и технологии',
  jobDescription:'Java Spring Boot',language:'RUSSIAN',level:'JUNIOR',durationMinutes:15,secondsLeft:840};
const {text:question}=await post('/live/turn',context);
const hint=await post('/live/suggestion',{context,question,previous:null});
assert.match(hint.text,/[а-яё]/i);
assert.match(hint.text,/Java|Spring|Ollama|Tech Solutions|AI Interviewer|PostgreSQL|Astana/i);
assert.equal(hint.finished,false);
console.log('PASS: Russian suggestion contains a CV fact');

import { Page } from '../Layout';
import { Link } from '../router';

export function NotFoundPage() {
  return (
    <Page eyebrow="Ошибка 404" title="Такой страницы нет" lead="Возможно, ссылка устарела или в адресе опечатка.">
      <div className="actions">
        <Link className="button" to="/">На главную</Link>
      </div>
    </Page>
  );
}

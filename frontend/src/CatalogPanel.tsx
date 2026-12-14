import { useEffect, useState } from 'react';
import { specializations, technologies, type Technology } from './api';

export function CatalogPanel() {
  const [categories, setCategories] = useState<{ code: string; name: string }[]>([]);
  const [specialization, setSpecialization] = useState('');
  const [search, setSearch] = useState('');
  const [items, setItems] = useState<Technology[]>([]);
  const [loading, setLoading] = useState(true);
  const [catalogError, setCatalogError] = useState(false);
  const [searchError, setSearchError] = useState(false);

  useEffect(() => {
    const controller = new AbortController();
    specializations(controller.signal).then((result) => { if (!controller.signal.aborted) setCategories(result); }).catch(() => {
      if (!controller.signal.aborted) setCatalogError(true);
    });
    return () => controller.abort();
  }, []);

  useEffect(() => {
    const controller = new AbortController();
    setLoading(true);
    setSearchError(false);
    technologies(specialization, search, controller.signal).then((result) => { if (!controller.signal.aborted) setItems(result.items); }).catch(() => {
      if (!controller.signal.aborted) setSearchError(true);
    }).finally(() => {
      if (!controller.signal.aborted) setLoading(false);
    });
    return () => controller.abort();
  }, [specialization, search]);

  return (
    <section aria-labelledby="catalog-heading">
      <h2 id="catalog-heading">Каталог технологий</h2>
      <label>Специализация
        <select value={specialization} onChange={(event) => setSpecialization(event.target.value)}>
          <option value="">Все специализации</option>
          {categories.map((category) => <option key={category.code} value={category.code}>{category.name}</option>)}
        </select>
      </label>
      <label>Поиск
        <input type="search" value={search} maxLength={60} onChange={(event) => setSearch(event.target.value)} />
      </label>
      {catalogError && <p role="alert">Список специализаций недоступен.</p>}
      {loading ? <p role="status">Загружаем технологии…</p>
        : searchError ? <p role="alert">Каталог недоступен.</p>
        : items.length === 0 ? <p>Технологии не найдены.</p>
        : <ul>{items.map((item) => <li key={item.id}>{item.name}</li>)}</ul>}
    </section>
  );
}

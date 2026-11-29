import { useEffect, useState } from 'react';
import { authorizedRequest } from './api';

type Plan = {
  planCode: string; priceMinor: number; availability: 'AVAILABLE' | 'PLANNED' | 'DEMO';
  features: { feature: string; limit: number }[];
};

export function PricingPanel() {
  const [open, setOpen] = useState(location.pathname === '/pricing');
  const [plans, setPlans] = useState<Plan[]>();
  const [failed, setFailed] = useState(false);
  useEffect(() => {
    if (!open) return;
    const controller = new AbortController();
    setFailed(false);
    fetch('/api/v1/plans', { signal: controller.signal }).then(async (response) => {
      if (!response.ok) throw new Error('Plans unavailable');
      const result: Plan[] = await response.json();
      if (!controller.signal.aborted) setPlans(result);
    }).catch(() => { if (!controller.signal.aborted) setFailed(true); });
    return () => controller.abort();
  }, [open]);

  return <section aria-labelledby="pricing-heading">
    <h2 id="pricing-heading">Тарифы</h2>
    <button type="button" onClick={() => setOpen(!open)} aria-expanded={open}>{open ? 'Свернуть' : 'Показать тарифы'}</button>
    {open && (failed ? <p role="alert">Тарифы недоступны.</p> : !plans ? <p role="status">Загружаем тарифы…</p>
      : <ul>{plans.map((plan) => <li key={plan.planCode}>
        {plan.planCode} · {(plan.priceMinor / 100).toLocaleString('ru-RU')} ₸ в месяц · {' '}
        {plan.availability === 'AVAILABLE' ? 'Доступно' : 'Планируется'} · сессий: {plan.features[0]?.limit}
      </li>)}</ul>)}
  </section>;
}

export function PracticeEntitlement({ revision }: { revision: string }) {
  const [usage, setUsage] = useState<{ windowEnd: string; features: { used: number; limit: number }[] }>();
  useEffect(() => {
    const controller = new AbortController();
    authorizedRequest<NonNullable<typeof usage>>('/me/entitlements', { signal: controller.signal })
      .then((result) => { if (!controller.signal.aborted) setUsage(result); })
      .catch(() => { if (!controller.signal.aborted) setUsage(undefined); });
    return () => controller.abort();
  }, [revision]);
  if (!usage) return null;
  const feature = usage.features[0];
  return <p>Free · использовано {feature.used} из {feature.limit} · обновление {new Intl.DateTimeFormat('ru-RU', {
    day: 'numeric', month: 'long', timeZone: 'Asia/Almaty',
  }).format(new Date(usage.windowEnd))}</p>;
}

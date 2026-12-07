import { useEffect, useState } from 'react';
import { authorizedRequest } from './api';

type Plan = {
  planCode: string; priceMinor: number; availability: 'AVAILABLE' | 'PLANNED' | 'DEMO';
  features: { feature: string; limit: number }[];
};

export function PricingPanel() {
  const [plans, setPlans] = useState<Plan[]>();
  const [failed, setFailed] = useState(false);
  useEffect(() => {
    const controller = new AbortController();
    setFailed(false);
    fetch('/api/v1/plans', { signal: controller.signal }).then(async (response) => {
      if (!response.ok) throw new Error('Plans unavailable');
      const result: Plan[] = await response.json();
      if (!controller.signal.aborted) setPlans(result);
    }).catch(() => { if (!controller.signal.aborted) setFailed(true); });
    return () => controller.abort();
  }, []);

  return <section aria-labelledby="pricing-heading">
    <h2 id="pricing-heading">Планы</h2>
    {failed ? <p role="alert">Тарифы недоступны.</p> : !plans ? <p role="status">Загружаем тарифы…</p>
      : <ol className="plans">{plans.map((plan) => <li key={plan.planCode} data-available={plan.availability === 'AVAILABLE'}>
        <span className="plan-name">{plan.planCode}</span>
        <span className="plan-price">{(plan.priceMinor / 100).toLocaleString('ru-RU')} ₸<small> / месяц</small></span>
        <span className="plan-meta">
          <span className={plan.availability === 'AVAILABLE' ? 'badge badge-success' : 'badge'}>
            {plan.availability === 'AVAILABLE' ? 'Доступно' : 'Планируется'}
          </span>
          <span>Сессий: {plan.features[0]?.limit ?? '—'}</span>
        </span>
      </li>)}</ol>}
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
  return <p className="meta">Free · использовано {feature.used} из {feature.limit} · обновление {new Intl.DateTimeFormat('ru-RU', {
    day: 'numeric', month: 'long', timeZone: 'Asia/Almaty',
  }).format(new Date(usage.windowEnd))}</p>;
}

import { useEffect, useSyncExternalStore, type AnchorHTMLAttributes, type MouseEvent } from 'react';

// Minimal client-side router built on the History API.
// `key` changes on every real navigation, so a page can be remounted with a fresh state.
export type Route = { path: string; key: number };

let route: Route = { path: window.location.pathname, key: 0 };
let leaveMessage: string | undefined;
const listeners = new Set<() => void>();

function publish(next: Route) {
  route = next;
  listeners.forEach((listener) => listener());
}

function subscribe(listener: () => void) {
  listeners.add(listener);
  return () => { listeners.delete(listener); };
}

window.addEventListener('popstate', () => publish({ path: window.location.pathname, key: route.key + 1 }));

/** Confirms leaving a page that registered useLeaveGuard. */
export function canLeave() {
  if (leaveMessage && !window.confirm(leaveMessage)) return false;
  leaveMessage = undefined;
  return true;
}

/** Opens another page. Returns false when the user stayed on the current page. */
export function navigate(to: string, options: { replace?: boolean } = {}) {
  if (!canLeave()) return false;
  if (options.replace) window.history.replaceState(null, '', to);
  else window.history.pushState(null, '', to);
  publish({ path: window.location.pathname, key: route.key + 1 });
  window.scrollTo({ top: 0 });
  return true;
}

/** Changes the address of the current page without remounting it. */
export function replacePath(to: string) {
  window.history.replaceState(null, '', to);
  publish({ path: window.location.pathname, key: route.key });
}

export function useRoute() {
  return useSyncExternalStore(subscribe, () => route);
}

/** Asks for confirmation before in-app navigation while `message` is set (e.g. an unsent draft). */
export function useLeaveGuard(message: string | undefined) {
  useEffect(() => {
    if (!message) return;
    leaveMessage = message;
    return () => { if (leaveMessage === message) leaveMessage = undefined; };
  }, [message]);
}

type LinkProps = AnchorHTMLAttributes<HTMLAnchorElement> & { to: string };

export function Link({ to, onClick, ...props }: LinkProps) {
  function open(event: MouseEvent<HTMLAnchorElement>) {
    onClick?.(event);
    const newTab = event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey;
    if (event.defaultPrevented || newTab) return;
    event.preventDefault();
    navigate(to);
  }
  const { path } = useRoute();
  const current = path === to ? 'page' : undefined;
  return <a href={to} aria-current={current} {...props} onClick={open} />;
}

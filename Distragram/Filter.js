// Injected at document start in WKContentWorld.defaultClient, main frame only.
(() => {
  if (location.protocol !== 'https:' || !rules.hosts.includes(location.hostname)) return;
  const send = (action, code = '') => window.webkit.messageHandlers.focus.postMessage({action, code});
  const classify = url => {
    let path;
    try { path = decodeURIComponent(url.pathname); } catch { return {kind:'blocked'}; }
    if (/[\\%]/.test(path)) return {kind:'blocked'};
    const parts = path.split('/').filter(Boolean);
    if (parts[0]?.toLowerCase() === 'explore') return {kind:'blocked'};
    const index = rules.reelWords.includes(parts[0]?.toLowerCase()) ? 0 : 1;
    if (!rules.reelWords.includes(parts[index]?.toLowerCase())) return {kind:'social'};
    if (index === 1 && parts.length === 2) return {kind:'social'};
    const code = parts[index + 1];
    return parts.length === index + 2 && /^[A-Za-z0-9_-]+$/.test(code) &&
      !rules.collections.includes(code.toLowerCase()) ? {kind:'reel', code} : {kind:'blocked'};
  };
  const fromLink = anchor => {
    try {
      const u = new URL(anchor.href, location.href);
      if (u.protocol === 'https:' && !u.username && !u.password && !u.port && rules.hosts.includes(u.hostname)) return classify(u);
    } catch {}
    return {kind:'social'};
  };
  if (typeof selectedCode === 'string') {
    // This WebView has no page interaction or accessibility until its private player is ready.
    // The native view cancels navigation to anything except this shortcode.
    let delivered = false, queued = false;
    document.addEventListener('play', event => event.target.pause?.(), true);
    const bind = () => {
      queued = false;
      if (classify(location).code !== selectedCode) { send('unavailable'); return; }
      if (delivered) return;
      // Require a permalink on the media's own article, or matching Open Graph identity and video URL.
      // Never take the first video in a scrolling list.
      const meta = property => document.querySelector('meta[property="' + property + '"]')?.content;
      const articles = [...document.querySelectorAll('article')].filter(article =>
        [...article.querySelectorAll('a[href]')].some(a => fromLink(a).code === selectedCode && a.querySelector('time')));
      let src;
      if (articles.length === 1) {
        const videos = articles[0].querySelectorAll('video');
        if (videos.length === 1) src = videos[0].currentSrc || videos[0].src;
      }
      if (!src || src.startsWith('blob:')) {
        try { if (fromLink({href:meta('og:url') || 'about:blank'}).code === selectedCode) src = meta('og:video:secure_url') || meta('og:video'); } catch {}
      }
      if (!src || !document.body) return;
      let u;
      try { u = new URL(src); } catch { return; }
      if (u.protocol !== 'https:' || u.username || u.password || u.port ||
          !rules.mediaDomains.some(d => u.hostname === d || u.hostname.endsWith('.' + d))) return;
      delivered = true;
      window.webkit.messageHandlers.focus.postMessage({action:'media', source:u.href});

    };
    // The resolver is deliberately covered. WebKit can throttle paint callbacks in covered views.
    const schedule = () => { if (!queued) { queued = true; setTimeout(bind, 20); } };
    new MutationObserver(schedule).observe(document, {subtree:true, childList:true, attributes:true, attributeFilter:['src','content','href']});
    document.addEventListener('loadedmetadata', schedule, true);
    schedule();
    return;
  }

  const route = () => classify(location);
  let lastSafe = route().kind === 'social' ? location.href : 'https://www.instagram.com/';
  let bounced = false;
  const check = () => {
    const r = route();
    if (r.kind === 'social') { lastSafe = location.href; bounced = false; return; }
    if (bounced) return;
    bounced = true;
    document.documentElement?.setAttribute('data-so-covered','');
    document.querySelectorAll('video').forEach(v => v.pause());
    if (r.kind === 'reel') send('open', r.code);
    location.replace(lastSafe);
  };
  document.addEventListener('click', event => {
    const a = event.target.closest?.('a[href]');
    if (!a) return;
    const r = fromLink(a);
    if (r.kind === 'social') return;
    event.preventDefault();
    event.stopImmediatePropagation();
    if (r.kind === 'reel') send('open', r.code);
    else if (/^\/explore\/?$/.test(new URL(a.href).pathname)) send('search');
  }, true);
  const css = document.createElement('style');
  css.textContent = '[data-so-hidden],a[href="/reels/"],a[href="/reels"],[data-so-covered] body{display:none!important}';
  let pending = false;
  function refresh() {
    pending = false;
    check();
    if (!document.documentElement || route().kind !== 'social') return;
    if (!css.isConnected) document.documentElement.append(css);
    const home = location.pathname === '/';
    for (const article of document.querySelectorAll('article')) {
      // An exact recommendation label in a header. Captions and message text are never inspected.
      const hidden = home && [...article.querySelectorAll('header span,header [aria-label]')].some(n =>
        rules.suggestions.includes(n.getAttribute('aria-label') || (n.childElementCount ? '' : n.textContent.trim())));
      article.toggleAttribute('data-so-hidden', hidden);
    }
    // A Reel can open as a dialog without changing the DM URL. Conceal recognizable
    // Reel viewers and let the user open the indexed item in the separate player.
    const dialogs = new Set(document.querySelectorAll('[role="dialog"],[aria-modal="true"]'));
    if (!location.pathname.startsWith('/stories/')) {
      // Some mobile DM viewers have neither a dialog role nor a new URL.
      for (const video of document.querySelectorAll('video')) {
        const rect = video.getBoundingClientRect();
        if (rect.height < innerHeight * .8 || rect.width < innerWidth * .7) continue;
        for (let el = video.parentElement; el && el !== document.body; el = el.parentElement) {
          const style = getComputedStyle(el);
          if (style.scrollSnapType.startsWith('y') ||
              (style.position === 'fixed' && el.querySelector('a[href*="/reel"]'))) {
            dialogs.add(el); break;
          }
        }
      }
    }
    for (const dialog of dialogs) {
      const reelLabel = /^(reel|reels|reel viewer|suggested reels)$/i.test(dialog.getAttribute('aria-label') || '');
      const links = [...dialog.querySelectorAll('a[href]')].map(fromLink).filter(r => r.kind === 'reel');
      const viewer = !!dialog.querySelector('video') && (reelLabel ||
        (!location.pathname.startsWith('/stories/') && (getComputedStyle(dialog).scrollSnapType.startsWith('y') ||
          (links.length && [...dialog.querySelectorAll('video')].some(v => v.getBoundingClientRect().height >= innerHeight * .7)))));
      if (viewer && !dialog.hasAttribute('data-so-hidden')) {
        dialog.setAttribute('data-so-hidden','');
        dialog.querySelectorAll('video').forEach(v => v.pause());
        if (links.length && links.every(r => r.code === links[0].code)) send('overlayOpen', links[0].code);
        else send('overlay');
      }
    }
  }
  document.addEventListener('play', event => {
    if (event.target.closest?.('[data-so-hidden]') || route().kind !== 'social') event.target.pause?.();
  }, true);
  function schedule() { if (!pending) { pending = true; requestAnimationFrame(refresh); } }
  new MutationObserver(schedule).observe(document,{childList:true,subtree:true,characterData:true,attributes:true,attributeFilter:['href','aria-label','role']});
  addEventListener('popstate', check);
  addEventListener('pageshow', schedule);
  // Native URL observation covers pushState/replaceState even without DOM mutations.
  globalThis.socialOnlyCheck = check;
  schedule();
})();

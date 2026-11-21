// Injected at document start in WKContentWorld.defaultClient, main frame only.
(() => {
  if (location.protocol !== 'https:' || !rules.hosts.includes(location.hostname)) return;
  const send = (action, code = '') => window.webkit.messageHandlers.focus.postMessage({action, code});
  const classify = url => {
    let path;
    try { path = decodeURIComponent(url.pathname); } catch { return {kind:'blocked'}; }
    if (/[\\%]/.test(path)) return {kind:'blocked'};
    const parts = path.split('/').filter(Boolean);
    if (parts.join('/') === 'explore/search') return {kind:'social'};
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
  // Keep the original WebKit media element attached. MediaSource blob URLs often
  // cannot be replayed in a second document. A manual popover puts this video
  // above Instagram's overlay, leaving the stream and its decoder in place.
  let lockedVideo, lockedSource, interrupted = false;
  const sourceOf = v => v.currentSrc || v.getAttribute('src') || v.querySelector('source')?.src;
  const centered = scope => {
    const candidates = [...scope.querySelectorAll('video')].filter(v => {
      const r = v.getBoundingClientRect();
      return r.width >= innerWidth * .5 && r.left <= innerWidth / 2 && r.right >= innerWidth / 2 &&
        r.top <= innerHeight / 2 && r.bottom >= innerHeight / 2;
    });
    return candidates.length === 1 ? candidates[0] : null;
  };
  function verifyLock() {
    if (!lockedVideo || interrupted) return;
    if (!lockedVideo.isConnected || sourceOf(lockedVideo) !== lockedSource ||
        !lockedVideo.matches(':popover-open')) {
      interrupted = true;
      lockedVideo.pause();
      document.documentElement.setAttribute('data-so-interrupted','');
      send('changed');
    }
  }
  function lockVideo(video) {
    if (lockedVideo || !video || !sourceOf(video) || typeof video.showPopover !== 'function') return false;
    const style = document.createElement('style');
    style.textContent = 'video[data-so-player]:popover-open{position:fixed!important;inset:0!important;margin:0!important;width:100vw!important;height:100dvh!important;max-width:none!important;max-height:none!important;object-fit:contain!important;background:black!important;padding:0!important;border:0!important;touch-action:none!important}video[data-so-player]::backdrop{background:black!important}html[data-so-interrupted] body,html[data-so-interrupted] video{visibility:hidden!important}';
    document.documentElement.append(style);
    video.setAttribute('popover','manual');
    video.setAttribute('data-so-player','');
    try { video.showPopover(); } catch { return false; }
    lockedVideo = video;
    lockedSource = sourceOf(video);
    video.controls = true;
    video.loop = false;
    video.playsInline = true;
    document.querySelectorAll('video,audio').forEach(v => { if (v !== video) v.pause(); });
    send('inline');
    globalThis.bindReelTransport(video, () => { verifyLock(); return !interrupted && video === lockedVideo; });
    return true;
  }
  for (const type of ['touchmove','wheel','keydown']) {
    window.addEventListener(type,e => {
      if (!lockedVideo) return;
      if (type === 'keydown' && !['ArrowUp','ArrowDown','ArrowLeft','ArrowRight','PageDown','PageUp',' '].includes(e.key)) return;
      e.preventDefault(); e.stopImmediatePropagation();
    }, {capture:true,passive:false});
  }
  for (const type of ['click','touchstart','touchend','pointerup','pointerdown','ended']) {
    window.addEventListener(type,e => {
      if (!lockedVideo) return;
      if (type === 'ended' && e.target === lockedVideo) globalThis.reportReelTransport?.();
      e.stopImmediatePropagation();
      if (e.target !== lockedVideo) e.preventDefault();
    },true);
  }
  window.addEventListener('play',e => {
    if (!lockedVideo) return;
    verifyLock();
    if (e.target !== lockedVideo || interrupted) e.target.pause?.();
  },true);
  new MutationObserver(() => {
    verifyLock();
    if (lockedVideo?.loop) lockedVideo.loop = false;
  }).observe(document,{subtree:true,childList:true,attributes:true,attributeFilter:['src','loop','popover']});
  document.addEventListener('loadstart',verifyLock,true);
  if (typeof selectedCode === 'string') {
    // This WebView has no page interaction or accessibility until its private player is ready.
    // The native view cancels navigation to anything except this shortcode.
    let delivered = false, queued = false;
    document.addEventListener('play', event => { if (event.target !== lockedVideo) event.target.pause?.(); }, true);
    const bind = () => {
      queued = false;
      if (classify(location).code !== selectedCode) { send('unavailable'); return; }
      if (delivered || lockedVideo) return;
      const current = centered(document);
      if (current && lockVideo(current)) return;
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

  const composerPath = path => /^\/(?:create|stories\/(?:create|camera)|camera)(?:\/|$)/i.test(path);
  const composerDialog = el => {
    const modal = el.closest('[role="dialog"],[aria-modal="true"]') || el;
    return !!modal.querySelector('input[type="file"]') ||
      /^(?:create (?:new |a )?(?:post|story|reel)|edit (?:photo|video|post|story)|crop|add to (?:your )?story)$/i.test(modal.getAttribute('aria-label') || '');
  };
  const route = () => classify(location);
  let lastSafe = route().kind === 'social' ? location.href : 'https://www.instagram.com/';
  let bounced = false;
  const check = () => {
    const r = route();
    if (r.kind === 'social') {
      // Instagram can open a composer modal while rewriting the URL to '/'.
      // Only a positively identified Home tap should request a fresh document.
      lastSafe = location.href;
      bounced = false;
      return;
    }
    if (bounced) return;
    bounced = true;
    document.documentElement?.setAttribute('data-so-covered','');
    document.querySelectorAll('video').forEach(v => v.pause());
    if (r.kind === 'reel') send('open', r.code);
    location.replace(lastSafe);
  };
  // On the mobile Home header Instagram can draw a plus inside a 48pt
  // Home link. Identify that specific slot beside Notifications. The bottom
  // Home tab and the Instagram wordmark must retain their normal behavior.
  const isHeaderPlus = control => {
    if (location.pathname !== '/' || !control.querySelector('svg[aria-label="Home" i]')) return false;
    const r = control.getBoundingClientRect();
    if (!r.width || r.width > 64 || r.height > 64 || r.bottom <= 0 ||
        r.top > 60 || r.left < innerWidth / 2) return false;
    for (let row = control.parentElement; row && row !== document.body; row = row.parentElement) {
      if (row.getBoundingClientRect().height > 100) break;
      for (const icon of row.querySelectorAll('svg[aria-label*="notification" i],a[aria-label*="notification" i]')) {
        const heart = icon.getBoundingClientRect();
        if (heart.width && heart.left >= r.right - 2 && heart.left - r.right < 64 &&
            Math.abs((heart.top + heart.bottom - r.top - r.bottom) / 2) < 16) return true;
      }
    }
    return false;
  };
  document.addEventListener('click', event => {
    const target = event.target;
    const a = target.closest?.('a[href]');
    const control = target.closest?.('a[href],button,[role="button"],[role="tab"]');
    if (control) {
      const label = control.getAttribute('aria-label') || control.querySelector('svg[aria-label],img[alt]')?.getAttribute('aria-label') ||
        control.querySelector('img[alt]')?.alt || control.querySelector('svg title')?.textContent || control.textContent;
      const isHome = label?.trim().toLowerCase() === 'home';
      const url = control === a ? new URL(a.href,location.href) : null;
      const rootLink = url && url.origin === location.origin && url.pathname === '/' &&
        (!url.search || url.searchParams.get('variant') === 'following') && !url.hash;
      const homeButton = !url && control.closest('nav,[role="navigation"],[role="tablist"],[data-so-tabrow]');
      if (isHome && (rootLink || homeButton)) {
        event.preventDefault();
        event.stopImmediatePropagation();
        send(rootLink && isHeaderPlus(control) ? 'createPost' : 'home');
        return;
      }
    }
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
  const isSearch = () => /^\/explore\/search\/?$/.test(location.pathname);
  const profilePath = /^\/[a-zA-Z0-9._]{1,30}\/?$/;
  const reserved = new Set(['explore','reels','reel','p','direct','accounts','stories','notifications','about','legal','developer','create','ai','meta_ai','search','challenge','directory','threads','web','tv']);
  css.textContent += `
    html[data-so-search] body * {visibility:hidden!important}
    html[data-so-search] input[data-so-query],html[data-so-search] [data-so-account],html[data-so-search] [data-so-account] * {visibility:visible!important}
    html[data-so-search] a:not([data-so-account]) {pointer-events:none!important}
    html[data-so-search] a:has(video),html[data-so-search] a[href*="/reel/"],html[data-so-search] a[href*="/p/"],html[data-so-search] a[href^="/explore/tags/"] {display:none!important}
    [data-so-waiting] {opacity:0!important}
    [data-so-tabrow] {display:flex!important;justify-content:space-evenly!important;gap:0!important}
    [data-so-tabrow] > [data-so-slot] {flex:1 1 0!important;min-width:0!important;display:flex!important;justify-content:center!important}
    [data-so-tabrow] > [data-so-reel-slot] {display:none!important}
  `;
  function updateSearch() {
    document.documentElement.toggleAttribute('data-so-search',isSearch());
    if (!isSearch()) return;
    const field = document.querySelector('input[type="search"],input[role="searchbox"],input[placeholder*="search" i],input[aria-label*="search" i],main input[type="text"]');
    field?.setAttribute('data-so-query','');
    for (const a of document.querySelectorAll('a[href]')) {
      const u = new URL(a.href,location.href);
      const account = field?.value.trim() && rules.hosts.includes(u.hostname) && profilePath.test(u.pathname) &&
        !reserved.has(u.pathname.split('/')[1].toLowerCase()) && !a.querySelector('video') &&
        !!a.textContent.trim();
      a.toggleAttribute('data-so-account',!!account);
    }
  }
  function alignTabs() {
    for (const reel of document.querySelectorAll('a[href="/reels/"],a[href="/reels"]')) {
      for (let slot = reel; slot.parentElement && slot.parentElement !== document.body; slot = slot.parentElement) {
        const row = slot.parentElement;
        if (!row.querySelector('a[href="/"]') || !row.querySelector('a[href="/explore/"],a[href="/explore"],a[href^="/direct/inbox"]')) continue;
        const slots = [...row.children].filter(el => el.matches('a,button,[role=button]') || el.querySelector('a,button,[role=button]'));
        if (slots.length >= 3 && slots.length <= 7 && slots.every(el => el.querySelectorAll('a').length <= 1)) {
          row.setAttribute('data-so-tabrow','');
          slots.forEach(el => { el.toggleAttribute('data-so-slot',el !== slot); el.toggleAttribute('data-so-reel-slot',el === slot); });
        }
        break;
      }
    }
  }
  document.addEventListener('input', () => { if (isSearch()) updateSearch(); },true);
  const waiting = new WeakMap();
  let pending = false;
  const normalizeLabel = text => text.replace(/[\u200B-\u200D\uFEFF]/g,'').replace(/\s+/g,' ').trim().toLowerCase();
  const labels = values => new Set(values.map(normalizeLabel));
  const ads = labels(rules.sponsored), recommendations = labels(rules.suggestions), follow = labels(rules.followActions);
  const matchedHeader = new WeakMap();
  function unwantedPost(post, home) {
    // Prefer semantic headers. Some Instagram variants render the author row as
    // nested divs. For those require the label to sit above the post's main media.
    let mediaTop;
    const previous = matchedHeader.get(post);
    for (const el of post.querySelectorAll('header,span,button,[role="button"],[aria-label]')) {
      const aria = el.getAttribute('aria-label');
      if (!aria && el.childElementCount > 4) continue;
      const text = normalizeLabel(aria || el.textContent);
      if (!ads.has(text) && !recommendations.has(text) && !follow.has(text)) continue;
      if (mediaTop === undefined) {
        const media = [...post.querySelectorAll('video,img')].find(el => el.getBoundingClientRect().width > 160);
        mediaTop = media?.getBoundingClientRect().top ?? -Infinity;
      }
      const rect = el.getBoundingClientRect();
      const held = post.hasAttribute('data-so-hidden') && previous?.el === el && previous.text === text;
      const inHeader = held || !!el.closest('header') || (mediaTop !== undefined && rect.height > 0 && rect.bottom <= mediaTop + 2);
      if (!inHeader && el !== post) continue;
      if (ads.has(text) || (home && (recommendations.has(text) || (follow.has(text) && el.closest('button,[role="button"]'))))) {
        matchedHeader.set(post,{el,text});
        return true;
      }
    }
    return ads.has(normalizeLabel(post.getAttribute('aria-label') || ''));
  }
  function refresh() {
    pending = false;
    check();
    if (!document.documentElement || route().kind !== 'social') return;
    if (!css.isConnected) document.documentElement.append(css);
    updateSearch();
    alignTabs();
    const home = location.pathname === '/';
    const profile = profilePath.test(location.pathname) && !reserved.has(location.pathname.split('/')[1]?.toLowerCase());
    for (const article of document.querySelectorAll('article,[role="article"]')) {
      const hidden = (home || profile) && unwantedPost(article,home);
      article.toggleAttribute('data-so-hidden',hidden);
    }
    if (composerPath(location.pathname)) return;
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
      if (composerDialog(dialog)) continue;
      const reelLabel = /^(reel|reels|reel viewer|suggested reels)$/i.test(dialog.getAttribute('aria-label') || '');
      const links = [...dialog.querySelectorAll('a[href]')].map(fromLink).filter(r => r.kind === 'reel');
      const viewer = !!dialog.querySelector('video') && (reelLabel ||
        (!location.pathname.startsWith('/stories/') && (getComputedStyle(dialog).scrollSnapType.startsWith('y') ||
          (links.length && [...dialog.querySelectorAll('video')].some(v => v.getBoundingClientRect().height >= innerHeight * .7)))));
      if (viewer && !lockedVideo && !dialog.hasAttribute('data-so-hidden')) {
        const current = centered(dialog);
        if (current && lockVideo(current)) {
          dialog.removeAttribute('data-so-waiting');
          dialog.inert = false;
          return;
        }
        if (!waiting.has(dialog)) {
          waiting.set(dialog,performance.now());
          dialog.setAttribute('data-so-waiting','');
          dialog.inert = true;
          setTimeout(schedule, 3200);
        }
        if (performance.now() - waiting.get(dialog) < 3000) continue;
        dialog.removeAttribute('data-so-waiting');
        dialog.inert = false;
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
  new MutationObserver(schedule).observe(document,{childList:true,subtree:true,characterData:true,attributes:true,attributeFilter:['href','aria-label','role','src']});
  document.addEventListener('loadedmetadata',schedule,true);
  addEventListener('popstate', schedule);
  addEventListener('pageshow', schedule);
  // Native URL observation covers pushState/replaceState even without DOM mutations.
  globalThis.socialOnlyCheck = () => { check(); schedule(); };
  schedule();
})();

// Progressive motion, scroll choreography, and instant recipe search.
(() => {
  const root = document.documentElement;
  root.classList.add('motion-ready');
  const reduce = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const $ = (s, el = document) => el.querySelector(s);
  const $$ = (s, el = document) => [...el.querySelectorAll(s)];
  const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v));

  if (!reduce) {
    root.classList.add('js');
    requestAnimationFrame(() => requestAnimationFrame(() => root.classList.add('loaded')));
    setTimeout(() => root.classList.add('settled'), 2400);
  }

  // Reveal elements as they enter the viewport.
  const reveals = $$('[data-reveal]');
  if (reveals.length) {
    if (reduce || !('IntersectionObserver' in window)) {
      reveals.forEach(el => el.classList.add('in'));
    } else {
      const io = new IntersectionObserver(entries => {
        for (const e of entries) {
          if (e.isIntersecting) {
            e.target.classList.add('in');
            io.unobserve(e.target);
          }
        }
      }, { rootMargin: '0px 0px 40px 0px' });
      reveals.forEach(el => io.observe(el));
    }
  }

  // Animated count-up for hero facts.
  const counters = $$('[data-count]');
  if (counters.length && !reduce && 'IntersectionObserver' in window) {
    const countIO = new IntersectionObserver(entries => {
      for (const e of entries) {
        if (!e.isIntersecting) continue;
        countIO.unobserve(e.target);
        const end = +e.target.dataset.count;
        const t0 = performance.now();
        const dur = 1200;
        const tick = t => {
          const k = clamp((t - t0) / dur);
          const eased = 1 - Math.pow(1 - k, 4);
          e.target.textContent = String(Math.round(end * eased));
          if (k < 1) requestAnimationFrame(tick);
        };
        requestAnimationFrame(tick);
      }
    }, { threshold: 0.5 });
    counters.forEach(el => countIO.observe(el));
  }

  // Sticky "One Evening" story transitions.
  const evening = $('#your-bar');
  const moments = $$('.moment');
  if (evening && moments.length) {
    const tints = ['#F6F1E7', '#EEEBDD', '#EFE8EC', '#F1E6D8'];
    const setStep = i => {
      evening.dataset.step = String(i);
      evening.style.setProperty('--bg', tints[i] || tints[0]);
      moments.forEach((m, j) => m.classList.toggle('active', i === j));
    };
    setStep(0);
    if ('IntersectionObserver' in window) {
      const stepIO = new IntersectionObserver(entries => {
        for (const e of entries) {
          if (e.isIntersecting) setStep(+e.target.dataset.step);
        }
      }, { rootMargin: '-42% 0px -42% 0px' });
      moments.forEach(m => stepIO.observe(m));
    }
  }

  // Scroll-linked navbar glass/night state & subtle parallax.
  const nav = $('#nav');
  const stage = $('#stage');
  const scene = $('.stage-scene');
  const menuTable = $('#menu-table');
  const menuCard = $('#menu-card');
  const tablet = $('#tablet');
  const night = $('#download');

  const progress = (el, start = 1, end = 0) => {
    const r = el.getBoundingClientRect();
    const vh = innerHeight || 800;
    return clamp((vh * start - r.top) / (vh * (start - end)));
  };

  let ticking = false;
  const onScroll = () => {
    ticking = false;
    const y = scrollY;
    const vh = innerHeight || 800;
    if (nav) {
      nav.classList.toggle('scrolled', y > 20);
      if (night) nav.classList.toggle('dark', night.getBoundingClientRect().top < 64);
    }
    if (reduce) return;
    if (stage && scene) {
      const sp = clamp(y / (vh * 0.55));
      stage.style.setProperty('--p', sp.toFixed(3));
      const gutter = parseFloat(getComputedStyle(root).getPropertyValue('--gutter')) || 64;
      if (innerWidth > 860) {
        scene.style.setProperty('--inset', `${(gutter * (1 - sp)).toFixed(1)}px`);
        scene.style.setProperty('--r', `${(32 * (1 - sp)).toFixed(1)}px`);
      } else {
        scene.style.setProperty('--inset', '0px');
        scene.style.setProperty('--r', '0px');
      }
    }
    if (menuTable) menuTable.style.setProperty('--p', progress(menuTable, 1, 0.25).toFixed(3));
    if (tablet) tablet.style.setProperty('--p', progress(tablet, 1, 0.3).toFixed(3));
  };

  addEventListener('scroll', () => {
    if (!ticking) {
      ticking = true;
      requestAnimationFrame(onScroll);
    }
  }, { passive: true });
  addEventListener('resize', onScroll, { passive: true });
  onScroll();

  // Desktop pointer 3D tilt + specular sheen on the exported watercolor menu.
  if (menuTable && menuCard && !reduce && matchMedia('(hover: hover) and (pointer: fine)').matches) {
    menuTable.addEventListener('pointermove', e => {
      const r = menuCard.getBoundingClientRect();
      const x = clamp((e.clientX - r.left) / r.width, -0.2, 1.2) - 0.5;
      const y = clamp((e.clientY - r.top) / r.height, -0.2, 1.2) - 0.5;
      menuCard.style.setProperty('--ry', `${(x * 10).toFixed(2)}deg`);
      menuCard.style.setProperty('--rx', `${(-y * 8).toFixed(2)}deg`);
      menuCard.style.setProperty('--shine', `${(50 - x * 120).toFixed(1)}%`);
    });
    menuTable.addEventListener('pointerleave', () => {
      menuCard.style.setProperty('--rx', '0deg');
      menuCard.style.setProperty('--ry', '0deg');
      menuCard.style.setProperty('--shine', '100%');
    });
  }

  // QR popover (desktop) + click-outside / Escape dismiss for popovers and language menu.
  const qrPop = $('.qr-pop');
  const qrBtn = qrPop && $('.qr-trigger', qrPop);
  if (qrBtn) {
    qrBtn.addEventListener('click', e => {
      e.stopPropagation();
      const open = qrPop.classList.toggle('open');
      qrBtn.setAttribute('aria-expanded', String(open));
    });
  }

  const langMenu = $('.language-menu');
  document.addEventListener('click', e => {
    if (qrPop && qrPop.classList.contains('open') && !qrPop.contains(e.target)) {
      qrPop.classList.remove('open');
      qrBtn?.setAttribute('aria-expanded', 'false');
    }
    if (langMenu && langMenu.open && !langMenu.contains(e.target)) {
      langMenu.open = false;
    }
  });

  addEventListener('keydown', e => {
    if (e.key !== 'Escape') return;
    if (qrPop?.classList.contains('open')) {
      qrPop.classList.remove('open');
      qrBtn?.setAttribute('aria-expanded', 'false');
    }
    if (langMenu?.open) langMenu.open = false;
  });

  // Live recipe directory search + `/` shortcut.
  const search = $('#recipe-search');
  const directory = $('#all-drinks');
  if (search && directory) {
    const groups = $$('details', directory);
    const menu = $('#menu');
    const rows = groups.map(group => ({
      group, count: $('.dir-count', group),
      entries: $$('.directory-list li', group).map(row => [row, row.dataset.q.toLowerCase()])
    }));
    $('.shelf-zero')?.addEventListener('click', () => { $('#zero-proof').open = true; });
    const filter = () => {
      const q = search.value.trim().toLowerCase();
      menu.classList.toggle('searching', Boolean(q));
      for (const {group, count, entries} of rows) {
        if (q) group.open = true;
        let visible = 0;
        for (const [row, text] of entries) {
          const hit = text.includes(q);
          if (row.hidden !== !hit) row.hidden = !hit;
          if (hit) visible++;
        }
        count.textContent = String(visible);
      }
    };
    search.addEventListener('input', filter);
    search.addEventListener('focus', () => {
      if (search.value.trim()) filter();
    });
    addEventListener('keydown', e => {
      if (!e.metaKey && !e.ctrlKey && !e.altKey && e.key === '/' && !['INPUT', 'TEXTAREA'].includes(document.activeElement?.tagName)) {
        e.preventDefault();
        search.focus();
        search.scrollIntoView({ behavior: reduce ? 'auto' : 'smooth', block: 'center' });
      } else if (e.key === 'Escape') {
        if (document.activeElement === search && search.value) {
          search.value = '';
          filter();
        }
      }
    });
  }
})();

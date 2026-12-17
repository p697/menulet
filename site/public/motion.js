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

  // Scroll-linked navbar glass/night state & subtle parallax.
  const nav = $('#nav');
  const menuTable = $('#menu-table');
  const menuCard = $('#menu-card');
  const tablet = $('#tablet');
  const night = $('#download');
  const coast = $('.coast');
  const scene = $('.coast-scene');
  const motion = matchMedia('(prefers-reduced-motion: no-preference)');
  if (scene && coast) {
    if ('IntersectionObserver' in window) {
      const observer = new IntersectionObserver(([entry]) => {
        coast.classList.toggle('is-away', !entry.isIntersecting);
      });
      observer.observe(coast);
    }
    const hero = coast.closest('.hero');
    // Move the painting and its reflections as one plane. Touch scroll remains native.
    hero.addEventListener('pointermove', event => {
      if (event.pointerType !== 'mouse' || !motion.matches) return;
      const box = hero.getBoundingClientRect();
      scene.style.setProperty('--dx', (0.5 - (event.clientX - box.left) / box.width) * 18 + 'px');
      scene.style.setProperty('--dy', (0.5 - (event.clientY - box.top) / box.height) * 10 + 'px');
    }, { passive: true });
    hero.addEventListener('pointerleave', () => {
      scene.style.removeProperty('--dx');
      scene.style.removeProperty('--dy');
    });
  }

  const progress = (el, start = 1, end = 0) => {
    const r = el.getBoundingClientRect();
    const vh = innerHeight || 800;
    return clamp((vh * start - r.top) / (vh * (start - end)));
  };

  let ticking = false;
  const onScroll = () => {
    ticking = false;
    const y = scrollY;
    if (nav) {
      nav.classList.toggle('scrolled', y > 20);
      if (night) nav.classList.toggle('dark', night.getBoundingClientRect().top < 64);
    }
    if (reduce) return;
    if (scene && motion.matches && !coast.classList.contains('is-away')) {
      scene.style.setProperty('--drift', Math.min(y * .055, 26) + 'px');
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

  // Desktop pointer 3D tilt + specular sheen on the menu screen.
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

// Only the active pour gets a source, and only when the drawing comes into view.
(() => {
  const tasting = document.querySelector('.tasting');
  if (!tasting) return;
  const stage = tasting.querySelector('.pour-stage');
  const choices = [...tasting.querySelectorAll('.flight a')];
  const toggle = stage.querySelector('.pour-switch');
  const caption = toggle.querySelector('span');
  const intro = caption.textContent;
  const reduce = matchMedia('(prefers-reduced-motion: reduce)');
  const notes = tasting.querySelectorAll('.tasting-notes');
  const pours = [...stage.querySelectorAll('.pour')].map((art, i) => ({
    art, video: art.querySelector('video'), cues: [...art.querySelectorAll('[data-at]')],
    notes: notes[i], poster: art.querySelector('img')
  }));
  let active = 0;
  let visible = false;
  const saveData = navigator.connection?.saveData;
  let requested = !reduce.matches && !saveData && 'IntersectionObserver' in window;
  let timer;
  let attempt = 0;
  toggle.hidden = false;

  function intent(play) {
    requested = play;
    toggle.setAttribute('aria-label', play ? toggle.dataset.pause : toggle.dataset.play);
    toggle.classList.toggle('running', play);
  }

  function sync() {
    const { video, cues, notes } = pours[active];
    const ms = video.currentTime * 1000;
    const cue = cues.findLast(step => +step.dataset.at <= ms);
    const text = cue?.textContent || intro;
    if (caption.textContent !== text) caption.textContent = text;
    for (const row of notes.querySelectorAll('[data-pour]')) {
      row.classList.toggle('pouring', row.dataset.pour === cue?.dataset.key);
    }
    const progress = video.duration ? video.currentTime / video.duration : 0;
    toggle.style.setProperty('--p', progress.toFixed(4));
  }

  function advance() {
    clearTimeout(timer);
    timer = setTimeout(() => {
      if (pours[active].notes.contains(document.activeElement)) return intent(false);
      if (requested && visible && !document.hidden && !reduce.matches) select(active + 1, false);
    }, 2100);
  }

  function update() {
    clearTimeout(timer);
    const token = ++attempt;
    const { video, poster } = pours[active];
    if (!visible || document.hidden || !requested) {
      video.pause();
      return;
    }
    if (video.ended) return advance();
    if (!video.src || video.error) {
      video.src = video.dataset.src;
      poster.src = poster.dataset.start;
    }
    video.muted = true;
    intent(true);
    video.play().catch(() => {
      if (token !== attempt) return;
      poster.src = choices[active].querySelector('img').src;
      intent(false);
    });
  }

  function select(index, manual) {
    pours[active].video.pause();
    active = (index + pours.length) % pours.length;
    const { video, art, poster } = pours[active];
    art.classList.remove('drawing');
    // Keep the first painted frame visible while the decoder starts.
    poster.src = poster.dataset.start;
    if (video.readyState) video.currentTime = 0;
    pours.forEach(({ art, notes }, i) => {
      art.setAttribute('aria-hidden', i !== active);
      notes.setAttribute('aria-hidden', i !== active);
      choices[i].setAttribute('aria-pressed', i === active);
    });
    if (manual) intent(true);
    sync();
    update();
  }

  pours.forEach(({ video, art, poster }, i) => {
    if (requested) poster.src = poster.dataset.start;
    video.addEventListener('playing', () => {
      if (active !== i) return;
      art.classList.add('drawing');
      sync();
    });
    video.addEventListener('timeupdate', () => {
      if (active === i) sync();
    });
    video.addEventListener('ended', () => {
      if (active !== i) return;
      if (reduce.matches || saveData || !requested) intent(false);
      else advance();
    });
    video.addEventListener('error', () => {
      art.classList.remove('drawing');
      poster.src = choices[i].querySelector('img').src;
      if (active === i) {
        intent(false);
        caption.textContent = intro;
      }
    });
    const choice = choices[i];
    choice.setAttribute('role', 'button');
    choice.removeAttribute('aria-current');
    choice.setAttribute('aria-pressed', i === active);
    choice.addEventListener('click', event => {
      event.preventDefault();
      select(i, true);
    });
    choice.addEventListener('keydown', event => {
      if (event.key === ' ') {
        event.preventDefault();
        select(i, true);
      }
    });
  });

  toggle.addEventListener('click', () => {
    const video = pours[active].video;
    if (!requested && video.ended) video.currentTime = 0;
    intent(!requested);
    update();
  });
  let start;
  stage.addEventListener('touchstart', event => {
    start = event.touches.length === 1 ? event.touches[0] : null;
  }, { passive: true });
  stage.addEventListener('touchend', event => {
    if (!start) return;
    const end = event.changedTouches[0];
    const dx = start.clientX - end.clientX;
    if (Math.abs(dx) > 45 && Math.abs(dx) > Math.abs(start.clientY - end.clientY) * 1.5) {
      select(active + Math.sign(dx) * (document.dir === 'rtl' ? -1 : 1), true);
    }
    start = null;
  }, { passive: true });
  reduce.addEventListener('change', () => {
    if (reduce.matches) { intent(false); update(); }
  });
  document.addEventListener('visibilitychange', update);
  if ('IntersectionObserver' in window) {
    const observer = new IntersectionObserver(([entry]) => {
      visible = entry.intersectionRatio >= .42;
      update();
    }, { threshold: [0, .42] });
    observer.observe(stage);
  } else {
    visible = true;
    intent(false);
  }
})();

/* =========================================================================
   EcoMaZ — Page de présentation : contacts centralisés, onglets des rôles,
   FAQ, apparitions au défilement, ombre de la navigation (01/12/2026)
   ========================================================================= */
(function(){
  const cfg = window.siteConfig || {};
  document.documentElement.classList.add('js');

  // Contacts : un seul endroit à modifier (site-config.js)
  const liens = {
    whatsapp: cfg.whatsappLien ? cfg.whatsappLien + (cfg.whatsappMessage ? '?text=' + encodeURIComponent(cfg.whatsappMessage) : '') : null,
    telephone: cfg.telephoneLien || null,
    email: cfg.email ? 'mailto:' + cfg.email : null,
  };
  document.querySelectorAll('[data-cfg-href]').forEach(a => {
    const url = liens[a.dataset.cfgHref];
    if(url){
      a.href = url;
      if(a.dataset.cfgHref === 'whatsapp'){ a.target = '_blank'; a.rel = 'noopener'; }
    }
  });
  document.querySelectorAll('[data-cfg]').forEach(el => {
    const v = cfg[el.dataset.cfg];
    if(v) el.textContent = v;
  });

  // Onglets « Pour qui ? » (clavier : flèches gauche / droite)
  const onglets = Array.from(document.querySelectorAll('.role-onglet'));
  function choisir(o, focus){
    onglets.forEach(x => {
      const actif = x === o;
      x.setAttribute('aria-selected', String(actif));
      x.tabIndex = actif ? 0 : -1;
      const p = document.getElementById(x.getAttribute('aria-controls'));
      if(p) p.hidden = !actif;
    });
    if(focus) o.focus();
    o.scrollIntoView({ block: 'nearest', inline: 'center', behavior: 'smooth' });
  }
  onglets.forEach((o, i) => {
    o.addEventListener('click', () => choisir(o));
    o.addEventListener('keydown', e => {
      if(e.key === 'ArrowRight' || e.key === 'ArrowLeft'){
        e.preventDefault();
        choisir(onglets[(i + (e.key === 'ArrowRight' ? 1 : onglets.length - 1)) % onglets.length], true);
      }
    });
  });

  // FAQ : une seule réponse ouverte à la fois
  const items = Array.from(document.querySelectorAll('.faq-item'));
  items.forEach(item => {
    const btn = item.querySelector('.faq-q');
    btn.addEventListener('click', () => {
      const ouvrir = btn.getAttribute('aria-expanded') !== 'true';
      items.forEach(autre => { autre.classList.remove('ouvert'); autre.querySelector('.faq-q').setAttribute('aria-expanded', 'false'); });
      if(ouvrir){ item.classList.add('ouvert'); btn.setAttribute('aria-expanded', 'true'); }
    });
  });

  // Apparitions au défilement
  const aReveler = document.querySelectorAll('.revele');
  if('IntersectionObserver' in window){
    const io = new IntersectionObserver(entrees => {
      entrees.forEach(e => { if(e.isIntersecting){ e.target.classList.add('vu'); io.unobserve(e.target); } });
    }, { rootMargin: '0px 0px -8% 0px', threshold: 0.12 });
    aReveler.forEach((el, i) => { el.style.transitionDelay = (i % 3) * 80 + 'ms'; io.observe(el); });
  } else {
    aReveler.forEach(el => el.classList.add('vu'));
  }

  // Navigation : ombre dès qu'on défile
  const nav = document.getElementById('nav');
  const ombre = () => nav && nav.classList.toggle('ombre', window.scrollY > 10);
  window.addEventListener('scroll', ombre, { passive: true });
  ombre();
})();

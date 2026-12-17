(() => {
  const toggle = document.querySelector('.menu-toggle');
  const menu = document.querySelector('#menu');
  const small = window.matchMedia('(max-width: 760px)');
  function setNav(open) {
    toggle.hidden = !small.matches;
    menu.hidden = small.matches && !open;
    toggle.setAttribute('aria-expanded', String(open));
    toggle.textContent = open ? 'Close' : 'Menu';
  }
  setNav(false);
  small.addEventListener('change', () => setNav(false));
  toggle.addEventListener('click', () => setNav(menu.hidden));
  document.addEventListener('keydown', event => {
    if (event.key === 'Escape' && small.matches && !menu.hidden) {
      setNav(false);
      toggle.focus();
    }
  });
  document.addEventListener('click', event => {
    if (!event.target.closest('nav') || event.target.closest('a')) setNav(false);
  });
  const switcher = document.querySelector('.switch');
  if (!switcher) return;
  const buttons = [...switcher.querySelectorAll('button')];
  function choose(current) {
    for (const button of buttons) {
      const active = button === current;
      button.setAttribute('aria-pressed', String(active));
      document.getElementById(button.dataset.result).hidden = !active;
    }
  }
  buttons.forEach(b => b.addEventListener('click', () => choose(b)));
  choose(buttons[0]);
  switcher.hidden = false;
})();

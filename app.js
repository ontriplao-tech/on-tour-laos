const tabs = [...document.querySelectorAll('.tab')];
let activeKind = 'Stays';

const feedback = document.getElementById('search-feedback');
const destination = document.getElementById('destination');
const checkin = document.getElementById('checkin');
const checkout = document.getElementById('checkout');
const form = document.getElementById('search-form');

// Prevent past travel dates and keep the return date after departure.
const today = new Date();
const localToday = new Date(today.getTime() - today.getTimezoneOffset() * 60000).toISOString().slice(0, 10);
checkin.min = localToday;
checkout.min = localToday;
checkin.addEventListener('change', () => {
  checkout.min = checkin.value || localToday;
  if (checkout.value && checkout.value < checkout.min) checkout.value = '';
});

tabs.forEach(tab => tab.addEventListener('click', () => {
  tabs.forEach(item => {
    item.classList.remove('active');
    item.setAttribute('aria-selected', 'false');
  });
  tab.classList.add('active');
  tab.setAttribute('aria-selected', 'true');
  activeKind = tab.dataset.kind;
  feedback.textContent = 'Search ' + activeKind.toLowerCase() + ' for your next journey.';
}));

form.addEventListener('submit', event => {
  event.preventDefault();
  const place = destination.value.trim();
  if (!place) {
    feedback.textContent = 'Please enter a destination to continue.';
    destination.focus();
    return;
  }
  if (!checkin.value || !checkout.value) {
    feedback.textContent = 'Please choose your travel dates to continue.';
    return;
  }
  if (checkout.value <= checkin.value) {
    feedback.textContent = 'Your return date must be after your departure date.';
    checkout.focus();
    return;
  }
  const travelers = document.getElementById('travelers').value;
  feedback.textContent = 'Your ' + activeKind.toLowerCase() + ' search for ' + place +
    ' (' + checkin.value + ' – ' + checkout.value + ', ' + travelers +
    ') is prepared. Live availability and secure booking are coming soon.';
});

document.getElementById('year').textContent = new Date().getFullYear();

const dialog = document.getElementById('account');
document.querySelectorAll('a[href="#account"]').forEach(link => link.addEventListener('click', event => {
  event.preventDefault();
  dialog.showModal();
}));
document.querySelector('.dialog-close').addEventListener('click', () => dialog.close());
dialog.addEventListener('click', event => {
  if (event.target === dialog) dialog.close();
});

document.querySelector('.menu-toggle').addEventListener('click', () => {
  const nav = document.querySelector('.desktop-nav');
  const expanded = document.querySelector('.menu-toggle').getAttribute('aria-expanded') === 'true';
  document.querySelector('.menu-toggle').setAttribute('aria-expanded', String(!expanded));
  nav.style.display = expanded ? '' : 'flex';
  if (!expanded) {
    nav.style.position = 'absolute';
    nav.style.top = '66px';
    nav.style.left = '0';
    nav.style.right = '0';
    nav.style.padding = '18px 24px';
    nav.style.background = '#fff';
    nav.style.flexDirection = 'column';
    nav.style.zIndex = '5';
    nav.style.boxShadow = '0 12px 20px #101f3a12';
  }
});

const RESOURCE_NAME = typeof GetParentResourceName === 'function'
    ? GetParentResourceName()
    : 'lama_stk';

const overlay = document.getElementById('stk-overlay');
const btnShare = document.getElementById('btn-share');
const btnClose = document.getElementById('btn-close');

function postNui(event, payload = {}) {
    fetch(`https://${RESOURCE_NAME}/${event}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify(payload)
    }).catch(() => {});
}

function closeUI() {
    overlay.classList.add('hidden');
    postNui('closeCard');
}

function openCard(data) {
    const card = data.card || {};
    const now = Number(data.serverTime || 0);

    if (data.accentColor) {
        document.documentElement.style.setProperty('--accent', data.accentColor);
    }

    document.getElementById('stk-serial').textContent = card.serial || '—';
    document.getElementById('stk-plate').textContent = card.plate || '—';
    document.getElementById('stk-name').textContent = card.vehicle_name || '—';
    document.getElementById('stk-type').textContent = card.vehicle_type || '—';
    document.getElementById('stk-color').textContent = card.vehicle_color || '—';
    document.getElementById('stk-workshop').textContent = card.workshop_label || '—';
    document.getElementById('stk-issued').textContent = card.issued_str || '—';
    document.getElementById('stk-expires').textContent = card.expires_str || '—';
    document.getElementById('stk-mechanic').textContent = card.mechanic_name || '—';
    document.getElementById('stk-note').textContent = card.note && card.note.trim() !== ''
        ? card.note
        : 'Bez poznámek mechanika.';

    // Dynamické razítko podle aktuálního času serveru a stavu
    const stampEl = document.getElementById('stk-stamp');
    stampEl.className = 'stamp';

    if (card.status === 'revoked') {
        stampEl.classList.add('revoked');
        stampEl.textContent = 'ZABAVENO';
    } else if (now > 0 && card.expires_at && now > Number(card.expires_at)) {
        stampEl.classList.add('expired');
        stampEl.textContent = 'PROŠLÉ';
    } else if (card.result === 'conditional') {
        stampEl.classList.add('conditional');
        stampEl.textContent = 'PODMÍNĚNÉ';
    } else {
        stampEl.classList.add('valid');
        stampEl.textContent = 'PLATNÉ';
    }

    if (data.canShare) {
        btnShare.classList.remove('hidden');
    } else {
        btnShare.classList.add('hidden');
    }

    overlay.classList.remove('hidden');
}

btnClose.addEventListener('click', closeUI);

btnShare.addEventListener('click', () => {
    overlay.classList.add('hidden');
    postNui('shareCard');
});

window.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && !overlay.classList.contains('hidden')) {
        closeUI();
    }
});

window.addEventListener('message', (event) => {
    const data = event.data;
    if (!data || !data.action) return;
    if (data.action === 'openCard') {
        openCard(data);
    }
});

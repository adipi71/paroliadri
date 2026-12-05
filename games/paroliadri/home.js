// paroliadri - pagina iniziale: prima il nome, poi nuova partita o partita esistente
var API = '/cgi-bin/paroliadri/update-status.pl';
var USER_RE = /^[A-Za-z0-9_-]{1,20}$/;
// codice breve (KX4P) o vecchio formato delle partite gia' create
var MATCH_RE = /^([A-HJKMNP-Z2-9]{4}|\d{8}_\d{6}_[0-9a-f]{4})$/;
var COOKIE_DAYS = 30;

$(function () {
	// arrivo da un link condiviso senza nome: codice gia' compilato
	var m = new URLSearchParams(location.search).get('m');
	if (m) { $('#code').val(m); }

	$('#step-name').on('submit', function (e) {
		e.preventDefault();
		var u = String($('#user').val()).trim();
		if (!USER_RE.test(u)) {
			setError('nome: 1-20 caratteri tra lettere, cifre, _ e -');
			return;
		}
		setUser(u);
		if (m) {
			join(m);
		} else {
			show();
		}
	});

	$('#change').on('click', function (e) {
		e.preventDefault();
		setUser(null);
		show();
	});

	$('#join').on('submit', function (e) {
		e.preventDefault();
		join($('#code').val());
	});

	show();
});

function show() {
	var u = getUser();
	setError('');
	$('#step-name').toggle(!u);
	$('#step-game').toggle(!!u);
	$('#who').text(u || '');
	$('#newu').val(u || '');
	(u ? $('#code') : $('#user')).trigger('focus');
}

// Accetta il codice o il link della partita (...paroliadri.html?m=<codice>)
function parseCode(s) {
	s = String(s || '');
	var mm = s.match(/[?&]m=([^&#]+)/);
	if (mm) { s = decodeURIComponent(mm[1]); }
	s = s.replace(/\s+/g, '');
	return s.indexOf('_') >= 0 ? s.toLowerCase() : s.toUpperCase();
}

function join(raw) {
	var m = parseCode(raw);
	if (!MATCH_RE.test(m)) {
		setError('codice non valido');
		show();
		return;
	}
	$.ajax({
		url: API,
		method: 'POST',
		data: { action: 'adduser', m: m, u: getUser() },
		dataType: 'json'
	}).done(function (h) {
		if (h.error) {
			setError(h.error);
			show();
		} else {
			location.href = 'paroliadri.html?m=' + encodeURIComponent(m);
		}
	}).fail(function () {
		setError('errore di comunicazione con il server');
	});
}

//------------------------------------------ utente (cookie condiviso con il server)

function getUser() {
	var parts = ('; ' + document.cookie).split('; user=');
	var u = parts.length === 2 ? decodeURIComponent(parts.pop().split(';').shift()) : '';
	return USER_RE.test(u) ? u : null;
}

function setUser(u) {
	document.cookie = 'user=' + (u || '') + '; path=/games/; SameSite=Lax; max-age=' +
		(u ? COOKIE_DAYS * 86400 : 0);
}

function setError(s) {
	$('#errore').text(s).css('visibility', s ? 'visible' : 'hidden');
}

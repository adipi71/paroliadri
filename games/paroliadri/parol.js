// paroliadri - client
var API = '/cgi-bin/paroliadri/update-status.pl';
var POLL_MS = 5000;

var game = {
	m: null,
	user: null,
	letters: '',        // lettere della griglia, per rilevare un restart
	gameover: false,
	registered: false,  // l'utente e' iscritto a questa partita
	joinTried: false,
	startT: null,       // inizio partita (ms, orologio server)
	clockOffset: 0,     // Date.now() - ora server
	pollTimer: null,
	path: []            // celle selezionate, es. ["11","22"]
};

// celle "rc" e loro vicine (8 direzioni)
var ADJ = {};
(function () {
	for (var r = 1; r <= 4; r++) {
		for (var c = 1; c <= 4; c++) {
			var n = [];
			for (var dr = -1; dr <= 1; dr++) {
				for (var dc = -1; dc <= 1; dc++) {
					var rr = r + dr, cc = c + dc;
					if ((dr || dc) && rr >= 1 && rr <= 4 && cc >= 1 && cc <= 4) {
						n.push('' + rr + cc);
					}
				}
			}
			ADJ['' + r + c] = n;
		}
	}
})();

$(function () {
	buildBoard();
	$('#restart').on('click', restart);
	$('#showall').on('click', showall);
	$('#logout').on('click', logout);

	// senza partita o senza nome si passa dalla pagina iniziale
	game.m = (new URLSearchParams(location.search).get('m') || '').trim();
	if (game.m.indexOf('_') < 0) { game.m = game.m.toUpperCase(); }
	if (!game.m) {
		location.replace('./');
		return;
	}
	game.user = getCookie('user');
	if (!game.user) {
		location.replace('./?m=' + encodeURIComponent(game.m));
		return;
	}
	$('.match').text(game.m).attr('href', location.href);
	$('.spanuser').text(game.user);
	$('#newu').val(game.user);

	setInterval(tickClock, 1000);
	poll();
});

// Esce come utente: dimentica il nome (cookie) e torna alla pagina iniziale.
// Il giocatore resta nella partita: rientrando con lo stesso nome ritrova il punteggio.
function logout() {
	clearTimeout(game.pollTimer);
	document.cookie = 'user=; path=/games/; SameSite=Lax; max-age=0';
	location.href = './';
}

function getCookie(name) {
	var parts = ('; ' + document.cookie).split('; ' + name + '=');
	if (parts.length === 2) {
		return decodeURIComponent(parts.pop().split(';').shift());
	}
	return null;
}

//------------------------------------------ server

function poll() {
	clearTimeout(game.pollTimer);
	$.ajax({
		url: API,
		data: { action: 'status', m: game.m, u: game.user || '' },
		dataType: 'json',
		cache: false
	}).done(function (h) {
		if (h.error) { setError(h.error); }
		if (h.status) { applyStatus(h.status); }
	}).always(function () {
		game.pollTimer = setTimeout(poll, POLL_MS);
	});
}

function post(action, extra, onOk) {
	return $.ajax({
		url: API,
		method: 'POST',
		data: $.extend({ action: action, m: game.m, u: game.user || '' }, extra),
		dataType: 'json'
	}).done(function (h) {
		if (h.error) {
			setError(h.error);
		} else if (onOk) {
			onOk(h);
		}
		if (h.status) { applyStatus(h.status); }
	}).fail(function () {
		setError('errore di comunicazione con il server');
	});
}

function applyStatus(h) {
	var str = Object.keys(h.letters).sort().map(function (k) { return h.letters[k]; }).join('');
	if (str !== game.letters) {
		game.letters = str;
		for (var k in h.letters) { $('#' + k).val(h.letters[k]); }
		resetSelection();
	}

	game.startT = h.t;
	game.clockOffset = Date.now() - h.now;

	var wasOver = game.gameover;
	game.gameover = !!h.gameover;
	if (game.gameover && !wasOver) { setError('GAME OVER!!'); }

	game.registered = h.rank.hasOwnProperty(game.user);
	// aperta da un link condiviso: iscrizione automatica (una sola volta)
	if (!game.registered && !game.gameover && !game.joinTried) {
		game.joinTried = true;
		post('adduser', {});
	}

	renderRank(h);
	$('#mine').val(h.mine.join(', '));
	tickClock();
}

function renderRank(h) {
	var names = Object.keys(h.rank).sort(function (a, b) { return h.rank[b] - h.rank[a]; });
	var lines = names.map(function (n) {
		var line = n + ': ' + h.rank[n];
		var words = h.words[n];
		if (words && words.length) {
			line += '(' + words.join('').length + ')  ' + words.join(',');
		}
		return line;
	});
	$('#rank').val(lines.join('\n'));
}

function tickClock() {
	if (game.startT === null || game.gameover) { return; }
	var s = Math.floor((Date.now() - game.clockOffset - game.startT) / 1000);
	$('.spantime').text(s);
}

//------------------------------------------ azioni

function addword(word) {
	if (word.length < 3) {
		setError('la parola deve essere di almeno 3 caratteri: ' + word);
		return;
	}
	post('update', { w: word }, function (h) { setOK(h.msg); });
}

function restart() {
	if (!confirm('Ricominciare la partita con una nuova griglia?')) { return; }
	post('restart', {}, function () { setOK('START !!'); });
}

function showall() {
	if (!confirm('Terminare la partita e mostrare tutte le parole?')) { return; }
	post('showall', {});
}

//------------------------------------------ griglia

function buildBoard() {
	var $t = $('#board');
	for (var r = 1; r <= 4; r++) {
		var $tr = $('<tr>');
		for (var c = 1; c <= 4; c++) {
			$('<td>').append(
				$('<input type="button" class="prl prl-normal ui-corner-all">')
					.attr('id', '' + r + c).val(' ')
			).appendTo($tr);
		}
		$t.append($tr);
	}
	$t.on('click', '.prl', function () { clickCell($(this)); });
}

function clickCell($e) {
	if (game.gameover) {
		setError('GAME OVER!!');
		return;
	}
	if (!game.registered) {
		setError('non sei iscritto a questa partita');
		return;
	}
	if ($e.hasClass('prl-select')) {
		// click su una lettera gia' scelta: invia la parola
		var word = currentWord();
		resetSelection();
		addword(word);
	} else if ($e.hasClass('prl-possible') || game.path.length === 0) {
		addCell($e);
	} else {
		setError('lettera non valida');
	}
}

function addCell($e) {
	var id = $e.attr('id');
	game.path.push(id);
	$e.removeClass('prl-normal prl-possible').addClass('prl-select');
	$('.prl-possible').removeClass('prl-possible').addClass('prl-normal');
	ADJ[id].forEach(function (n) {
		var $p = $('#' + n);
		if ($p.hasClass('prl-normal')) {
			$p.removeClass('prl-normal').addClass('prl-possible');
		}
	});
	$('#word').text(currentWord());
}

function currentWord() {
	return game.path.map(function (id) { return $('#' + id).val(); }).join('');
}

function resetSelection() {
	game.path = [];
	$('.prl').removeClass('prl-select prl-possible').addClass('prl-normal');
	$('#word').text('');
}

//------------------------------------------ feedback

var feedbackTimer = null;

function setError(s) {
	$('#errore').text(s);
	$('#a').removeClass('ok-green').addClass('no-black');
	clearFeedbackLater();
}

function setOK(s) {
	$('#errore').text(s || '');
	$('#a').addClass('ok-green').removeClass('no-black');
	clearFeedbackLater();
}

function clearFeedbackLater() {
	clearTimeout(feedbackTimer);
	feedbackTimer = setTimeout(function () {
		if (game.gameover) {
			$('#errore').text('GAME OVER!!');
			return;
		}
		$('#errore').text('');
		$('#a').removeClass('ok-green no-black');
	}, 2000);
}

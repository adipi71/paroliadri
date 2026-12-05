# paroliadri

Gioco di parole multigiocatore su una griglia 4×4: si compongono parole
italiane collegando lettere adiacenti (anche in diagonale), senza riusare
la stessa cella. Vince chi trova più parole.

Client in HTML + jQuery, server in Perl CGI. Lo stato delle partite è
salvato su file JSON.

## Struttura

La struttura rispecchia la document root del sito:

```
cgi-bin/
  paroliadri/
    Paroliadri.pm        logica condivisa (stato, validazione, dizionario)
    startgame.pl         crea una partita e reindirizza al gioco
    update-status.pl     API del gioco
  words.tgz              dizionario (da estrarre in cgi-bin/words)
  JSON-2.90/             modulo Perl JSON (pure-Perl)
games/
  paroliadri/
    paroliadri.html      pagina di gioco
    parol.js             client
    status/              stato delle partite (non accessibile via web)
```

## Installazione

1. Copiare `cgi-bin/` e `games/` nella document root.
2. Estrarre il dizionario:
   ```sh
   cd cgi-bin && tar xzf words.tgz    # crea cgi-bin/words/
   ```
3. Dipendenze Perl: `CGI` e `JSON`. `JSON` è incluso in `cgi-bin/JSON-2.90`
   (libreria pure-Perl, licenza Perl: Artistic/GPL) e ha la precedenza su un
   eventuale modulo JSON di sistema.
4. La cartella `games/paroliadri/status/` deve essere scrivibile dall'utente
   del web server.
5. Il file `games/paroliadri/status/.htaccess` impedisce di leggere lo stato
   direttamente (richiede `AllowOverride AuthConfig` o `All`). Verificare che
   `/games/paroliadri/status/<partita>/state.json` risponda 403.
6. jQuery è caricato da `/jq/jquery/jquery.min.js` (testato con 1.11.2).

Per iniziare una partita: `/cgi-bin/paroliadri/startgame.pl`. Il link della
pagina (`?m=<partita>`) va condiviso con gli altri giocatori.

## API

`/cgi-bin/paroliadri/update-status.pl`

| Azione    | Metodo | Parametri       | Effetto                                   |
|-----------|--------|-----------------|-------------------------------------------|
| `status`  | GET    | `m`, `u` opz.   | stato della partita                       |
| `adduser` | POST   | `m`, `u`        | entra nella partita (rientro senza reset) |
| `update`  | POST   | `m`, `u`, `w`   | invia una parola                          |
| `restart` | POST   | `m`, `u`        | nuova griglia, punteggi azzerati          |
| `showall` | POST   | `m`, `u`        | fine partita, mostra tutte le parole      |

Risposta: `{"status": {...}}` (più `msg` per una parola accettata) oppure
`{"error": "..."}`. Le parole degli altri giocatori compaiono in `status.words`
solo a partita finita.

## Limiti noti

- I nomi dei giocatori non sono autenticati.
- Le lettere sono casuali: la Q può comparire senza U e non è garantito che la
  griglia contenga parole.

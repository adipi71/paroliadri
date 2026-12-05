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
    startgame.pl         crea una partita (con il giocatore u) e reindirizza al gioco
    update-status.pl     API del gioco
  words.tgz              dizionario (da estrarre in cgi-bin/words)
  JSON-2.90/             modulo Perl JSON (pure-Perl)
games/
  paroliadri/
    index.html, home.js  pagina iniziale: nome, poi nuova partita o codice
    paroliadri.html      pagina di gioco
    parol.js             client
    status/              stato delle partite (non accessibile via web)
apache/
  paroliadri.conf        configurazione Apache per un sito dedicato
```

## Requisiti

- Apache 2.4 con il modulo CGI (`cgid` o `cgi`)
- Perl 5 con il modulo `CGI` (dalla versione 5.22 non fa più parte di Perl e
  va installato a parte)
- jQuery (testato con 1.11.2 e compatibile con 3.x), servito all'indirizzo
  `/jq/jquery/jquery.min.js`
- Il modulo Perl `JSON` è già incluso in `cgi-bin/JSON-2.90`. È una libreria
  pure-Perl con licenza Perl (Artistic/GPL) e ha la precedenza su un eventuale
  modulo `JSON` di sistema.

Gli script trovano i file in base a due regole, da rispettare in qualsiasi
installazione:

| Cosa                    | Dove deve stare                                          |
|-------------------------|----------------------------------------------------------|
| dizionario, `JSON-2.90` | `words/` e `JSON-2.90/` accanto alla cartella `cgi-bin/paroliadri/` |
| stato delle partite     | `<DOCUMENT_ROOT>/games/paroliadri/status/`, scrivibile da Apache |

## Installazione su un server Apache (Debian/Ubuntu)

I comandi seguenti installano il gioco come **sito dedicato** sulla porta 8080,
in `/var/www/paroliadri`. Lo script [`install.sh`](install.sh) esegue tutti
questi passi, compresa la verifica finale:

```sh
sudo ./install.sh                       # oppure: --dir DIR --port PORTA --update
```

Per aggiungerlo a un sito che esiste già, vedi
[Installazione in un sito esistente](#installazione-in-un-sito-esistente).

### 1. Pacchetti

```sh
sudo apt update
sudo apt install apache2 libcgi-pm-perl libjs-jquery git
sudo a2enmod cgid
```

`libcgi-pm-perl` fornisce il modulo Perl `CGI`. `libjs-jquery` installa jQuery
in `/usr/share/javascript/jquery/`.

### 2. Codice e dizionario

```sh
sudo git clone https://github.com/adipi71/paroliadri.git /var/www/paroliadri
cd /var/www/paroliadri/cgi-bin
sudo tar xzf words.tgz                 # crea cgi-bin/words/ (circa 44.000 parole)
```

### 3. Permessi

Apache (utente `www-data`) deve poter eseguire gli script e scrivere nella
cartella delle partite:

```sh
cd /var/www/paroliadri
sudo chmod 755 cgi-bin/paroliadri/*.pl
sudo chgrp www-data games/paroliadri/status
sudo chmod 2775 games/paroliadri/status
```

### 4. Configurazione di Apache

Il file [`apache/paroliadri.conf`](apache/paroliadri.conf) definisce un virtual
host sulla porta 8080 e svolge questi compiti:

- esegue come CGI gli script in `cgi-bin/`;
- serve jQuery da `/usr/share/javascript/jquery` all'indirizzo `/jq/jquery/`;
- blocca l'accesso diretto a `games/paroliadri/status/` e a `.git`;
- reindirizza `/` alla pagina iniziale `games/paroliadri/`.

```sh
sudo cp /var/www/paroliadri/apache/paroliadri.conf /etc/apache2/sites-available/
sudo a2ensite paroliadri
sudo apache2ctl configtest
sudo systemctl reload apache2
```

Se il progetto si trova in un'altra cartella o jQuery è altrove, basta
modificare le due righe `Define` all'inizio del file. Per esempio:

```apache
Define PAROLIADRI_DIR /ws/games/paroliadri
Define PAROLIADRI_JQUERY /ws/homepage/jq/jquery
```

In quel caso Apache deve poter attraversare e leggere la cartella e le cartelle
che la contengono (`chmod o+rx`), e i passi 2 e 3 vanno fatti in quella cartella.

Per cambiare porta, modificare `Listen 8080` e `<VirtualHost *:8080>`.

Se il server ha un firewall, aprire la porta:

```sh
sudo ufw allow 8080/tcp
```

### 5. Verifica

```sh
# / deve rispondere con un redirect verso la pagina iniziale
curl -sI http://localhost:8080/ | head -1

# crea una partita per il giocatore "prova" e ne ricava l'id
M=$(curl -s -o /dev/null -w '%{redirect_url}' -d u=prova \
      http://localhost:8080/cgi-bin/paroliadri/startgame.pl | sed 's/.*m=//')
echo "partita: $M"

# lo stato via API: deve stampare {"status":{...}}
curl -s "http://localhost:8080/cgi-bin/paroliadri/update-status.pl?action=status&m=$M"; echo

# lo stato su file NON deve essere leggibile: 403
curl -s -o /dev/null -w '%{http_code}\n' \
     "http://localhost:8080/games/paroliadri/status/$M/state.json"

# jQuery: 200
curl -s -o /dev/null -w '%{http_code}\n' http://localhost:8080/jq/jquery/jquery.min.js
```

Per giocare, aprire `http://<server>:8080/` nel browser: si inserisce il proprio
nome e poi si crea una nuova partita o si entra in una esistente con il suo
codice. Agli altri giocatori si può dare il codice oppure il link della pagina
(`...paroliadri.html?m=<codice>`): chi non ha ancora un nome lo inserisce e
viene iscritto alla partita.

### Aggiornamento

```sh
cd /var/www/paroliadri && sudo git pull
```

Le partite in `games/paroliadri/status/` e il dizionario estratto non sono sotto
git, quindi un aggiornamento non li tocca. Se cambia `apache/paroliadri.conf`,
va ricopiato in `/etc/apache2/sites-available/` e Apache va ricaricato.

Le partite hanno un codice di 4 caratteri (es. `KX4P`, circa 920.000
combinazioni) e ogni partita è una cartella in `status/`: cancellare ogni tanto
quelle vecchie libera spazio e codici. Si possono cancellare quando si vuole:

```sh
sudo find /var/www/paroliadri/games/paroliadri/status -mindepth 1 -maxdepth 1 \
     -type d -mtime +30 -exec rm -r {} +
```

## Installazione in un sito esistente

Se il server ha già un sito con una `cgi-bin`, i file si possono copiare lì.
L'esempio usa le cartelle standard di Debian/Ubuntu: la document root
`/var/www/html` e la cgi-bin `/usr/lib/cgi-bin`, già collegata a `/cgi-bin/`
dalla configurazione `serve-cgi-bin`.

```sh
sudo apt install apache2 libcgi-pm-perl libjs-jquery
sudo a2enmod cgid

git clone https://github.com/adipi71/paroliadri.git /tmp/paroliadri
cd /tmp/paroliadri

# script, modulo JSON e dizionario: tutti nella stessa cgi-bin
sudo cp -r cgi-bin/paroliadri cgi-bin/JSON-2.90 /usr/lib/cgi-bin/
sudo tar xzf cgi-bin/words.tgz -C /usr/lib/cgi-bin/
sudo chmod 755 /usr/lib/cgi-bin/paroliadri/*.pl

# pagina di gioco e cartella delle partite sotto la document root
sudo mkdir -p /var/www/html/games
sudo cp -r games/paroliadri /var/www/html/games/
sudo chgrp www-data /var/www/html/games/paroliadri/status
sudo chmod 2775 /var/www/html/games/paroliadri/status
```

Poi va creato `/etc/apache2/conf-available/paroliadri.conf` per proteggere la
cartella delle partite e servire jQuery:

```apache
<Directory /var/www/html/games/paroliadri/status>
    Require all denied
</Directory>

# Da omettere se il sito serve gia' /jq/jquery/jquery.min.js
Alias /jq/jquery/ /usr/share/javascript/jquery/
<Directory /usr/share/javascript/jquery>
    Require all granted
</Directory>
```

```sh
sudo a2enconf paroliadri
sudo apache2ctl configtest && sudo systemctl reload apache2
```

Al posto del blocco `<Directory .../status>` si può usare il file `.htaccess`
già presente nella cartella `status`, se il sito ha `AllowOverride AuthConfig`
(o `All`).

Si gioca da `http://<server>/games/paroliadri/`. Per la verifica
valgono i comandi del [passo 5](#5-verifica), togliendo `:8080` e la prima riga.

## Altre distribuzioni (RHEL, Rocky, Fedora)

I passi sono gli stessi, con queste differenze (non testate):

- pacchetti: `sudo dnf install httpd perl-CGI git`; il servizio si chiama
  `httpd` e l'utente di Apache è `apache` al posto di `www-data`;
- la configurazione va in `/etc/httpd/conf.d/paroliadri.conf`, senza
  `a2ensite`/`a2enmod`; `${APACHE_LOG_DIR}` non è definito, quindi va sostituito
  con `logs`;
- jQuery non ha un pacchetto standard: scaricare `jquery.min.js` in una cartella
  e indicarla in `PAROLIADRI_JQUERY`;
- con SELinux attivo bisogna assegnare le etichette corrette agli script e
  alla cartella delle partite:
  ```sh
  sudo semanage fcontext -a -t httpd_sys_script_exec_t '/var/www/paroliadri/cgi-bin(/.*)?'
  sudo semanage fcontext -a -t httpd_sys_rw_content_t '/var/www/paroliadri/games/paroliadri/status(/.*)?'
  sudo restorecon -R /var/www/paroliadri
  ```

## Problemi comuni

Il primo posto da guardare è il log degli errori:
`/var/log/apache2/paroliadri-error.log` per il sito dedicato, altrimenti
`/var/log/apache2/error.log`.

| Sintomo | Causa probabile |
|---------|-----------------|
| Il browser scarica o mostra il sorgente di `startgame.pl` | CGI non attivo: `sudo a2enmod cgid` e riavviare Apache |
| 500 e nel log `Can't locate CGI.pm` | manca `libcgi-pm-perl` (`perl-CGI` su RHEL) |
| 500 e nel log `Permission denied` su `.pl` | script non eseguibili: `chmod 755` |
| 500 e nel log `mkdir`, `write` o `lock` con `Permission denied` | `games/paroliadri/status` non è scrivibile da Apache (passo 3) |
| ogni parola risulta "non esiste" | dizionario non estratto: manca `cgi-bin/words/` accanto a `cgi-bin/paroliadri/` |
| la pagina si apre ma la griglia resta vuota | jQuery non trovato: controllare `/jq/jquery/jquery.min.js` |
| `state.json` leggibile dal browser | la protezione della cartella `status` non è attiva (blocco `<Directory>` o `.htaccess`) |
| 403 su tutto il sito dedicato | Apache non può attraversare una delle cartelle che contengono il progetto (`chmod o+x`) |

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

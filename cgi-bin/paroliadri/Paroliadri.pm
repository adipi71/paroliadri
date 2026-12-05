package Paroliadri;
# Logica condivisa del gioco paroliadri (stato partita, validazione, dizionario).
use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/../JSON-2.90/lib";
use JSON ();
use Fcntl qw(:flock);
use File::Path qw(make_path);
use Exporter 'import';

our @EXPORT_OK = qw(
  valid_match normalize_match valid_user normalize_word
  create_match with_state reset_board public_status
  on_board in_dictionary send_json user_cookie
);

# Lo stato vive sotto la document root ma la dir e' protetta da .htaccess:
# i client leggono lo stato solo tramite la CGI (action=status).
our $STATUS_DIR = "$ENV{DOCUMENT_ROOT}/games/paroliadri/status";
# Dizionario: cgi-bin/words (vedi cgi-bin/README.md)
our $WORDS_DIR  = "$FindBin::Bin/../words";

my $JSON = JSON->new->utf8->canonical;

# Codici partita: 4 caratteri senza quelli che si confondono (0/O, 1/I/L).
my @CODE_CHARS = split //, 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
my $CODE_LEN   = 4;

my @CONS = qw(B C D F G H L M N P Q R S T V Z);
my @VOW  = qw(A E I O U);

# Celle "rc" (riga/colonna 1..4) e loro vicine (8 direzioni).
my %ADJ;
for my $r (1 .. 4) {
  for my $c (1 .. 4) {
    my @n;
    for my $dr (-1 .. 1) {
      for my $dc (-1 .. 1) {
        next if !$dr && !$dc;
        my ($rr, $cc) = ($r + $dr, $c + $dc);
        next if $rr < 1 || $rr > 4 || $cc < 1 || $cc > 4;
        push @n, "$rr$cc";
      }
    }
    $ADJ{"$r$c"} = \@n;
  }
}

#--------------------------------------------------------------------
# Validazione input
#--------------------------------------------------------------------
# Codice breve (es. KX4P) o, per le partite create prima, il vecchio
# formato data_ora_hex (es. 20261206_153000_a3f9).
sub valid_match {
  my ($m) = @_;
  return defined $m
    && ($m =~ /\A[A-HJKMNP-Z2-9]{$CODE_LEN}\z/ || $m =~ /\A\d{8}_\d{6}_[0-9a-f]{4}\z/);
}

# Codice scritto a mano: spazi tolti, codici brevi in maiuscolo.
sub normalize_match {
  my ($m) = @_;
  return undef unless defined $m;
  $m =~ s/\s+//g;
  return $m =~ /_/ ? lc $m : uc $m;
}

sub valid_user {
  my ($u) = @_;
  return defined $u && $u =~ /\A[A-Za-z0-9_-]{1,20}\z/;
}

sub normalize_word {
  my ($w) = @_;
  return undef unless defined $w;
  $w = uc $w;
  return $w =~ /\A[A-Z]{3,16}\z/ ? $w : undef;
}

#--------------------------------------------------------------------
# Partita
#--------------------------------------------------------------------
sub _new_match_id {
  return join '', map { $CODE_CHARS[rand @CODE_CHARS] } 1 .. $CODE_LEN;
}

sub _random_letters {
  my %l;
  for my $cell (keys %ADJ) {
    $l{$cell} = rand(100) > 45 ? $CONS[rand @CONS] : $VOW[rand @VOW];
  }
  return \%l;
}

sub reset_board {
  my ($s) = @_;
  $s->{letters}  = _random_letters();
  $s->{t}        = int(time * 1000);
  $s->{gameover} = JSON::false;
  $_ = [] for values %{ $s->{players} };
}

# Crea una partita; se $user e' dato, e' gia' iscritto.
sub create_match {
  my ($user) = @_;
  make_path($STATUS_DIR) unless -d $STATUS_DIR;
  for (1 .. 50) {
    my $m   = _new_match_id();
    my $dir = "$STATUS_DIR/$m";
    # mkdir fallisce se la cartella esiste: due richieste non avranno lo stesso codice
    mkdir($dir) or next;
    my $state = { m => $m, players => {} };
    $state->{players}{$user} = [] if defined $user;
    reset_board($state);
    _write_json("$dir/state.json", $state);
    return $m;
  }
  die "impossibile creare la partita\n";
}

# Esegue $cb->($state) con lock sulla partita.
# $mode 'r' = lock condiviso, 'w' = lock esclusivo.
# $cb ritorna ($risposta, $modificato); se $modificato lo stato viene salvato.
# Ritorna undef se la partita non esiste.
sub with_state {
  my ($m, $mode, $cb) = @_;
  my $dir = "$STATUS_DIR/$m";
  return undef unless -f "$dir/state.json";

  open(my $lock, '>>', "$dir/.lock") or die "lock $dir: $!\n";
  flock($lock, $mode eq 'w' ? LOCK_EX : LOCK_SH) or die "flock: $!\n";

  my $state = _read_json("$dir/state.json");
  my ($res, $changed) = $cb->($state);
  _write_json("$dir/state.json", $state) if $mode eq 'w' && $changed;

  close($lock);
  return $res;
}

# Stato visibile ai client: le parole degli altri solo a partita finita.
sub public_status {
  my ($s, $user) = @_;
  my $p = $s->{players};
  my %rank  = map { $_ => scalar @{ $p->{$_} } } keys %$p;
  my %words = $s->{gameover} ? map { $_ => $p->{$_} } keys %$p : ();
  return {
    m        => $s->{m},
    t        => $s->{t},
    now      => int(time * 1000),
    letters  => $s->{letters},
    gameover => $s->{gameover} ? JSON::true : JSON::false,
    rank     => \%rank,
    words    => \%words,
    mine     => (defined $user && $p->{$user}) ? $p->{$user} : [],
  };
}

#--------------------------------------------------------------------
# Parole
#--------------------------------------------------------------------
sub in_dictionary {
  my ($w) = @_;
  return -e join('/', $WORDS_DIR, split(//, $w), 'OK');
}

# La parola si puo' comporre con celle adiacenti senza riusarne nessuna?
sub on_board {
  my ($letters, $w) = @_;
  my @ch = split //, $w;
  for my $cell (keys %ADJ) {
    return 1 if _dfs($letters, \@ch, 0, $cell, {});
  }
  return 0;
}

sub _dfs {
  my ($L, $ch, $i, $cell, $used) = @_;
  return 0 if $used->{$cell} || $L->{$cell} ne $ch->[$i];
  return 1 if $i == $#$ch;
  local $used->{$cell} = 1;
  for my $n (@{ $ADJ{$cell} }) {
    return 1 if _dfs($L, $ch, $i + 1, $n, $used);
  }
  return 0;
}

#--------------------------------------------------------------------
# I/O
#--------------------------------------------------------------------
sub _read_json {
  my ($file) = @_;
  open(my $fh, '<', $file) or die "read $file: $!\n";
  local $/;
  my $s = <$fh>;
  close($fh);
  return $JSON->decode($s);
}

# Scrittura atomica: file temporaneo + rename.
sub _write_json {
  my ($file, $data) = @_;
  my $tmp = "$file.tmp.$$";
  open(my $fh, '>', $tmp) or die "write $tmp: $!\n";
  print $fh $JSON->encode($data);
  close($fh) or die "close $tmp: $!\n";
  rename($tmp, $file) or die "rename $tmp: $!\n";
}

# Cookie con il nome del giocatore, letto anche dalle pagine in /games/.
sub user_cookie {
  my ($q, $user) = @_;
  return $q->cookie(-name => 'user', -value => $user, -expires => '+30d', -path => '/games/');
}

sub send_json {
  my ($q, $data, $user_cookie) = @_;
  my @h = (-type => 'application/json', -charset => 'utf-8', -expires => 'now');
  push @h, -cookie => user_cookie($q, $user_cookie) if defined $user_cookie;
  print $q->header(@h);
  print $JSON->encode($data);
}

1;

#!/usr/bin/perl
# API del gioco paroliadri.
#   GET  action=status   m=<codice partita> [u=<utente>]
#   POST action=adduser  m u
#   POST action=update   m u w=<parola>
#   POST action=restart  m u
#   POST action=showall  m u
# Risposta: {"status":{...}} oppure {"error":"..."}; update ok aggiunge "msg".
use strict;
use warnings;

use FindBin;
use lib $FindBin::Bin;
use CGI;
use Paroliadri qw(
  valid_match normalize_match valid_user normalize_word
  with_state reset_board public_status on_board in_dictionary send_json
);

my $q      = CGI->new;
my $action = $q->param('action') // '';
my $m      = normalize_match(scalar $q->param('m'));
my $u      = $q->param('u');

fail('partita non valida') unless valid_match($m);

if ($action eq 'status') {
  my $res = with_state($m, 'r', sub { ({ status => public_status($_[0], $u) }, 0) });
  fail('partita inesistente') unless $res;
  send_json($q, $res);
  exit;
}

my %handlers = (
  adduser => \&do_adduser,
  update  => \&do_update,
  restart => \&do_restart,
  showall => \&do_showall,
);
my $handler = $handlers{$action} or fail('azione non valida');
fail('usare POST') unless ($q->request_method // '') eq 'POST';
fail('nome non valido: 1-20 caratteri tra lettere, cifre, _ e -') unless valid_user($u);

my $res = with_state($m, 'w', $handler);
fail('partita inesistente') unless $res;
send_json($q, $res, $action eq 'adduser' && !$res->{error} ? $u : undef);
exit;

#--------------------------------------------------------------------
sub fail {
  my ($msg) = @_;
  send_json($q, { error => $msg });
  exit;
}

sub err { return ({ error => $_[0] }, 0) }
sub ok  { my ($s, $extra) = @_; return ({ %{ $extra || {} }, status => public_status($s, $u) }, 1) }

sub do_adduser {
  my ($s) = @_;
  # Un giocatore gia' presente rientra senza perdere punteggio.
  return ok($s) if $s->{players}{$u};
  return err('GAME OVER!!') if $s->{gameover};
  $s->{players}{$u} = [];
  return ok($s);
}

sub do_update {
  my ($s) = @_;
  my $list = $s->{players}{$u} or return err('utente non registrato in questa partita');
  return err('GAME OVER!!') if $s->{gameover};

  my $raw = $q->param('w') // '';
  my $w   = normalize_word($raw)
    or return err('la parola deve essere di 3-16 lettere');
  return err("la parola '$w' non e' sulla griglia") unless on_board($s->{letters}, $w);
  return err("la parola '$w' non esiste")           unless in_dictionary($w);
  return err("'$w' gia' trovata") if grep { $_ eq $w } @$list;

  push @$list, $w;
  return ok($s, { msg => "'$w' OK" });
}

sub do_restart {
  my ($s) = @_;
  return err('utente non registrato in questa partita') unless $s->{players}{$u};
  reset_board($s);
  return ok($s);
}

sub do_showall {
  my ($s) = @_;
  return err('utente non registrato in questa partita') unless $s->{players}{$u};
  $s->{gameover} = JSON::true;
  return ok($s);
}

#!/usr/bin/perl
# Crea una nuova partita con l'utente u gia' iscritto e reindirizza al gioco.
# Senza un nome valido rimanda alla pagina iniziale.
use strict;
use warnings;

use FindBin;
use lib $FindBin::Bin;
use CGI;
use Paroliadri qw(valid_user create_match user_cookie);

my $q = CGI->new;
my $u = $q->param('u');

unless (valid_user($u)) {
  print $q->redirect('/games/paroliadri/');
  exit;
}

my $m = create_match($u);
print $q->redirect(
  -uri    => "/games/paroliadri/paroliadri.html?m=$m",
  -cookie => user_cookie($q, $u),
);

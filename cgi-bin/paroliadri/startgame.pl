#!/usr/bin/perl
# Crea una nuova partita e reindirizza al gioco.
use strict;
use warnings;

use FindBin;
use lib $FindBin::Bin;
use CGI;
use Paroliadri qw(create_match);

my $q = CGI->new;
my $m = create_match();
print $q->redirect("/games/paroliadri/paroliadri.html?m=$m");

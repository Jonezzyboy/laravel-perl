use strict;
use warnings;
use File::Basename 'dirname';
use lib dirname(__FILE__) . '/lib';

my $app = do dirname(__FILE__) . '/bootstrap/app.pl' or die $@ || "Cannot load bootstrap/app.pl: $!\n";
$app->to_psgi;

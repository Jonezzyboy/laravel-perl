package Illuminate::Support::Facades;
use strict;
use warnings;
use Illuminate::Container;

sub resolve { Illuminate::Container->get_instance->make($_[0]) }

package Route;
our $AUTOLOAD;

sub AUTOLOAD {
    (my $method = $AUTOLOAD) =~ s/.*:://;
    return if $method eq 'DESTROY';
    return Illuminate::Support::Facades::resolve('router')->$method(@_);
}

package DB;

# Explicit subs: an AUTOLOAD in package DB would intercept the Perl debugger's hooks.
for my $method (qw(table select statement transaction)) {
    no strict 'refs';
    *{"DB::$method"} = sub { Illuminate::Support::Facades::resolve('db')->$method(@_) };
}

1;

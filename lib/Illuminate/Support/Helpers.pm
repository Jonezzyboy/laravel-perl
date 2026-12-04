package Illuminate::Support::Helpers;
use strict;
use warnings;
use Exporter 'import';
use Illuminate::Container;
use Illuminate::Http::Response;
use Illuminate::Http::Exception;

our @EXPORT = qw(app config env view response redirect abort request route base_path e);

sub app       { my $app = Illuminate::Container->get_instance; @_ ? $app->make(@_) : $app }
sub config    { app()->config(@_) }
sub base_path { app()->base_path(@_) }
sub request   { app('request') }
sub route     { app('router')->url(@_) }
sub view      { require Illuminate::View::Blade; Illuminate::View::Blade->render(@_) }
sub redirect  { Illuminate::Http::Response->redirect(@_) }

# response(...) builds a response; bare response() returns the class so response()->json(...) reads like Laravel.
sub response { @_ ? Illuminate::Http::Response->new(@_) : 'Illuminate::Http::Response' }

sub abort {
    my ($status, $message) = @_;
    Illuminate::Http::Exception->throw(status => $status, message => $message);
}

sub env {
    my ($key, $default) = @_;
    my $value = $ENV{$key};
    return $default unless defined $value;
    my %literal = (true => 1, false => 0, null => undef, empty => '');
    return exists $literal{ lc $value } ? $literal{ lc $value } : $value;
}

sub e {
    my $s = shift // '';
    $s =~ s/([&<>"'])/'&#' . ord($1) . ';'/ge;
    return $s;
}

1;

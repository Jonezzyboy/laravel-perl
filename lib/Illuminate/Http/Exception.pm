package Illuminate::Http::Exception;
use strict;
use warnings;
use Illuminate::Http::Response;
use overload '""' => sub { "$_[0]{status} $_[0]{message}\n" }, fallback => 1;

sub new {
    my ($class, %args) = @_;
    my $self = bless { status => 500, %args }, $class;
    $self->{message} //= $Illuminate::Http::Response::STATUS_TEXT{ $self->{status} } // 'Error';
    return $self;
}

sub throw   { my $class = shift; die $class->new(@_) }
sub status  { $_[0]{status} }
sub message { $_[0]{message} }
sub errors  { $_[0]{errors} }

1;

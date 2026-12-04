package Illuminate::Container;
use strict;
use warnings;
use Carp 'croak';

my $INSTANCE;

sub new {
    my $class = shift;
    return $INSTANCE = bless { bindings => {}, instances => {}, @_ }, $class;
}

sub get_instance { $INSTANCE or croak 'No application has been created' }

sub bind {
    my ($self, $abstract, $concrete, $shared) = @_;
    delete $self->{instances}{$abstract};
    $self->{bindings}{$abstract} = { concrete => $concrete, shared => $shared };
    return $self;
}

sub singleton { $_[0]->bind($_[1], $_[2], 1) }
sub instance  { $_[0]{instances}{ $_[1] } = $_[2] }
sub bound     { exists $_[0]{bindings}{ $_[1] } || exists $_[0]{instances}{ $_[1] } }

sub make {
    my ($self, $abstract) = @_;
    return $self->{instances}{$abstract} if exists $self->{instances}{$abstract};
    my $binding = $self->{bindings}{$abstract};
    my $object  = $self->_build($binding ? $binding->{concrete} : $abstract);
    $self->{instances}{$abstract} = $object if $binding && $binding->{shared};
    return $object;
}

# Unbound class names auto-resolve: load the module and call new, or bless an empty hash.
sub _build {
    my ($self, $concrete) = @_;
    return $concrete->($self) if ref $concrete eq 'CODE';
    croak "Target [$concrete] is not instantiable" unless $concrete =~ /^\w+(?:::\w+)*$/;
    (my $file = "$concrete.pm") =~ s{::}{/}g;
    no strict 'refs';
    require $file unless $INC{$file} || %{"${concrete}::"};
    return $concrete->can('new') ? $concrete->new : bless {}, $concrete;
}

1;

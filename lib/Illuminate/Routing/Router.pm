package Illuminate::Routing::Router;
use strict;
use warnings;
use Carp 'croak';
use Illuminate::Http::Exception;

my @VERBS = qw(GET HEAD POST PUT PATCH DELETE OPTIONS);

sub new    { bless { routes => [], groups => [] }, shift }
sub routes { @{ $_[0]{routes} } }

for my $verb (qw(get post put patch delete options)) {
    no strict 'refs';
    *$verb = sub { my ($self, $uri, $action) = @_; $self->add([uc $verb], $uri, $action) };
}

sub any   { $_[0]->add([@VERBS], @_[1, 2]) }
sub match { my ($self, $methods, $uri, $action) = @_; $self->add([map {uc} @$methods], $uri, $action) }

for my $attribute (qw(prefix middleware name)) {
    no strict 'refs';
    *$attribute = sub { my $self = shift; Illuminate::Routing::RouteRegistrar->new($self)->$attribute(@_) };
}

sub group {
    my ($self, $attributes, $routes) = @_;
    push @{ $self->{groups} }, $attributes;
    my $ok = eval { $routes->(); 1 };
    pop @{ $self->{groups} };
    die $@ unless $ok;
    return $self;
}

sub add {
    my ($self, $methods, $uri, $action) = @_;
    my ($prefix, $as, @middleware) = ('', '');
    for my $group (@{ $self->{groups} }) {
        $prefix .= '/' . ($group->{prefix} // '');
        $as     .= $group->{as} // '';
        push @middleware, _list($group->{middleware});
    }
    my $path  = join('/', '', grep {length} map { split m{/} } $prefix, $uri) || '/';
    my $regex = join '', map { /^\{\w+\}$/ ? '([^/]+)' : quotemeta } split /(\{\w+\})/, $path;
    push @$methods, 'HEAD' if grep({ $_ eq 'GET' } @$methods) && !grep { $_ eq 'HEAD' } @$methods;

    my $route = bless {
        methods     => $methods,
        uri         => $path,
        regex       => qr/^$regex$/,
        params      => [ $path =~ /\{(\w+)\}/g ],
        action      => $action,
        middleware  => \@middleware,
        name_prefix => $as,
    }, 'Illuminate::Routing::Route';
    push @{ $self->{routes} }, $route;
    return $route;
}

sub find {
    my ($self, $method, $path) = @_;
    $path =~ s{(?<=.)/+$}{};
    my $method_mismatch;
    for my $route (@{ $self->{routes} }) {
        my @args = $path =~ $route->{regex} or next;
        unless (grep { $_ eq $method } @{ $route->{methods} }) { $method_mismatch = 1; next }
        return ($route, @{ $route->{params} } ? @args : ());
    }
    Illuminate::Http::Exception->throw(status => $method_mismatch ? 405 : 404);
}

sub url {
    my ($self, $name, $params) = @_;
    my ($route) = grep { ($_->{name} // '') eq $name } @{ $self->{routes} } or croak "Route [$name] not defined.";
    $params = { $route->{params}[0] => $params } if defined $params && !ref $params;
    my %params = %{ $params || {} };
    (my $uri = $route->{uri}) =~ s{\{(\w+)\}}{
        exists $params{$1} ? _encode(delete $params{$1}) : croak "Missing parameter [$1] for route [$name]."
    }ge;
    return $uri unless %params;
    return "$uri?" . join '&', map { _encode($_) . '=' . _encode($params{$_}) } sort keys %params;
}

sub _list { map { ref $_ eq 'ARRAY' ? @$_ : $_ } grep {defined} @_ }

sub _encode {
    my $s = shift // '';
    utf8::encode($s) if utf8::is_utf8($s);
    $s =~ s/([^A-Za-z0-9\-._~])/sprintf '%%%02X', ord $1/ge;
    return $s;
}

package Illuminate::Routing::Route;

sub name { my ($self, $name) = @_; $self->{name} = $self->{name_prefix} . $name; $self }

sub middleware {
    my $self = shift;
    push @{ $self->{middleware} }, Illuminate::Routing::Router::_list(@_);
    return $self;
}

package Illuminate::Routing::RouteRegistrar;

sub new    { bless { router => $_[1], attributes => { middleware => [] } }, $_[0] }
sub prefix { $_[0]{attributes}{prefix} = $_[1]; $_[0] }
sub name   { $_[0]{attributes}{as} = $_[1]; $_[0] }
sub group  { my ($self, $routes) = @_; $self->{router}->group($self->{attributes}, $routes) }

sub middleware {
    my $self = shift;
    push @{ $self->{attributes}{middleware} }, Illuminate::Routing::Router::_list(@_);
    return $self;
}

for my $verb (qw(get post put patch delete options any match)) {
    no strict 'refs';
    *$verb = sub {
        my ($self, @args) = @_;
        my $route;
        $self->group(sub { $route = $self->{router}->$verb(@args) });
        return $route;
    };
}

1;

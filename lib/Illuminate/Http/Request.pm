package Illuminate::Http::Request;
use strict;
use warnings;
use IO::Handle;
use JSON::PP ();

sub new {
    my ($class, %args) = @_;
    return bless {
        method => 'GET', path => '/', query => {}, body => {}, headers => {}, content => '', route_params => {},
        %args,
    }, $class;
}

sub from_psgi {
    my ($class, $env) = @_;
    my $content = '';
    $env->{'psgi.input'}->read($content, $env->{CONTENT_LENGTH}) if $env->{CONTENT_LENGTH};
    my %headers = map { (lc s/^HTTP_//r =~ tr/_/-/r) => $env->{$_} } grep { /^HTTP_/ } keys %$env;
    $headers{'content-type'} = $env->{CONTENT_TYPE} if $env->{CONTENT_TYPE};

    my $type = $headers{'content-type'} // '';
    my $body = $type =~ m{json}                              ? eval { JSON::PP->new->utf8->decode($content) } // {}
             : $type =~ m{^application/x-www-form-urlencoded} ? _parse_query($content)
             :                                                  {};
    my $method = uc($env->{REQUEST_METHOD} // 'GET');
    # HTML forms can only send GET/POST, so POST carries the real verb in _method.
    $method = uc $body->{_method} if $method eq 'POST' && ref $body eq 'HASH' && $body->{_method};

    return $class->new(
        method  => $method,
        path    => $env->{PATH_INFO} || '/',
        query   => _parse_query($env->{QUERY_STRING}),
        headers => \%headers,
        content => $content,
        body    => $body,
    );
}

sub _parse_query {
    my %params;
    for my $pair (grep { length } split /[&;]/, $_[0] // '') {
        my ($key, $value) = map {
            my $s = $_ // '';
            $s =~ tr/+/ /;
            $s =~ s/%([0-9A-Fa-f]{2})/chr hex $1/ge;
            utf8::decode($s);
            $s;
        } split /=/, $pair, 2;
        $params{$key} = $value;
    }
    return \%params;
}

sub method  { $_[0]{method} }
sub path    { $_[0]{path} }
sub content { $_[0]{content} }
sub header  { $_[0]{headers}{ lc $_[1] } }

sub all {
    my $self = shift;
    return { %{ $self->{query} }, ref $self->{body} eq 'HASH' ? %{ $self->{body} } : () };
}

sub input {
    my ($self, $key, $default) = @_;
    return defined $key ? $self->all->{$key} // $default : $self->all;
}

sub query { my ($self, $key, $default) = @_; $self->{query}{$key} // $default }
sub has   { exists $_[0]->all->{ $_[1] } }

sub only {
    my ($self, @keys) = @_;
    my $all = $self->all;
    return { map { exists $all->{$_} ? ($_ => $all->{$_}) : () } @keys };
}

sub route {
    my ($self, $key) = @_;
    return defined $key ? $self->{route_params}{$key} : $self->{route};
}

sub expects_json { ($_[0]->header('accept') // '') =~ /json/ }

sub validate {
    my ($self, $rules) = @_;
    require Illuminate::Validation::Validator;
    return Illuminate::Validation::Validator->validate($self->all, $rules);
}

1;

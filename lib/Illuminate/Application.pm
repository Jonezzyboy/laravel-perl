package Illuminate::Application;
use strict;
use warnings;
use parent 'Illuminate::Container';
use Cwd 'abs_path';
use File::Spec;
use Scalar::Util 'blessed';
use Illuminate::Http::Request;
use Illuminate::Http::Response;
use Illuminate::Http::Exception;
use Illuminate::Routing::Router;
use Illuminate::Database::Connection;
use Illuminate::Support::Helpers ();

sub new {
    my ($class, %args) = @_;
    my $self = $class->SUPER::new(
        base_path          => abs_path($args{base_path} // '.'),
        middleware         => [],
        middleware_aliases => {},
    );
    $self->instance(app    => $self);
    $self->instance(router => Illuminate::Routing::Router->new);
    $self->singleton(db => sub { Illuminate::Database::Connection->new(%{ $_[0]->config('database', {}) }) });
    $self->_register_app_namespace;
    $self->_load_env;
    $self->_load_config;
    return $self;
}

sub base_path { my ($self, @parts) = @_; File::Spec->catfile($self->{base_path}, @parts) }
sub router    { $_[0]->make('router') }

sub config {
    my ($self, $key, $default) = @_;
    my $value = $self->make('config');
    for my $part (split /\./, $key) {
        return $default unless ref $value eq 'HASH' && exists $value->{$part};
        $value = $value->{$part};
    }
    return $value;
}

sub providers {
    my ($self, @classes) = @_;
    my @providers = map { $self->make($_) } @classes;
    $_->register($self) for grep { $_->can('register') } @providers;
    $_->boot($self)     for grep { $_->can('boot') } @providers;
    return $self;
}

sub middleware { my ($self, @middleware) = @_; push @{ $self->{middleware} }, @middleware; $self }

sub alias_middleware {
    my ($self, %aliases) = @_;
    @{ $self->{middleware_aliases} }{ keys %aliases } = values %aliases;
    return $self;
}

sub load_routes {
    my ($self, @files) = @_;
    _do_file($self->base_path('routes', $_)) for @files;
    return $self;
}

# `do FILE` compiles in the calling package; main keeps app files' imports off this class.
sub _do_file {
    my $file = shift;
    local ($@, $!);
    my $value = do { package main; do $file };
    die "$file: $@" if $@;
    die "Cannot load $file: $!\n" if !defined $value && $!;
    return $value;
}

sub handle {
    my ($self, $request) = @_;
    $self->instance(request => $request);
    my $response = eval {
        $self->_pipeline($request, $self->{middleware}, sub { $self->_dispatch($_[0]) });
    };
    return $response // $self->_render_exception($@);
}

sub to_psgi {
    my $self = shift;
    return sub { $self->handle(Illuminate::Http::Request->from_psgi($_[0]))->to_psgi };
}

sub _dispatch {
    my ($self, $request) = @_;
    my ($route, @params) = $self->router->find($request->method, $request->path);
    $request->{route}        = $route;
    $request->{route_params} = { map { $route->{params}[$_] => $params[$_] } 0 .. $#params };
    return $self->_pipeline($request, $route->{middleware}, sub {
        Illuminate::Http::Response->coerce($self->_call_action($route->{action}, $_[0], @params));
    });
}

sub _call_action {
    my ($self, $action, @args) = @_;
    return $action->(@args) if ref $action eq 'CODE';
    my ($class, $method) = ref $action eq 'ARRAY' ? @$action : split /\@/, $action;
    $class = "App::Http::Controllers::$class" unless $class =~ /^App::/;
    return $self->make($class)->${\ ($method // '__invoke')}(@args);
}

# Middleware is an onion: each layer gets ($request, $next, @params) and must return a response.
sub _pipeline {
    my ($self, $request, $middleware, $destination) = @_;
    my $next = $destination;
    for my $entry (reverse @$middleware) {
        my $inner = $next;
        my ($name, $params) = ref $entry ? ($entry) : split /:/, $entry, 2;
        my @params = split /,/, $params // '';
        my $handler = ref $name eq 'CODE'
            ? $name
            : do { my $m = $self->make($self->{middleware_aliases}{$name} // $name); sub { $m->handle(@_) } };
        $next = sub { Illuminate::Http::Response->coerce($handler->($_[0], $inner, @params)) };
    }
    return Illuminate::Http::Response->coerce($next->($request));
}

sub _register_app_namespace {
    my $dir = $_[0]->base_path('app');
    unshift @INC, sub {
        my (undef, $file) = @_;
        return unless $file =~ s{^App/}{};
        open my $fh, '<', "$dir/$file" or return;
        return (\qq{#line 1 "$dir/$file"\n}, $fh);
    };
}

sub _load_env {
    my $self = shift;
    open my $fh, '<', $self->base_path('.env') or return;
    while (my $line = <$fh>) {
        my ($key, $value) = $line =~ /^\s*([A-Za-z_]\w*)\s*=\s*(.*?)\s*$/ or next;
        $value =~ s/^(['"])(.*)\1$/$2/;
        $ENV{$key} //= $value;
    }
}

sub _load_config {
    my $self = shift;
    my %config;
    $self->instance(config => \%config);
    opendir my $dh, $self->base_path('config') or return;
    for my $file (sort grep { /^\w+\.pl$/ } readdir $dh) {
        $config{ $file =~ s/\.pl$//r } = _do_file($self->base_path('config', $file));
    }
}

sub _render_exception {
    my ($self, $e) = @_;
    unless (blessed $e && $e->isa('Illuminate::Http::Exception')) {
        warn $e;
        $e = Illuminate::Http::Exception->new(status => 500, message => $self->config('app.debug') ? "$e" : undef);
    }
    my $request = $self->{instances}{request};
    if ($e->errors || ($request && $request->expects_json)) {
        return Illuminate::Http::Response->json({ message => $e->message, $e->errors ? (errors => $e->errors) : () }, $e->status);
    }
    my ($status, $message) = ($e->status, Illuminate::Support::Helpers::e($e->message));
    return Illuminate::Http::Response->new("<!doctype html><title>$status</title><h1>$status</h1><pre>$message</pre>", $status);
}

1;

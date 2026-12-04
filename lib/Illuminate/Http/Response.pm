package Illuminate::Http::Response;
use strict;
use warnings;
use JSON::PP ();
use Scalar::Util 'blessed';

our %STATUS_TEXT = (
    200 => 'OK', 201 => 'Created', 204 => 'No Content',
    301 => 'Moved Permanently', 302 => 'Found', 304 => 'Not Modified',
    400 => 'Bad Request', 401 => 'Unauthorized', 403 => 'Forbidden', 404 => 'Not Found',
    405 => 'Method Not Allowed', 419 => 'Page Expired', 422 => 'Unprocessable Content',
    429 => 'Too Many Requests', 500 => 'Internal Server Error', 503 => 'Service Unavailable',
);

my $JSON = JSON::PP->new->utf8->canonical->allow_blessed->convert_blessed;

sub new {
    my ($class, $content, $status, $headers) = @_;
    return bless {
        content => $content // '',
        status  => $status // 200,
        headers => { 'Content-Type' => 'text/html; charset=UTF-8', %{ $headers || {} } },
    }, $class;
}

sub json {
    my ($class, $data, $status, $headers) = @_;
    return $class->new($JSON->encode($data), $status, { 'Content-Type' => 'application/json', %{ $headers || {} } });
}

sub redirect { my ($class, $to, $status) = @_; $class->new('', $status // 302, { Location => $to }) }

# What a route returns becomes a response: strings as HTML, data structures and models as JSON.
sub coerce {
    my ($class, $value) = @_;
    return $value if blessed $value && $value->isa(__PACKAGE__);
    return ref $value ? $class->json($value) : $class->new($value);
}

sub status  { my $self = shift; return $self->{status} unless @_; $self->{status} = shift; $self }
sub content { $_[0]{content} }

sub header {
    my ($self, $name, @value) = @_;
    return $self->{headers}{$name} unless @value;
    $self->{headers}{$name} = $value[0];
    return $self;
}

sub decoded_json { $JSON->decode($_[0]{content}) }

sub to_psgi {
    my $self = shift;
    my $body = $self->{content};
    utf8::encode($body) if utf8::is_utf8($body);
    return [ $self->{status}, [ %{ $self->{headers} } ], [$body] ];
}

1;

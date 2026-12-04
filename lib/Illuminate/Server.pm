package Illuminate::Server;
use strict;
use warnings;
use IO::Socket::INET;
use Illuminate::Http::Response;

my %MIME = (
    html => 'text/html; charset=UTF-8', css => 'text/css', js => 'application/javascript',
    json => 'application/json', png => 'image/png', jpg => 'image/jpeg', jpeg => 'image/jpeg',
    gif => 'image/gif', svg => 'image/svg+xml', ico => 'image/x-icon', txt => 'text/plain; charset=UTF-8',
);

# shortcut: single process, HTTP/1.0, one request per connection; for production run app.psgi under a PSGI server.
sub run {
    my ($class, $app, %opt) = @_;
    my ($host, $port) = ($opt{host} // '127.0.0.1', $opt{port} // 8000);
    my $server = IO::Socket::INET->new(LocalAddr => $host, LocalPort => $port, Listen => 16, ReuseAddr => 1)
        or die "Failed to listen on $host:$port: $@\n";
    print "\n  Server running on [http://$host:$port].\n\n  Press Ctrl+C to stop the server\n\n";
    my $psgi = $app->to_psgi;
    while (my $client = $server->accept) {
        binmode $client;
        eval { $class->_serve($client, $psgi, $app->base_path('public'), $port); 1 } or warn $@;
        close $client;
    }
}

sub _serve {
    my ($class, $client, $psgi, $public, $port) = @_;
    my $request_line = <$client> // return;
    my ($method, $target) = $request_line =~ m{^([A-Z]+) (\S+) HTTP/} or return;
    my %env;
    while (defined(my $line = <$client>)) {
        $line =~ s/\r?\n\z//;
        last if $line eq '';
        my ($name, $value) = $line =~ /^([^:]+):\s*(.*)$/ or next;
        ($name = uc $name) =~ tr/-/_/;
        $env{ $name =~ /^CONTENT_(?:LENGTH|TYPE)$/ ? $name : "HTTP_$name" } = $value;
    }
    my ($path, $query) = split /\?/, $target, 2;
    $path =~ s/%([0-9A-Fa-f]{2})/chr hex $1/ge;

    my ($status, $headers, $body);
    my $static = "$public$path";
    if ($method =~ /^(?:GET|HEAD)$/ && $path !~ m{(?:^|/)\.\.(?:/|$)|\0} && -f $static && open my $fh, '<:raw', $static) {
        my ($ext) = $path =~ /\.(\w+)$/;
        ($status, $headers, $body) = (200, [ 'Content-Type' => $MIME{ lc($ext // '') } // 'application/octet-stream' ], do { local $/; <$fh> });
    } else {
        my $content = '';
        read $client, $content, $env{CONTENT_LENGTH} if $env{CONTENT_LENGTH};
        open my $input, '<', \$content;
        my $res = $psgi->({
            %env,
            REQUEST_METHOD => $method, PATH_INFO => $path, QUERY_STRING => $query // '', SCRIPT_NAME => '',
            SERVER_NAME => 'localhost', SERVER_PORT => $port, SERVER_PROTOCOL => 'HTTP/1.0',
            'psgi.version' => [1, 1], 'psgi.url_scheme' => 'http', 'psgi.input' => $input, 'psgi.errors' => \*STDERR,
            'psgi.multithread' => 0, 'psgi.multiprocess' => 0, 'psgi.run_once' => 0, 'psgi.nonblocking' => 0, 'psgi.streaming' => 0,
        });
        ($status, $headers, $body) = ($res->[0], $res->[1], join '', @{ $res->[2] });
    }

    printf STDERR "  %s %s .......... %s\n", $method, $target, $status;
    my $out = "HTTP/1.0 $status " . ($Illuminate::Http::Response::STATUS_TEXT{$status} // '') . "\r\n";
    for (my $i = 0; $i < @$headers; $i += 2) { $out .= "$headers->[$i]: $headers->[$i + 1]\r\n" }
    $out .= 'Content-Length: ' . length($body) . "\r\nConnection: close\r\n\r\n";
    print $client $out, $method eq 'HEAD' ? '' : $body;
}

1;

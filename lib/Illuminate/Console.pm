package Illuminate::Console;
use strict;
use warnings;
use File::Basename 'dirname';
use File::Path 'make_path';

my %STUBS = (
    controller => [ 'Http/Controllers', <<'PERL' ],
package App::Http::Controllers::{{class}};
use Illuminate;

sub index {
    my ($self, $request) = @_;
    return view('welcome');
}

1;
PERL
    middleware => [ 'Http/Middleware', <<'PERL' ],
package App::Http::Middleware::{{class}};
use Illuminate;

sub handle {
    my ($self, $request, $next) = @_;
    return $next->($request);
}

1;
PERL
    model => [ 'Models', <<'PERL' ],
package App::Models::{{class}};
use Illuminate;
use parent 'Illuminate::Database::Model';

sub fillable { qw() }

1;
PERL
    provider => [ 'Providers', <<'PERL' ],
package App::Providers::{{class}};
use Illuminate;

sub register {
    my ($self, $app) = @_;
}

sub boot {
    my ($self, $app) = @_;
}

1;
PERL
);

my %COMMANDS = (
    serve        => [ 'Serve the application on the development server', \&_serve ],
    'route:list' => [ 'List all registered routes', \&_route_list ],
    migrate      => [ 'Run the database migrations', \&_migrate ],
    map { my $type = $_; ("make:$type" => [ "Create a new $type class", sub { _make($_[0], $type, $_[1]) } ]) } keys %STUBS,
);

sub run {
    my ($class, $app, $command, @args) = @_;
    my $entry = $COMMANDS{ $command // '' };
    unless ($entry) {
        print STDERR "Command \"$command\" is not defined.\n\n" if defined $command;
        print "Usage: ./artisan <command> [arguments]\n\nAvailable commands:\n";
        printf "  %-18s %s\n", $_, $COMMANDS{$_}[0] for sort keys %COMMANDS;
        return defined $command ? 1 : 0;
    }
    $entry->[1]->($app, @args);
    return 0;
}

sub _serve {
    my ($app, @args) = @_;
    my %opt = map { /^--(\w+)=(.*)$/ ? ($1 => $2) : () } @args;
    require Illuminate::Server;
    Illuminate::Server->run($app, %opt);
}

sub _route_list {
    my $app = shift;
    for my $route ($app->router->routes) {
        my $action = $route->{action};
        $action = ref $action eq 'CODE' ? 'Closure' : ref $action eq 'ARRAY' ? join('@', @$action) : $action;
        printf "  %-28s %-28s %-24s %s\n", join('|', @{ $route->{methods} }), $route->{uri}, $route->{name} // '', $action;
    }
}

sub _migrate {
    my $app = shift;
    my $db  = $app->make('db');
    $db->statement('CREATE TABLE IF NOT EXISTS migrations (migration VARCHAR(255) PRIMARY KEY)');
    my %ran = map { $_->{migration} => 1 } @{ $db->select('SELECT migration FROM migrations') };
    my $dir = $app->base_path('database', 'migrations');
    opendir my $dh, $dir or die "Cannot open $dir: $!\n";
    my @pending = grep { !$ran{$_} } sort grep { /\.sql$/ } readdir $dh;
    print "Nothing to migrate.\n" unless @pending;
    for my $file (@pending) {
        open my $fh, '<', "$dir/$file" or die "Cannot read $file: $!\n";
        my $sql = do { local $/; <$fh> };
        # shortcut: splits on ";" at end of line, so statements with embedded ";\n" (triggers) break.
        $db->transaction(sub {
            $db->statement($_) for grep { /\S/ } split /;\s*$/m, $sql;
            $db->statement('INSERT INTO migrations (migration) VALUES (?)', $file);
        });
        print "Migrated: $file\n";
    }
}

sub _make {
    my ($app, $type, $name) = @_;
    die "Usage: ./artisan make:$type Name\n" unless ($name // '') =~ /^[A-Z]\w*(?:::[A-Z]\w*)*$/;
    my ($dir, $stub) = @{ $STUBS{$type} };
    my $file = $app->base_path('app', split(m{/}, $dir), split(/::/, $name)) . '.pm';
    die "$file already exists.\n" if -e $file;
    make_path(dirname $file);
    $stub =~ s/\{\{class\}\}/$name/g;
    open my $fh, '>', $file or die "Cannot write $file: $!\n";
    print $fh $stub;
    close $fh;
    print "Created $file\n";
}

1;

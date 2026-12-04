use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/../lib";
use Test::More;
use Illuminate::Http::Request;
use Illuminate::Console;

$ENV{DB_DSN}    = 'dbi:SQLite:dbname=:memory:';
$ENV{API_TOKEN} = 'secret';

my $app = do "$FindBin::Bin/../bootstrap/app.pl" or die $@ || $!;
{ open my $null, '>', \my $buf; my $old = select $null; Illuminate::Console->run($app, 'migrate'); select $old }

sub call {
    my ($method, $path, %args) = @_;
    return $app->handle(Illuminate::Http::Request->new(method => $method, path => $path, %args));
}
my %auth = (headers => { authorization => 'Bearer secret', accept => 'application/json' });

my $res = call(GET => '/');
is $res->status, 200, 'welcome page';
like $res->content, qr{<title>Welcome</title>}, 'section fills layout yield';
like $res->content, qr{href="/users"}, 'named route in view';

is call(GET => '/missing')->status, 404, 'unknown path is 404';
is call(DELETE => '/')->status, 405, 'wrong verb is 405';
is call(HEAD => '/')->status, 200, 'GET routes answer HEAD';

is call(POST => '/api/users', body => { name => 'Taylor', email => 't@example.com' })->status, 401, 'auth middleware blocks';

$res = call(POST => '/api/users', body => { name => '', email => 'nope' }, %auth);
is $res->status, 422, 'validation fails';
is_deeply $res->decoded_json->{errors},
    { name => ['The name field is required.'], email => ['The email field must be a valid email address.'] }, 'errors';

$res = call(POST => '/api/users', body => { name => '<b>Taylor</b>', email => 't@example.com', admin => 1 }, %auth);
is $res->status, 201, 'created';
my $user = $res->decoded_json;
is $user->{name}, '<b>Taylor</b>', 'stored';
ok !exists $user->{admin}, 'unvalidated key dropped';
ok $user->{id} && $user->{created_at}, 'id and timestamps set';

$res = call(POST => '/api/users', body => { name => 'Again', email => 't@example.com' }, %auth);
is_deeply $res->decoded_json->{errors}{email}, ['The email has already been taken.'], 'unique rule';

is call(GET => "/api/users/$user->{id}")->decoded_json->{email}, 't@example.com', 'show via route param';
is call(GET => '/api/users/999')->status, 404, 'find_or_fail is 404';
is call(GET => '/api/users/', %auth)->decoded_json->[0]{id}, $user->{id}, 'index json, trailing slash';

$res = call(GET => '/users');
like $res->content, qr{&#60;b&#62;Taylor&#60;/b&#62;}, '{{ }} escapes HTML';

is $app->router->url('api.users.show', $user->{id}), "/api/users/$user->{id}", 'url for named route';
is $app->router->url('api.users.show', { id => 'a b', page => 2 }), '/api/users/a%20b?page=2', 'url encodes and adds query';

done_testing;

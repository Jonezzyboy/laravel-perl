use strict;
use warnings;
use File::Basename 'dirname';
use Illuminate::Application;

my $app = Illuminate::Application->new(base_path => dirname(__FILE__) . '/..');

$app->providers('App::Providers::AppServiceProvider');
$app->alias_middleware(auth => 'App::Http::Middleware::Authenticate');
$app->load_routes('web.pl', 'api.pl');

$app;

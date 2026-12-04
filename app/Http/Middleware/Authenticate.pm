package App::Http::Middleware::Authenticate;
use Illuminate;

sub handle {
    my ($self, $request, $next) = @_;
    my $token = env('API_TOKEN');
    abort(401) unless length($token // '') && ($request->header('authorization') // '') eq "Bearer $token";
    return $next->($request);
}

1;

package App::Http::Controllers::UserController;
use Illuminate;
use App::Models::User;

sub index {
    my ($self, $request) = @_;
    return view('users.index', { users => App::Models::User->query->order_by('name')->get });
}

1;

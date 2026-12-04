package App::Http::Controllers::Api::UserController;
use Illuminate;
use App::Models::User;

sub index {
    my ($self, $request) = @_;
    return App::Models::User->query->order_by('id')->get;
}

sub show {
    my ($self, $request, $id) = @_;
    return App::Models::User->find_or_fail($id);
}

sub store {
    my ($self, $request) = @_;
    my $data = $request->validate({
        name  => 'required|string|max:255',
        email => 'required|email|max:255|unique:users',
    });
    return response()->json(App::Models::User->create($data), 201);
}

1;

package App::Models::User;
use Illuminate;
use parent 'Illuminate::Database::Model';

sub fillable { qw(name email) }

1;

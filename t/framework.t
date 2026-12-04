use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/../lib";
use File::Temp 'tempdir';
use Test::More;
use Illuminate;
use Illuminate::Application;
use Illuminate::Database::Connection;
use Illuminate::Database::Model;
use Illuminate::View::Blade;

my $app = Illuminate::Application->new(base_path => tempdir(CLEANUP => 1));

subtest container => sub {
    my $n = 0;
    $app->bind(counter => sub { ++$n });
    $app->singleton(once => sub { ++$n });
    is app('counter'), 1;
    is app('counter'), 2, 'bind builds every time';
    is app('once'), 3;
    is app('once'), 3, 'singleton builds once';
};

subtest 'middleware and groups' => sub {
    our @log; local @log;
    $app->middleware(sub { my ($r, $next) = @_; push @log, 'global'; my $res = $next->($r); $res->header('X-Global', 1) });
    $app->alias_middleware(tag => 'T::Tag');
    Route::middleware('tag:a,b')->prefix('admin')->name('admin.')->group(sub {
        Route::get('/posts/{post}/comments/{comment}', sub { my ($req, $p, $c) = @_; push @log, 'action'; "$p-$c-" . $req->route('post') })
            ->name('comment');
    });
    my $res = $app->handle(Illuminate::Http::Request->new(path => '/admin/posts/7/comments/9'));
    is $res->content, '7-9-7', 'params passed in order';
    is $res->header('X-Global'), 1, 'global middleware wraps response';
    is_deeply \@log, ['global', 'tag:a,b', 'action'], 'onion order with params';
    is route('admin.comment', { post => 1, comment => 2 }), '/admin/posts/1/comments/2';

    Route::get('/boom', sub { die "kaboom\n" });
    local $SIG{__WARN__} = sub { };
    is $app->handle(Illuminate::Http::Request->new(path => '/boom'))->status, 500, 'exceptions render 500';
    unlike $app->handle(Illuminate::Http::Request->new(path => '/boom'))->content, qr/kaboom/, 'no leak without debug';
};

subtest blade => sub {
    my $render = sub { (Illuminate::View::Blade->compile($_[0], [ sort keys %{ $_[1] } ])->($_[1]))[0] };
    is $render->('Hi {{ $name }}!', { name => '<x>' }), 'Hi &#60;x&#62;!', 'escaped echo';
    is $render->('{!! $html !!}', { html => '<b>' }), '<b>', 'raw echo';
    is $render->('a{{-- hidden --}}b mail@example.com', {}), 'ab mail@example.com', 'comments, stray @';
    is $render->('@if($n > 1)many@elseif($n)one@else none@endif', { n => 1 }), 'one', 'if/elseif/else';
    is $render->('@foreach($xs as $x)[{{ $x }}]@endforeach', { xs => [1, 2] }), '[1][2]', 'foreach';
    is $render->('@unless($n)zero@endunless@php my $y = 2 * 3 @endphp{{ $y }}', { n => 0 }), 'zero6', 'unless and php';
    is $render->('@if(length(join(",", (1, 2))))x@endif', {}), 'x', 'nested parens in directive args';
    eval { $render->('{{ $missing }}', {}) };
    like $@, qr/Global symbol "\$missing".*line 1/s, 'undeclared variable reports template line';
};

subtest 'query builder and models' => sub {
    $app->instance(db => Illuminate::Database::Connection->new(dsn => 'dbi:SQLite:dbname=:memory:'));
    DB::statement('CREATE TABLE categories (id INTEGER PRIMARY KEY, name TEXT, created_at TEXT, updated_at TEXT)');
    DB::statement('CREATE TABLE blog_posts (id INTEGER PRIMARY KEY, category_id INT, title TEXT, secret TEXT, created_at TEXT, updated_at TEXT)');

    my $cat = T::Category->create({ name => 'perl' });
    is $cat->id, 1, 'table name pluralised from -y';
    T::BlogPost->create({ title => $_, category_id => $cat->id }) for qw(b a c);
    is_deeply [ map { $_->title } @{ $cat->posts->order_by('title', 'desc')->get } ], [qw(c b a)], 'has_many';
    is T::BlogPost->find(1)->category->name, 'perl', 'belongs_to';
    is T::BlogPost->where('title', '!=', 'a')->count, 2, 'where with operator';
    is_deeply DB::table('blog_posts')->where_in('id', [1, 3])->pluck('title'), [qw(b c)], 'where_in + pluck';
    is DB::table('blog_posts')->where('secret', undef)->count, 3, 'NULL comparison';

    my $post = T::BlogPost->find(2);
    $post->title('z');
    $post->secret('s');
    $post->save;
    is T::BlogPost->find(2)->title, 'z', 'save updates';
    ok !exists $post->TO_JSON->{secret}, 'hidden attributes omitted from JSON';
    $post->delete;
    is T::BlogPost->find(2), undef, 'deleted';

    eval { T::Category->create({ name => 'x', id => 9 }) };
    is T::Category->find(9), undef, 'non-fillable key is dropped';
    eval { T::Open->new({ a => 1 }) };
    like $@, qr/Add \[a\] to fillable/, 'no fillable list refuses mass assignment';
    eval { DB::table('x; drop')->get };
    like $@, qr/Invalid identifier/, 'identifiers are validated';
};

subtest validator => sub {
    my $v = sub { my $r = eval { Illuminate::Validation::Validator->validate(@_) }; $r // $@->errors };
    require Illuminate::Validation::Validator;
    is_deeply $v->({ age => '17' }, { age => 'required|integer|min:18' }), { age => ['The age field must be at least 18.'] };
    is_deeply $v->({ code => 'abcd' }, { code => 'max:3' }), { code => ['The code field must not be greater than 3.'] };
    is_deeply $v->({ note => '' }, { note => 'string|max:3' }), { note => undef }, 'empty optional field passes as undef';
    is_deeply $v->({ size => 'xl' }, { size => 'in:s,m,l' }), { size => ['The selected size is invalid.'] };
};

done_testing;

package T::Category;
use parent -norequire, 'Illuminate::Database::Model';
sub fillable { qw(name) }
sub posts { $_[0]->has_many('T::BlogPost', 'category_id') }

package T::BlogPost;
use parent -norequire, 'Illuminate::Database::Model';
sub fillable { qw(title category_id) }
sub hidden   { qw(secret) }
sub category { $_[0]->belongs_to('T::Category') }

package T::Open;
use parent -norequire, 'Illuminate::Database::Model';

package T::Tag;
sub handle { my ($self, $req, $next, @p) = @_; push @main::log, 'tag:' . join ',', @p; $next->($req) }

package T::Unused;
use parent -norequire, 'Illuminate::Database::Model';

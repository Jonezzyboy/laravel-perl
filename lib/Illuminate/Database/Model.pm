package Illuminate::Database::Model;
use strict;
use warnings;
use Carp 'croak';
use POSIX 'strftime';
use Illuminate::Database::Query;

our $AUTOLOAD;

sub primary_key { 'id' }
sub fillable    { () }
sub hidden      { () }
sub timestamps  { 1 }

# shortcut: plural rules cover -y/-s/-x/-ch/-sh only; override table() for irregular nouns.
sub table {
    my $name = _snake(ref $_[0] || $_[0]);
    $name =~ s/([^aeiou])y$/$1ie/;
    return $name =~ /(?:s|x|ch|sh)$/ ? "${name}es" : "${name}s";
}

sub query {
    my $class = ref $_[0] || $_[0];
    require Illuminate::Support::Helpers;
    return Illuminate::Database::Query->new(Illuminate::Support::Helpers::app('db')->dbh, $class->table, $class);
}

sub all          { $_[0]->query->get }
sub find         { $_[0]->query->find($_[1]) }
sub find_or_fail { $_[0]->query->find_or_fail($_[1]) }
sub where        { my $class = shift; $class->query->where(@_) }
sub create       { my ($class, $attributes) = @_; $class->new($attributes)->save }

sub new {
    my ($class, $attributes) = @_;
    return bless({ attributes => {}, exists => 0 }, $class)->fill($attributes || {});
}

sub new_from_db { my ($class, $row) = @_; bless { attributes => {%$row}, exists => 1 }, $class }

# Mass assignment: with no fillable list every key is refused; with one, other keys are dropped.
sub fill {
    my ($self, $attributes) = @_;
    my %fillable = map { $_ => 1 } $self->fillable;
    for my $key (sort keys %$attributes) {
        croak sprintf 'Add [%s] to fillable property to allow mass assignment on [%s].', $key, ref $self unless %fillable;
        $self->{attributes}{$key} = $attributes->{$key} if $fillable{$key};
    }
    return $self;
}

sub save {
    my $self = shift;
    my $pk   = $self->primary_key;
    if ($self->timestamps) {
        my $now = strftime '%Y-%m-%d %H:%M:%S', gmtime;
        $self->{attributes}{created_at} //= $now;
        $self->{attributes}{updated_at} = $now;
    }
    if ($self->{exists}) {
        my %values = %{ $self->{attributes} };
        my $id     = delete $values{$pk};
        $self->query->where($pk, $id)->update(\%values);
    } else {
        my $id = $self->query->insert($self->{attributes});
        $self->{attributes}{$pk} //= $id;
        $self->{exists} = 1;
    }
    return $self;
}

sub update { my ($self, $attributes) = @_; $self->fill($attributes)->save }

sub delete {
    my $self = shift;
    $self->query->where($self->primary_key, $self->{attributes}{ $self->primary_key })->delete;
    $self->{exists} = 0;
    return $self;
}

sub has_many {
    my ($self, $related, $foreign_key) = @_;
    _load($related);
    return $related->where($foreign_key // _snake(ref $self) . '_id', $self->{attributes}{ $self->primary_key });
}

sub belongs_to {
    my ($self, $related, $foreign_key) = @_;
    _load($related);
    return $related->find($self->{attributes}{ $foreign_key // _snake($related) . '_id' });
}

sub to_hash {
    my $self = shift;
    my %hash = %{ $self->{attributes} };
    delete @hash{ $self->hidden };
    return \%hash;
}

sub TO_JSON { $_[0]->to_hash }

sub AUTOLOAD {
    my $self = shift;
    (my $name = $AUTOLOAD) =~ s/.*:://;
    return if $name eq 'DESTROY';
    croak sprintf 'Call to undefined method %s::%s()', $self, $name unless ref $self;
    $self->{attributes}{$name} = shift if @_;
    return $self->{attributes}{$name};
}

sub _snake {
    my ($name) = $_[0] =~ /(\w+)$/;
    $name =~ s/(?<=[a-z0-9])([A-Z])/_$1/g;
    return lc $name;
}

sub _load { no strict q{refs}; (my $file = "$_[0].pm") =~ s{::}{/}g; require $file unless $INC{$file} || %{"$_[0]::"} }

1;
